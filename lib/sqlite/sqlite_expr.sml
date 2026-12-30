(* file: lib/sqlite/sqlite_expr.sml *)
(* Internal SQLite 3.45 expression evaluator supporting 3-valued logic,
   column affinities, collations, row-value comparisons, CAST, CASE, BETWEEN,
   IN, LIKE/GLOB/REGEXP/MATCH, JSON arrows, GENERATED/CHECK/DEFAULT, and
   RAISE via pluggable eval_hooks. *)
structure SqliteExpr =
struct
  exception ExprError of string
  exception RaiseError of {action : SqliteSql.conflict_action option, message : string}

  type col_ref = {schema : string option, table : string option, column : string}

  datatype env =
    Env of
      {lookupCol : col_ref -> SqliteValue.value option,
       lookupAffinity : col_ref -> SqliteValue.affinity option,
       lookupCollation : col_ref -> string option,
       caseSensitiveLike : bool,
       outer : env option}

  type limits =
    {maxLength : int option,
     maxLikePatternLength : int option}

  val noLimits : limits =
    {maxLength = NONE,
     maxLikePatternLength = NONE}

  val defaultLimits : limits =
    {maxLength = SOME 1000000000,
     maxLikePatternLength = SOME 50000}

  type eval_hooks =
    {callFn : string * SqliteValue.value list -> SqliteValue.value,
     evalSubquery : SqliteSql.select_stmt * env -> SqliteValue.value list list,
     evalMatch : string * SqliteValue.value * SqliteValue.value -> SqliteValue.value,
     evalJsonArrow : bool * SqliteValue.value * SqliteValue.value -> SqliteValue.value,
     getCollation : string -> SqliteValue.collation,
     getParam : SqliteSql.bind_param -> SqliteValue.value,
     callFnWithSubtypes : (string * (SqliteValue.value * bool) list -> SqliteValue.value * bool) option,
     evalJsonArrowWithSubtype : (bool * SqliteValue.value * SqliteValue.value -> SqliteValue.value * bool) option,
     getLimits : (unit -> limits) option}

  val norm = SqliteUtil.norm

  val emptyEnv : env =
    Env
      {lookupCol = fn _ => NONE,
       lookupAffinity = fn _ => NONE,
       lookupCollation = fn _ => NONE,
       caseSensitiveLike = false,
       outer = NONE}

  fun withCaseSensitiveLike (Env e, cs : bool) : env =
    Env
      {lookupCol = #lookupCol e,
       lookupAffinity = #lookupAffinity e,
       lookupCollation = #lookupCollation e,
       caseSensitiveLike = cs,
       outer = #outer e}

  fun simpleRowEnv {table : string option,
                    cols : (string * SqliteValue.value) list,
                    outer : env option} : env =
    let
      val tblNorm = Option.map norm table
      val cmap =
        List.foldl (fn ((cn, v), m) => StringMap.insert (m, norm cn, v)) StringMap.empty cols
    in
      Env
        {lookupCol = fn {schema = _, table = tOpt, column} =>
           let
             val tblOk =
               case (tOpt, tblNorm) of
                 (NONE, _) => true
               | (SOME t1, SOME t2) => norm t1 = t2
               | (SOME _, NONE) => false
           in
             if tblOk then StringMap.find (cmap, norm column) else NONE
           end,
         lookupAffinity = fn _ => NONE,
         lookupCollation = fn _ => NONE,
         caseSensitiveLike = false,
         outer = outer}
    end

  fun isRowidAliasName (s : string) : bool =
    let val u = norm s
    in u = "rowid" orelse u = "_rowid_" orelse u = "oid"
    end

  fun tableRowEnv {schema : string option,
                   table : string option,
                   tblInfo : SqliteSchemaInternal.table_info,
                   rowVals : SqliteValue.value list,
                   rowid : Int64.int option,
                   outer : env option} : env =
    let
      val schemaNorm = Option.map norm schema
      val aliasNorm = norm (Option.getOpt (table, #name tblInfo))
      val tblNameNorm = norm (#name tblInfo)
      val colList = #columns tblInfo
      fun buildMap (cs, vs, acc) =
        case (cs, vs) of
          ([], _) => acc
        | ((c : SqliteSchemaInternal.column_info) :: cr, []) =>
            buildMap (cr, [], StringMap.insert (acc, norm (#name c), (SqliteValue.Null, c)))
        | ((c : SqliteSchemaInternal.column_info) :: cr, v :: vr) =>
            buildMap (cr, vr, StringMap.insert (acc, norm (#name c), (v, c)))
      val cmap = buildMap (colList, rowVals, StringMap.empty)
      fun tblMatches ({schema = scOpt, table = tOpt, column = _} : col_ref) : bool =
        let
          val scOk =
            case (scOpt, schemaNorm) of
              (NONE, _) => true
            | (SOME s1, SOME s2) => norm s1 = s2
            | (SOME _, NONE) => true
          val tOk =
            case tOpt of
              NONE => true
            | SOME t => norm t = aliasNorm orelse norm t = tblNameNorm
        in
          scOk andalso tOk
        end
    in
      Env
        {lookupCol = fn cr =>
           if not (tblMatches cr) then NONE
           else
             (case StringMap.find (cmap, norm (#column cr)) of
                SOME (v, _) => SOME v
              | NONE =>
                  if isRowidAliasName (#column cr) andalso not (#withoutRowid tblInfo) then
                    Option.map SqliteValue.Int rowid
                  else NONE),
         lookupAffinity = fn cr =>
           if not (tblMatches cr) then NONE
           else
             (case StringMap.find (cmap, norm (#column cr)) of
                SOME (_, c) => SOME (#affinity c)
              | NONE =>
                  if isRowidAliasName (#column cr) andalso not (#withoutRowid tblInfo) then
                    SOME SqliteValue.AffinityInteger
                  else NONE),
         lookupCollation = fn cr =>
           if not (tblMatches cr) then NONE
           else
             (case StringMap.find (cmap, norm (#column cr)) of
                SOME (_, c) => SOME (#collation c)
              | NONE => NONE),
         caseSensitiveLike = false,
         outer = outer}
    end

  fun resolveCol (Env e, cr : col_ref) : SqliteValue.value =
    case #lookupCol e cr of
      SOME v => v
    | NONE =>
        (case #outer e of
           SOME out => resolveCol (out, cr)
         | NONE =>
             let
               val prefix =
                 case (#schema cr, #table cr) of
                   (SOME s, SOME t) => s ^ "." ^ t ^ "."
                 | (NONE, SOME t) => t ^ "."
                 | (SOME s, NONE) => s ^ "."
                 | (NONE, NONE) => ""
             in
               raise ExprError ("no such column: " ^ prefix ^ #column cr)
             end)

  fun resolveColAffinity (Env e, cr : col_ref) : SqliteValue.affinity option =
    case #lookupAffinity e cr of
      SOME a => SOME a
    | NONE =>
        (case #outer e of
           SOME out => resolveColAffinity (out, cr)
         | NONE => NONE)

  fun resolveColCollation (Env e, cr : col_ref) : string option =
    case #lookupCollation e cr of
      SOME c => SOME c
    | NONE =>
        (case #outer e of
           SOME out => resolveColCollation (out, cr)
         | NONE => NONE)

  val normVal = SqliteUtil.normVal

  fun boolToVal (b : bool) : SqliteValue.value =
    SqliteValue.Int (if b then 1 else 0)

  fun not3vl (v : SqliteValue.value) : SqliteValue.value =
    case normVal v of
      SqliteValue.Null => SqliteValue.Null
    | other => boolToVal (not (SqliteValue.isTruthy other))

  (* Pattern matching: SQLite-exact O(n * m) linear-time LIKE and GLOB *)
  datatype like_part =
      LChar of int
    | LOne
    | LRun

  datatype glob_part =
      GChar of int
    | GOne
    | GRun
    | GClass of bool * (int * int) list

  fun isAsciiStr (s : string) : bool =
    let
      val n = String.size s
      fun lp i =
        if i >= n then true
        else if Char.ord (String.sub (s, i)) >= 128 then false
        else lp (i + 1)
    in
      lp 0
    end

  fun asciiLowerCp (cp : int) : int =
    if cp >= 65 andalso cp <= 90 then cp + 32 else cp

  fun asciiStrToCps (s : string) : int vector =
    Vector.tabulate (String.size s, fn i => Char.ord (String.sub (s, i)))

  fun likeToParts (pat : string, escOpt : string option, asciiOnly : bool) : like_part vector option =
    let
      val escCpOpt : int option =
        case escOpt of
          NONE => NONE
        | SOME es =>
            if asciiOnly then
              if String.size es = 1 then SOME (Char.ord (String.sub (es, 0)))
              else raise ExprError "ESCAPE expression must be a single character"
            else
              (case Utf8.explode es of
                 [cp] => SOME cp
               | _ => raise ExprError "ESCAPE expression must be a single character")
      fun pushRun (LRun :: rest) = LRun :: rest
        | pushRun acc = LRun :: acc
      fun loop ([], acc) = SOME (Vector.fromList (List.rev acc))
        | loop (cp :: rest, acc) =
            if escCpOpt = SOME cp then
              case rest of
                [] => NONE (* trailing escape never matches *)
              | nextCp :: rest2 => loop (rest2, LChar nextCp :: acc)
            else if cp = 37 (* '%' *) then
              loop (rest, pushRun acc)
            else if cp = 95 (* '_' *) then
              loop (rest, LOne :: acc)
            else
              loop (rest, LChar cp :: acc)
      val patCps =
        if asciiOnly then
          List.tabulate (String.size pat, fn i => Char.ord (String.sub (pat, i)))
        else
          Utf8.explode pat
    in
      loop (patCps, [])
    end

  fun matchLikeParts (ps : like_part vector, s : int vector, caseSensitive : bool) : bool =
    let
      val n = Vector.length ps
      val m = Vector.length s
      fun one (LChar c, x) =
            if caseSensitive then c = x else asciiLowerCp c = asciiLowerCp x
        | one (LOne, _) = true
        | one (LRun, _) = false
      fun allRuns k =
        k = n orelse (Vector.sub (ps, k) = LRun andalso allRuns (k + 1))
      fun go (i, j, star) =
        if j = m then allRuns i
        else if i < n andalso one (Vector.sub (ps, i), Vector.sub (s, j)) then
          go (i + 1, j + 1, star)
        else if i < n andalso Vector.sub (ps, i) = LRun then
          go (i + 1, j, SOME (i + 1, j))
        else
          case star of
            SOME (si, sj) => go (si, sj + 1, SOME (si, sj + 1))
          | NONE => false
    in
      go (0, 0, NONE)
    end

  fun likeMatch {text : string, pattern : string, escape : string option, caseSensitive : bool} : bool =
    let
      val escAscii = case escape of NONE => true | SOME e => isAsciiStr e
      val allAscii = isAsciiStr pattern andalso isAsciiStr text andalso escAscii
    in
      case likeToParts (pattern, escape, allAscii) of
        NONE => false
      | SOME parts =>
          let
            val textCps = if allAscii then asciiStrToCps text else Vector.fromList (Utf8.explode text)
          in
            matchLikeParts (parts, textCps, caseSensitive)
          end
    end

  fun compileGlobCps (g : int vector) : glob_part vector option =
    let
      val n = Vector.length g
      fun parseClass (start : int) : ((int * int) list * int) option =
        let
          fun go (k, acc) =
            if k >= n then NONE
            else if Vector.sub (g, k) = 93 (* ']' *) andalso k > start then
              SOME (List.rev acc, k + 1)
            else if k + 2 < n andalso Vector.sub (g, k + 1) = 45 (* '-' *)
                    andalso Vector.sub (g, k + 2) <> 93 then
              go (k + 3, (Vector.sub (g, k), Vector.sub (g, k + 2)) :: acc)
            else
              let val cp = Vector.sub (g, k)
              in go (k + 1, (cp, cp) :: acc)
              end
        in
          go (start, [])
        end
      fun go (i, acc) =
        if i >= n then SOME (Vector.fromList (List.rev acc))
        else
          let val cp = Vector.sub (g, i)
          in
            if cp = 42 (* '*' *) then
              case acc of
                GRun :: _ => go (i + 1, acc)
              | _ => go (i + 1, GRun :: acc)
            else if cp = 63 (* '?' *) then
              go (i + 1, GOne :: acc)
            else if cp = 91 (* '[' *) then
              let
                val neg = i + 1 < n andalso Vector.sub (g, i + 1) = 94 (* '^' *)
                val start = if neg then i + 2 else i + 1
              in
                case parseClass start of
                  SOME (ranges, nextI) => go (nextI, GClass (neg, ranges) :: acc)
                | NONE => NONE
              end
            else
              go (i + 1, GChar cp :: acc)
          end
    in
      go (0, [])
    end

  fun matchGlobParts (ps : glob_part vector, s : int vector) : bool =
    let
      val n = Vector.length ps
      val m = Vector.length s
      fun inRanges x ranges =
        List.exists (fn (a, b) => a <= x andalso x <= b) ranges
      fun one (GChar c, x) = c = x
        | one (GOne, _) = true
        | one (GClass (neg, ranges), x) = neg <> inRanges x ranges
        | one (GRun, _) = false
      fun allRuns k =
        k = n orelse (Vector.sub (ps, k) = GRun andalso allRuns (k + 1))
      fun go (i, j, star) =
        if j = m then allRuns i
        else if i < n andalso one (Vector.sub (ps, i), Vector.sub (s, j)) then
          go (i + 1, j + 1, star)
        else if i < n andalso Vector.sub (ps, i) = GRun then
          go (i + 1, j, SOME (i + 1, j))
        else
          case star of
            SOME (si, sj) => go (si, sj + 1, SOME (si, sj + 1))
          | NONE => false
    in
      go (0, 0, NONE)
    end

  fun globMatch {text : string, pattern : string} : bool =
    let
      val allAscii = isAsciiStr pattern andalso isAsciiStr text
      val patCps = if allAscii then asciiStrToCps pattern else Vector.fromList (Utf8.explode pattern)
    in
      case compileGlobCps patCps of
        NONE => false
      | SOME parts =>
          let
            val textCps = if allAscii then asciiStrToCps text else Vector.fromList (Utf8.explode text)
          in
            matchGlobParts (parts, textCps)
          end
    end

  (* Basic JSON1 -> / ->> support for defaultHooks *)
  fun defaultJsonArrow (extractText : bool, lhs : SqliteValue.value, rhs : SqliteValue.value)
      : SqliteValue.value =
    case (normVal lhs, normVal rhs) of
      (SqliteValue.Null, _) => SqliteValue.Null
    | (_, SqliteValue.Null) => SqliteValue.Null
    | _ =>
        let
          val jsonStr = SqliteValue.toText lhs
          val jv =
            Json.decode jsonStr
            handle JsonPos.JsonError e => raise ExprError ("malformed JSON: " ^ #message e)
          val segs =
            SqliteUtil.parseJsonArrowVal ExprError rhs
            handle Overflow => [SqliteUtil.IndexStep ~1]
        in
          case SqliteUtil.extractAtPath (jv, segs) of
            NONE => SqliteValue.Null
          | SOME found =>
              (SqliteUtil.jsonToSqlArrow (extractText, found)
               handle Overflow =>
                 case found of
                   Json.Number s =>
                     let
                       val smlStr =
                         String.translate (fn #"-" => "~" | #"+" => "" | #"e" => "E" | c => String.str c) s
                     in
                       case Real.fromString smlStr of
                         SOME rv => if Real.isNan rv then SqliteValue.Null else SqliteValue.Real rv
                       | NONE => SqliteValue.Null
                     end
                 | _ => SqliteValue.Null)
        end

  fun defaultCollation (name : string) : SqliteValue.collation =
    case Ascii.toUpper name of
      "BINARY" => SqliteValue.binaryCollation
    | "NOCASE" => SqliteValue.nocaseCollation
    | "RTRIM" => SqliteValue.rtrimCollation
    | _ => raise ExprError ("no such collation sequence: " ^ name)

  fun defaultCallFn (name : string, args : SqliteValue.value list) : SqliteValue.value =
    case (Ascii.toLower name, args) of
      ("typeof", [v]) => SqliteValue.Text (SqliteValue.typeName v)
    | ("abs", [v]) =>
        (case normVal v of
           SqliteValue.Null => SqliteValue.Null
         | SqliteValue.Int i =>
             if i < 0 then
               (SqliteValue.Int (Int64.~ i)
                handle Overflow => raise ExprError "integer overflow")
             else SqliteValue.Int i
         | SqliteValue.Real r => SqliteValue.Real (Real.abs r)
         | other =>
             let val r = SqliteValue.toReal other
             in SqliteValue.Real (Real.abs r)
             end)
    | ("lower", [v]) =>
        (case normVal v of
           SqliteValue.Null => SqliteValue.Null
         | other => SqliteValue.Text (Ascii.toLower (SqliteValue.toText other)))
    | ("upper", [v]) =>
        (case normVal v of
           SqliteValue.Null => SqliteValue.Null
         | other => SqliteValue.Text (Ascii.toUpper (SqliteValue.toText other)))
    | ("length", [v]) =>
        (case normVal v of
           SqliteValue.Null => SqliteValue.Null
         | SqliteValue.Blob b => SqliteValue.Int (Int64.fromInt (Word8Vector.length b))
         | other => SqliteValue.Int (Int64.fromInt (Utf8.size (SqliteValue.toText other))))
    | ("octet_length", [v]) =>
        (case normVal v of
           SqliteValue.Null => SqliteValue.Null
         | SqliteValue.Blob b => SqliteValue.Int (Int64.fromInt (Word8Vector.length b))
         | other => SqliteValue.Int (Int64.fromInt (String.size (SqliteValue.toText other))))
    | ("quote", [v]) => SqliteValue.Text (SqliteValue.sqlQuote v)
    | ("nullif", [a, b]) =>
        (case (normVal a, normVal b) of
           (SqliteValue.Null, _) => SqliteValue.Null
         | (_, SqliteValue.Null) => a
         | _ => if SqliteValue.compare (a, b) = EQUAL then SqliteValue.Null else a)
    | ("coalesce", x :: y :: xs) =>
        (case List.find (fn v => not (SqliteValue.isNull v)) (x :: y :: xs) of
           SOME v => normVal v
         | NONE => SqliteValue.Null)
    | ("coalesce", _) => raise ExprError "wrong number of arguments to function coalesce()"
    | ("ifnull", [a, b]) =>
        if not (SqliteValue.isNull a) then normVal a else normVal b
    | ("iif", [c, t, f]) =>
        if SqliteValue.isTruthy c then normVal t else normVal f
    | ("like", [pat, str]) =>
        if SqliteValue.isNull pat orelse SqliteValue.isNull str then SqliteValue.Null
        else boolToVal (likeMatch
          {text = SqliteValue.toText str, pattern = SqliteValue.toText pat,
           escape = NONE, caseSensitive = false})
    | ("like", [pat, str, esc]) =>
        if SqliteValue.isNull pat orelse SqliteValue.isNull str orelse SqliteValue.isNull esc then
          SqliteValue.Null
        else boolToVal (likeMatch
          {text = SqliteValue.toText str, pattern = SqliteValue.toText pat,
           escape = SOME (SqliteValue.toText esc), caseSensitive = false})
    | ("glob", [pat, str]) =>
        if SqliteValue.isNull pat orelse SqliteValue.isNull str then SqliteValue.Null
        else boolToVal (globMatch {text = SqliteValue.toText str, pattern = SqliteValue.toText pat})
    | ("hex", [v]) =>
        (case normVal v of
           SqliteValue.Null => SqliteValue.Text ""
         | SqliteValue.Blob b => SqliteValue.Text (Hex.encodeUpper b)
         | other => SqliteValue.Text (Hex.encodeUpper (Byte.stringToBytes (SqliteValue.toText other))))
    | ("unicode", [v]) =>
        (case normVal v of
           SqliteValue.Null => SqliteValue.Null
         | other =>
             let val s = SqliteValue.toText other
             in
               if s = "" then SqliteValue.Null
               else SqliteValue.Int (Int64.fromInt (#1 (Utf8.next (s, 0))))
             end)
    | ("substr", [v, startV]) =>
        (case (normVal v, normVal startV) of
           (SqliteValue.Null, _) => SqliteValue.Null
         | (_, SqliteValue.Null) => SqliteValue.Null
         | (SqliteValue.Blob b, _) =>
             let
               val n = Word8Vector.length b
               val nInf = IntInf.fromInt n
               val stInf = Int64.toLarge (SqliteValue.toInt64 startV)
               val adj = if stInf < 0 then nInf + stInf + 1 else stInf
               val lo = if adj <= 1 then 0 else if adj > nInf + 1 then n else IntInf.toInt (adj - 1)
             in
               if lo >= n then SqliteValue.Blob (Word8Vector.fromList [])
               else SqliteValue.Blob (Word8Vector.tabulate (n - lo, fn i => Word8Vector.sub (b, lo + i)))
             end
         | (vv, _) =>
             let
               val cps = Vector.fromList (Utf8.explode (SqliteValue.toText vv))
               val n = Vector.length cps
               val nInf = IntInf.fromInt n
               val stInf = Int64.toLarge (SqliteValue.toInt64 startV)
               val adj = if stInf < 0 then nInf + stInf + 1 else stInf
               val lo = if adj <= 1 then 0 else if adj > nInf + 1 then n else IntInf.toInt (adj - 1)
               fun gather (i, acc) =
                 if i >= n then Utf8.implode (List.rev acc)
                 else gather (i + 1, Vector.sub (cps, i) :: acc)
             in
               SqliteValue.Text (if lo >= n then "" else gather (lo, []))
             end)
    | ("substr", [v, startV, lenV]) =>
        (case (normVal v, normVal startV, normVal lenV) of
           (SqliteValue.Null, _, _) => SqliteValue.Null
         | (_, SqliteValue.Null, _) => SqliteValue.Null
         | (_, _, SqliteValue.Null) => SqliteValue.Null
         | (SqliteValue.Blob b, _, _) =>
             let
               val n = Word8Vector.length b
               val nInf = IntInf.fromInt n
               val stInf = Int64.toLarge (SqliteValue.toInt64 startV)
               val lnInf = Int64.toLarge (SqliteValue.toInt64 lenV)
               val adj = if stInf < 0 then nInf + stInf + 1 else stInf
               val (loInf, hiInf) = if lnInf >= 0 then (adj, adj + lnInf) else (adj + lnInf, adj)
               val lo = if loInf <= 1 then 0 else if loInf > nInf + 1 then n else IntInf.toInt (loInf - 1)
               val hi = if hiInf <= 1 then 0 else if hiInf > nInf + 1 then n else IntInf.toInt (hiInf - 1)
             in
               if hi <= lo then SqliteValue.Blob (Word8Vector.fromList [])
               else SqliteValue.Blob (Word8Vector.tabulate (hi - lo, fn i => Word8Vector.sub (b, lo + i)))
             end
         | (vv, _, _) =>
             let
               val cps = Vector.fromList (Utf8.explode (SqliteValue.toText vv))
               val n = Vector.length cps
               val nInf = IntInf.fromInt n
               val stInf = Int64.toLarge (SqliteValue.toInt64 startV)
               val lnInf = Int64.toLarge (SqliteValue.toInt64 lenV)
               val adj = if stInf < 0 then nInf + stInf + 1 else stInf
               val (loInf, hiInf) = if lnInf >= 0 then (adj, adj + lnInf) else (adj + lnInf, adj)
               val lo = if loInf <= 1 then 0 else if loInf > nInf + 1 then n else IntInf.toInt (loInf - 1)
               val hi = if hiInf <= 1 then 0 else if hiInf > nInf + 1 then n else IntInf.toInt (hiInf - 1)
               fun gather (i, acc) =
                 if i >= hi then Utf8.implode (List.rev acc)
                 else gather (i + 1, Vector.sub (cps, i) :: acc)
             in
               SqliteValue.Text (if hi <= lo then "" else gather (lo, []))
             end)
    | ("min", xs) =>
        if List.null xs orelse List.exists SqliteValue.isNull xs then SqliteValue.Null
        else
          List.foldl (fn (v, best) =>
            if SqliteValue.compare (v, best) = LESS then v else best) (List.hd xs) (List.tl xs)
    | ("max", xs) =>
        if List.null xs orelse List.exists SqliteValue.isNull xs then SqliteValue.Null
        else
          List.foldl (fn (v, best) =>
            if SqliteValue.compare (v, best) = GREATER then v else best) (List.hd xs) (List.tl xs)
    | _ => raise ExprError ("no such function: " ^ name)

  val defaultHooks : eval_hooks =
    {callFn = defaultCallFn,
     evalSubquery = fn _ => raise ExprError "subquery evaluation hook not configured",
     evalMatch = fn (opName, _, _) =>
       raise ExprError ("unable to use function " ^ opName ^ " in the requested context"),
     evalJsonArrow = defaultJsonArrow,
     getCollation = defaultCollation,
     getParam = fn _ => SqliteValue.Null,
     callFnWithSubtypes = NONE,
     evalJsonArrowWithSubtype = NONE,
     getLimits = NONE}

  val minInt64Val : Int64.int =
    case Int64.minInt of
      SOME m => m
    | NONE => ~9223372036854775808 : Int64.int
  val maxInt64Val : Int64.int =
    case Int64.maxInt of
      SOME m => m
    | NONE => 9223372036854775807 : Int64.int
  val minInt64Inf : IntInf.int = Int64.toLarge minInt64Val
  val maxInt64Inf : IntInf.int = Int64.toLarge maxInt64Val

  (* Cast semantics matching SQLite CAST(x AS type) *)
  fun castAsNumeric (v : SqliteValue.value) : SqliteValue.value =
    let
      val minI = ~9223372036854775808.0
      val maxI = 9223372036854775808.0
      fun realToNumeric (r : real) : SqliteValue.value =
        if Real.isNan r then SqliteValue.Null
        else if Real.isFinite r andalso r >= minI andalso r < maxI andalso Real.== (Real.realTrunc r, r) then
          SqliteValue.Int (Int64.fromLarge (Real.toLargeInt IEEEReal.TO_ZERO r))
        else SqliteValue.Real r
      fun isSpace c =
        c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\012" orelse c = #"\011"
      fun castText (s : string) : SqliteValue.value =
        let
          val n = String.size s
          fun skipWs i = if i < n andalso isSpace (String.sub (s, i)) then skipWs (i + 1) else i
          fun takeDigs i = if i < n andalso Ascii.isDigit (String.sub (s, i)) then takeDigs (i + 1) else i
          val i0 = skipWs 0
          val (neg, i1) =
            if i0 < n then
              let val c = String.sub (s, i0)
              in if c = #"-" then (true, i0 + 1)
                 else if c = #"+" then (false, i0 + 1)
                 else (false, i0)
              end
            else (false, i0)
          val i2 = takeDigs i1
          val (hasDot, fEnd, afterFrac) =
            if i2 < n andalso String.sub (s, i2) = #"." then
              let val fe = takeDigs (i2 + 1)
              in (true, fe, fe) end
            else (false, i2, i2)
          val hasMant = (i2 > i1) orelse (fEnd > i2 + 1)
        in
          if not hasMant then SqliteValue.Int (0 : Int64.int)
          else
            let
              val hasExp =
                if afterFrac < n andalso (String.sub (s, afterFrac) = #"e" orelse String.sub (s, afterFrac) = #"E") then
                  let
                    val e0 = afterFrac + 1
                    val e1 =
                      if e0 < n andalso (String.sub (s, e0) = #"+" orelse String.sub (s, e0) = #"-")
                      then e0 + 1 else e0
                  in
                    takeDigs e1 > e1
                  end
                else false
            in
              if not hasDot andalso not hasExp then
                let
                  fun stripZeros j =
                    if j + 1 < i2 andalso String.sub (s, j) = #"0" then stripZeros (j + 1)
                    else j
                  val zStart = stripZeros i1
                  val sigLen = i2 - zStart
                in
                  if sigLen <= 19 then
                    let
                      val digs = String.substring (s, zStart, sigLen)
                      val raw = if neg then "~" ^ digs else digs
                    in
                      case IntInf.fromString raw of
                        SOME iv =>
                          if iv >= minInt64Inf andalso iv <= maxInt64Inf then
                            SqliteValue.Int (Int64.fromLarge iv)
                          else realToNumeric (SqliteValue.toReal (SqliteValue.Text s))
                      | NONE => realToNumeric (SqliteValue.toReal (SqliteValue.Text s))
                    end
                  else realToNumeric (SqliteValue.toReal (SqliteValue.Text s))
                end
              else realToNumeric (SqliteValue.toReal (SqliteValue.Text s))
            end
        end
    in
      case normVal v of
        SqliteValue.Null => SqliteValue.Null
      | SqliteValue.Int i => SqliteValue.Int i
      | SqliteValue.Real r => realToNumeric r
      | SqliteValue.Text s => castText s
      | SqliteValue.Blob b => castText (Byte.bytesToString b)
    end

  fun evalCast (v : SqliteValue.value, typeName : string) : SqliteValue.value =
    case normVal v of
      SqliteValue.Null => SqliteValue.Null
    | vn =>
        (case SqliteValue.affinityFromTypeName typeName of
           SqliteValue.AffinityInteger => SqliteValue.Int (SqliteValue.toInt64 vn)
         | SqliteValue.AffinityReal =>
             let val r = SqliteValue.toReal vn
             in if Real.isNan r then SqliteValue.Null else SqliteValue.Real r
             end
         | SqliteValue.AffinityText => SqliteValue.Text (SqliteValue.toText vn)
         | SqliteValue.AffinityBlob => SqliteValue.Blob (SqliteValue.toBlob vn)
         | SqliteValue.AffinityNumeric => castAsNumeric vn)

  (* Extract collation & affinity metadata from an expression *)
  fun exprCollation (env : env, e : SqliteSql.expr) : string option =
    case e of
      SqliteSql.ECollate (_, c) => SOME c
    | SqliteSql.EColumn cr => resolveColCollation (env, cr)
    | SqliteSql.EUnary (SqliteSql.OpPos, inner) => exprCollation (env, inner)
    | _ => NONE

  fun exprAffinity (env : env, e : SqliteSql.expr) : SqliteValue.affinity option =
    case e of
      SqliteSql.EColumn cr => resolveColAffinity (env, cr)
    | SqliteSql.ECollate (inner, _) => exprAffinity (env, inner)
    | SqliteSql.ECast (_, ty) => SOME (SqliteValue.affinityFromTypeName ty)
    | _ => NONE

  fun isNumericAffinity (a : SqliteValue.affinity) : bool =
    case a of
      SqliteValue.AffinityInteger => true
    | SqliteValue.AffinityReal => true
    | SqliteValue.AffinityNumeric => true
    | _ => false

  (* SQLite comparison affinity rule (section 4.2 of SQLite datatypes doc) *)
  fun comparisonAffinities (a1Opt : SqliteValue.affinity option, a2Opt : SqliteValue.affinity option)
      : SqliteValue.affinity option * SqliteValue.affinity option =
    case (a1Opt, a2Opt) of
      (SOME a1, NONE) => (NONE, SOME a1)
    | (NONE, SOME a2) => (SOME a2, NONE)
    | (SOME a1, SOME a2) =>
        if a1 = a2 then (NONE, NONE)
        else if isNumericAffinity a1 andalso not (isNumericAffinity a2) then
          (NONE, SOME a1)
        else if isNumericAffinity a2 andalso not (isNumericAffinity a1) then
          (SOME a2, NONE)
        else (NONE, NONE)
    | (NONE, NONE) => (NONE, NONE)

  fun applyOptAff (affOpt : SqliteValue.affinity option, v : SqliteValue.value) : SqliteValue.value =
    case affOpt of
      NONE => normVal v
    | SOME aff => SqliteValue.applyAffinity (aff, v)

  fun chooseCollation (hooks : eval_hooks, env : env, l : SqliteSql.expr, r : SqliteSql.expr)
      : SqliteValue.collation =
    let
      fun explicitColl e =
        case e of
          SqliteSql.ECollate (_, c) => SOME c
        | _ => NONE
      val collName =
        case (explicitColl l, explicitColl r) of
          (SOME c, _) => c
        | (NONE, SOME c) => c
        | (NONE, NONE) =>
            (case (exprCollation (env, l), exprCollation (env, r)) of
               (SOME c, _) => c
             | (NONE, SOME c) => c
             | (NONE, NONE) => "BINARY")
    in
      #getCollation hooks collName
    end

  fun compareScalarPair (coll : SqliteValue.collation,
                         opKind : SqliteSql.bin_op,
                         va : SqliteValue.value,
                         vb : SqliteValue.value) : SqliteValue.value =
    case (normVal va, normVal vb) of
      (SqliteValue.Null, SqliteValue.Null) =>
        (case opKind of
           SqliteSql.OpIs => SqliteValue.Int 1
         | SqliteSql.OpIsNot => SqliteValue.Int 0
         | _ => SqliteValue.Null)
    | (SqliteValue.Null, _) =>
        (case opKind of
           SqliteSql.OpIs => SqliteValue.Int 0
         | SqliteSql.OpIsNot => SqliteValue.Int 1
         | _ => SqliteValue.Null)
    | (_, SqliteValue.Null) =>
        (case opKind of
           SqliteSql.OpIs => SqliteValue.Int 0
         | SqliteSql.OpIsNot => SqliteValue.Int 1
         | _ => SqliteValue.Null)
    | (a, b) =>
        let
          val ord = SqliteValue.compareWith coll (a, b)
          val bRes =
            case opKind of
              SqliteSql.OpEq => ord = EQUAL
            | SqliteSql.OpNe => ord <> EQUAL
            | SqliteSql.OpIs => ord = EQUAL
            | SqliteSql.OpIsNot => ord <> EQUAL
            | SqliteSql.OpLt => ord = LESS
            | SqliteSql.OpLe => ord <> GREATER
            | SqliteSql.OpGt => ord = GREATER
            | SqliteSql.OpGe => ord <> LESS
            | _ => false
        in
          boolToVal bRes
        end

  fun evalRowValue (hooks : eval_hooks) (env : env) (e : SqliteSql.expr) : SqliteSql.expr list =
    case e of
      SqliteSql.ETuple xs => xs
    | _ => [e]

  fun compareTuples (lims : limits) (hooks : eval_hooks) (env : env)
                    (opKind : SqliteSql.bin_op, ls : SqliteSql.expr list, rs : SqliteSql.expr list)
      : SqliteValue.value =
    if List.length ls <> List.length rs then
      raise ExprError "row value misused"
    else
      case opKind of
        SqliteSql.OpEq =>
          let
            fun loop (xs, ys, sawNull) =
              case (xs, ys) of
                ([], []) => if sawNull then SqliteValue.Null else SqliteValue.Int 1
              | (lx :: lr, rx :: rr) =>
                  let
                    val coll = chooseCollation (hooks, env, lx, rx)
                    val (a1, a2) = comparisonAffinities (exprAffinity (env, lx), exprAffinity (env, rx))
                    val lv = applyOptAff (a1, evalWithLimits lims hooks env lx)
                    val rv = applyOptAff (a2, evalWithLimits lims hooks env rx)
                  in
                    case compareScalarPair (coll, SqliteSql.OpEq, lv, rv) of
                      SqliteValue.Int 0 => SqliteValue.Int 0
                    | SqliteValue.Null => loop (lr, rr, true)
                    | _ => loop (lr, rr, sawNull)
                  end
              | _ => SqliteValue.Int 0
          in
            loop (ls, rs, false)
          end
      | SqliteSql.OpNe => not3vl (compareTuples lims hooks env (SqliteSql.OpEq, ls, rs))
      | SqliteSql.OpIs =>
          let
            fun loop (xs, ys) =
              case (xs, ys) of
                ([], []) => SqliteValue.Int 1
              | (lx :: lr, rx :: rr) =>
                  let
                    val coll = chooseCollation (hooks, env, lx, rx)
                    val (a1, a2) = comparisonAffinities (exprAffinity (env, lx), exprAffinity (env, rx))
                    val lv = applyOptAff (a1, evalWithLimits lims hooks env lx)
                    val rv = applyOptAff (a2, evalWithLimits lims hooks env rx)
                  in
                    case compareScalarPair (coll, SqliteSql.OpIs, lv, rv) of
                      SqliteValue.Int 0 => SqliteValue.Int 0
                    | _ => loop (lr, rr)
                  end
              | _ => SqliteValue.Int 0
          in
            loop (ls, rs)
          end
      | SqliteSql.OpIsNot =>
          (case compareTuples lims hooks env (SqliteSql.OpIs, ls, rs) of
             SqliteValue.Int 1 => SqliteValue.Int 0
           | _ => SqliteValue.Int 1)
      | _ =>
          let
            fun loop (xs, ys) =
              case (xs, ys) of
                ([], []) =>
                  boolToVal (opKind = SqliteSql.OpLe orelse opKind = SqliteSql.OpGe)
              | (lx :: lr, rx :: rr) =>
                  let
                    val coll = chooseCollation (hooks, env, lx, rx)
                    val (a1, a2) = comparisonAffinities (exprAffinity (env, lx), exprAffinity (env, rx))
                    val lv = applyOptAff (a1, evalWithLimits lims hooks env lx)
                    val rv = applyOptAff (a2, evalWithLimits lims hooks env rx)
                  in
                    case (normVal lv, normVal rv) of
                      (SqliteValue.Null, _) => SqliteValue.Null
                    | (_, SqliteValue.Null) => SqliteValue.Null
                    | (a, b) =>
                        (case SqliteValue.compareWith coll (a, b) of
                           EQUAL => loop (lr, rr)
                         | LESS =>
                             boolToVal (opKind = SqliteSql.OpLt orelse opKind = SqliteSql.OpLe)
                         | GREATER =>
                             boolToVal (opKind = SqliteSql.OpGt orelse opKind = SqliteSql.OpGe))
                  end
              | _ => SqliteValue.Null
          in
            loop (ls, rs)
          end

  and evalTypedWithLimits (lims : limits) (hooks : eval_hooks) (env as Env envRec : env)
                          (e : SqliteSql.expr) : SqliteValue.value * bool =
    let
      fun evalTypedSub ex = evalTypedWithLimits lims hooks env ex
      fun evalSub ex = #1 (evalTypedSub ex)
    in
    case e of
      SqliteSql.ELiteral v => (normVal v, false)
    | SqliteSql.EParam bp => (normVal (#getParam hooks bp), false)
    | SqliteSql.EColumn cr => (normVal (resolveCol (env, cr)), false)
    | SqliteSql.ECollate (inner, _) => (evalSub inner, false)
    | SqliteSql.EUnary (opKind, inner) =>
        (case opKind of
           SqliteSql.OpPos => (evalSub inner, false)
         | SqliteSql.OpNeg => (SqliteValue.negate (evalSub inner), false)
         | SqliteSql.OpBitNot => (SqliteValue.bitNot (evalSub inner), false)
         | SqliteSql.OpNot => (not3vl (evalSub inner), false))
    | SqliteSql.EBinary (opKind, l, r) =>
        (case opKind of
           SqliteSql.OpAnd =>
             let val lv = normVal (evalSub l)
             in
               if not (SqliteValue.isNull lv) andalso not (SqliteValue.isTruthy lv) then
                 (SqliteValue.Int 0, false)
               else
                 let val rv = normVal (evalSub r)
                 in
                   if not (SqliteValue.isNull rv) andalso not (SqliteValue.isTruthy rv) then
                     (SqliteValue.Int 0, false)
                   else if SqliteValue.isNull lv orelse SqliteValue.isNull rv then
                     (SqliteValue.Null, false)
                   else
                     (SqliteValue.Int 1, false)
                 end
             end
         | SqliteSql.OpOr =>
             let val lv = normVal (evalSub l)
             in
               if not (SqliteValue.isNull lv) andalso SqliteValue.isTruthy lv then
                 (SqliteValue.Int 1, false)
               else
                 let val rv = normVal (evalSub r)
                 in
                   if not (SqliteValue.isNull rv) andalso SqliteValue.isTruthy rv then
                     (SqliteValue.Int 1, false)
                   else if SqliteValue.isNull lv orelse SqliteValue.isNull rv then
                     (SqliteValue.Null, false)
                   else
                     (SqliteValue.Int 0, false)
                 end
             end
         | SqliteSql.OpAdd => (SqliteValue.add (evalSub l, evalSub r), false)
         | SqliteSql.OpSub => (SqliteValue.sub (evalSub l, evalSub r), false)
         | SqliteSql.OpMul => (SqliteValue.mul (evalSub l, evalSub r), false)
         | SqliteSql.OpDiv => (SqliteValue.divide (evalSub l, evalSub r), false)
         | SqliteSql.OpMod => (SqliteValue.modulo (evalSub l, evalSub r), false)
         | SqliteSql.OpShl => (SqliteValue.shiftLeft (evalSub l, evalSub r), false)
         | SqliteSql.OpShr => (SqliteValue.shiftRight (evalSub l, evalSub r), false)
         | SqliteSql.OpBitAnd => (SqliteValue.bitAnd (evalSub l, evalSub r), false)
         | SqliteSql.OpBitOr => (SqliteValue.bitOr (evalSub l, evalSub r), false)
         | SqliteSql.OpConcat =>
             let
               val lv = normVal (evalSub l)
               val rv = normVal (evalSub r)
             in
               if SqliteValue.isNull lv orelse SqliteValue.isNull rv then (SqliteValue.Null, false)
               else
                 let
                   val ls = SqliteValue.toText lv
                   val rs = SqliteValue.toText rv
                   val () =
                     case #maxLength lims of
                       NONE => ()
                     | SOME mx =>
                         if mx < 0
                            orelse String.size ls > mx
                            orelse String.size rs > mx
                            orelse String.size ls > mx - String.size rs then
                           raise ExprError "string or blob too big"
                         else ()
                 in
                   (SqliteValue.Text (ls ^ rs), false)
                 end
             end
         | SqliteSql.OpJsonExtract =>
             (case #evalJsonArrowWithSubtype hooks of
                SOME f =>
                  let val (v, isJ) = f (false, evalSub l, evalSub r)
                  in (normVal v, isJ)
                  end
              | NONE =>
                  (normVal (#evalJsonArrow hooks (false, evalSub l, evalSub r)), false))
         | SqliteSql.OpJsonExtractText =>
             (case #evalJsonArrowWithSubtype hooks of
                SOME f =>
                  let val (v, _) = f (true, evalSub l, evalSub r)
                  in (normVal v, false)
                  end
              | NONE =>
                  (normVal (#evalJsonArrow hooks (true, evalSub l, evalSub r)), false))
         | _ =>
             let
               fun evalSubqueryRow (q : SqliteSql.select_stmt, expectedN : int) : SqliteSql.expr list =
                 case #evalSubquery hooks (q, env) of
                   [] => List.tabulate (expectedN, fn _ => SqliteSql.ELiteral SqliteValue.Null)
                 | r :: _ =>
                     if List.length r <> expectedN then
                       raise ExprError "subquery returns wrong number of columns"
                     else List.map (fn v => SqliteSql.ELiteral (normVal v)) r
             in
               case (l, r) of
                 (SqliteSql.ETuple ls, SqliteSql.ETuple rs) =>
                   (compareTuples lims hooks env (opKind, ls, rs), false)
               | (SqliteSql.ETuple ls, SqliteSql.ESubquery q) =>
                   (compareTuples lims hooks env (opKind, ls, evalSubqueryRow (q, List.length ls)), false)
               | (SqliteSql.ESubquery q, SqliteSql.ETuple rs) =>
                   (compareTuples lims hooks env (opKind, evalSubqueryRow (q, List.length rs), rs), false)
               | (SqliteSql.ETuple _, _) => raise ExprError "row value misused"
               | (_, SqliteSql.ETuple _) => raise ExprError "row value misused"
               | _ =>
                   let
                     val coll = chooseCollation (hooks, env, l, r)
                     val (a1, a2) = comparisonAffinities (exprAffinity (env, l), exprAffinity (env, r))
                     val lv = applyOptAff (a1, evalSub l)
                     val rv = applyOptAff (a2, evalSub r)
                   in
                     (compareScalarPair (coll, opKind, lv, rv), false)
                   end
             end)
    | SqliteSql.EIsNull {value, negated} =>
        let
          val isN =
            case value of
              SqliteSql.ETuple _ => raise ExprError "row value misused"
            | _ => SqliteValue.isNull (evalSub value)
        in
          (boolToVal (if negated then not isN else isN), false)
        end
    | SqliteSql.ECast (inner, ty) => (evalCast (evalSub inner, ty), false)
    | SqliteSql.ECase {operand, whens, elseExpr} =>
        (case operand of
           NONE =>
             let
               fun loop [] =
                     (case elseExpr of
                        NONE => (SqliteValue.Null, false)
                      | SOME ee =>
                          let val (v, j) = evalTypedSub ee
                          in (normVal v, j)
                          end)
                 | loop ((w, t) :: rest) =
                     let val wv = normVal (evalSub w)
                     in
                       if not (SqliteValue.isNull wv) andalso SqliteValue.isTruthy wv then
                         let val (v, j) = evalTypedSub t
                         in (normVal v, j)
                         end
                       else loop rest
                     end
             in
               loop whens
             end
         | SOME opExpr =>
             let
               val ov = normVal (evalSub opExpr)
               val opAff = exprAffinity (env, opExpr)
             in
               if SqliteValue.isNull ov then
                 (case elseExpr of
                    NONE => (SqliteValue.Null, false)
                  | SOME ee =>
                      let val (v, j) = evalTypedSub ee
                      in (normVal v, j)
                      end)
               else
                 let
                   fun loop [] =
                         (case elseExpr of
                            NONE => (SqliteValue.Null, false)
                          | SOME ee =>
                              let val (v, j) = evalTypedSub ee
                              in (normVal v, j)
                              end)
                     | loop ((w, t) :: rest) =
                         let
                           val coll = chooseCollation (hooks, env, opExpr, w)
                           val (a1, a2) = comparisonAffinities (opAff, exprAffinity (env, w))
                           val ov' = applyOptAff (a1, ov)
                           val wv = applyOptAff (a2, evalSub w)
                         in
                           if SqliteValue.isNull wv then loop rest
                           else if SqliteValue.compareWith coll (ov', wv) = EQUAL then
                             let val (v, j) = evalTypedSub t
                             in (normVal v, j)
                             end
                           else loop rest
                         end
                 in
                   loop whens
                 end
             end)
    | SqliteSql.EBetween {value, negated, low, high} =>
        let
          fun evalBoundCmp (opKind, lhsExpr, lhsValOpt, rhsExpr) =
            case (lhsExpr, lhsValOpt, rhsExpr) of
              (SqliteSql.ETuple ls, SOME (vals), SqliteSql.ETuple rs) =>
                if List.length ls <> List.length rs then raise ExprError "row value misused"
                else
                  let
                    fun loop (lxs, lvs, rxs) =
                      case (lxs, lvs, rxs) of
                        ([], [], []) =>
                          boolToVal (opKind = SqliteSql.OpLe orelse opKind = SqliteSql.OpGe)
                      | (lx :: lxr, lv :: lvr, rx :: rxr) =>
                          let
                            val coll = chooseCollation (hooks, env, lx, rx)
                            val (a1, a2) = comparisonAffinities (exprAffinity (env, lx), exprAffinity (env, rx))
                            val lv' = applyOptAff (a1, lv)
                            val rv' = applyOptAff (a2, evalSub rx)
                          in
                            case (normVal lv', normVal rv') of
                              (SqliteValue.Null, _) => SqliteValue.Null
                            | (_, SqliteValue.Null) => SqliteValue.Null
                            | (a, b) =>
                                (case SqliteValue.compareWith coll (a, b) of
                                   EQUAL => loop (lxr, lvr, rxr)
                                 | LESS => boolToVal (opKind = SqliteSql.OpLe)
                                 | GREATER => boolToVal (opKind = SqliteSql.OpGe))
                          end
                      | _ => SqliteValue.Null
                  in
                    loop (ls, vals, rs)
                  end
            | (SqliteSql.ETuple _, _, _) => raise ExprError "row value misused"
            | (_, _, SqliteSql.ETuple _) => raise ExprError "row value misused"
            | (_, SOME [lv0], _) =>
                let
                  val coll = chooseCollation (hooks, env, lhsExpr, rhsExpr)
                  val (a1, a2) = comparisonAffinities (exprAffinity (env, lhsExpr), exprAffinity (env, rhsExpr))
                  val lv' = applyOptAff (a1, lv0)
                  val rv' = applyOptAff (a2, evalSub rhsExpr)
                in
                  compareScalarPair (coll, opKind, lv', rv')
                end
            | _ => SqliteValue.Null
          val evaluatedLhs =
            case value of
              SqliteSql.ETuple ls => SOME (List.map evalSub ls)
            | _ => SOME [normVal (evalSub value)]
          val ge = evalBoundCmp (SqliteSql.OpGe, value, evaluatedLhs, low)
          val both =
            if not (SqliteValue.isNull ge) andalso not (SqliteValue.isTruthy ge) then
              SqliteValue.Int 0
            else
              let val le = evalBoundCmp (SqliteSql.OpLe, value, evaluatedLhs, high)
              in
                if not (SqliteValue.isNull le) andalso not (SqliteValue.isTruthy le) then
                  SqliteValue.Int 0
                else if SqliteValue.isNull ge orelse SqliteValue.isNull le then
                  SqliteValue.Null
                else
                  SqliteValue.Int 1
              end
        in
          (if negated then not3vl both else both, false)
        end
    | SqliteSql.EInList {value, negated, items} =>
        if List.null items then
          (boolToVal negated, false)
        else
          (case value of
             SqliteSql.ETuple lhsExprs =>
               let
                 val n = List.length lhsExprs
                 val lhsVals = List.map evalSub lhsExprs
                 fun cmpTupleItem itemE =
                   let
                     val rhsExprs =
                       case itemE of
                         SqliteSql.ETuple xs => xs
                       | _ => raise ExprError "row value misused"
                     val () = if List.length rhsExprs <> n then raise ExprError "row value misused" else ()
                     fun loop (lxL, lvL, rxL, sawN) =
                       case (lxL, lvL, rxL) of
                         ([], [], []) => if sawN then SqliteValue.Null else SqliteValue.Int 1
                       | (lx :: lxr, lv :: lvr, rx :: rxr) =>
                           let
                             val coll = chooseCollation (hooks, env, lx, rx)
                             val lAff = exprAffinity (env, lx)
                             val lv' = normVal lv
                             val rv' = applyOptAff (lAff, evalSub rx)
                           in
                             case compareScalarPair (coll, SqliteSql.OpEq, lv', rv') of
                               SqliteValue.Int 0 => SqliteValue.Int 0
                             | SqliteValue.Null => loop (lxr, lvr, rxr, true)
                             | _ => loop (lxr, lvr, rxr, sawN)
                           end
                       | _ => SqliteValue.Int 0
                   in
                     loop (lhsExprs, lhsVals, rhsExprs, false)
                   end
                 fun loopItems (xs, sawNull) =
                   case xs of
                     [] => if sawNull then (SqliteValue.Null, false) else (boolToVal negated, false)
                   | it :: rest =>
                       (case cmpTupleItem it of
                          SqliteValue.Int 1 => (boolToVal (not negated), false)
                        | SqliteValue.Null => loopItems (rest, true)
                        | _ => loopItems (rest, sawNull))
               in
                 loopItems (items, false)
               end
           | _ =>
               let
                 val lv = normVal (evalSub value)
                 val lAff = exprAffinity (env, value)
                 fun loopItems (xs, sawNull) =
                   case xs of
                     [] => if sawNull then (SqliteValue.Null, false) else (boolToVal negated, false)
                   | it :: rest =>
                       let
                         val coll = chooseCollation (hooks, env, value, it)
                         val rv' = applyOptAff (lAff, evalSub it)
                       in
                         case compareScalarPair (coll, SqliteSql.OpEq, lv, rv') of
                           SqliteValue.Int 1 => (boolToVal (not negated), false)
                         | SqliteValue.Null => loopItems (rest, true)
                         | _ => loopItems (rest, sawNull)
                       end
               in
                 loopItems (items, false)
               end)
    | SqliteSql.EInSelect {value, negated, query} =>
        let
          val rows = #evalSubquery hooks (query, env)
        in
          if List.null rows then (boolToVal negated, false)
          else
            case value of
              SqliteSql.ETuple lhsExprs =>
                let
                  val n = List.length lhsExprs
                  val lhsVals = List.map evalSub lhsExprs
                  val lhsAffs = List.map (fn lx => exprAffinity (env, lx)) lhsExprs
                  val lhsColls =
                    List.map (fn lx => #getCollation hooks (Option.getOpt (exprCollation (env, lx), "BINARY")))
                      lhsExprs
                  fun cmpRow rVals =
                    if List.length rVals <> n then
                      raise ExprError "subquery returns wrong number of columns for IN"
                    else
                      let
                        fun loop (lvs, rvs, affs, colls, sawN) =
                          case (lvs, rvs, affs, colls) of
                            ([], [], [], []) => if sawN then SqliteValue.Null else SqliteValue.Int 1
                          | (lv :: lvr, rv :: rvr, aOpt :: ar, coll :: cr) =>
                              let
                                val lv' = normVal lv
                                val rv' = applyOptAff (aOpt, rv)
                              in
                                case compareScalarPair (coll, SqliteSql.OpEq, lv', rv') of
                                  SqliteValue.Int 0 => SqliteValue.Int 0
                                | SqliteValue.Null => loop (lvr, rvr, ar, cr, true)
                                | _ => loop (lvr, rvr, ar, cr, sawN)
                              end
                          | _ => SqliteValue.Int 0
                      in
                        loop (lhsVals, rVals, lhsAffs, lhsColls, false)
                      end
                  fun loopRows (rs, sawNull) =
                    case rs of
                      [] => if sawNull then (SqliteValue.Null, false) else (boolToVal negated, false)
                    | r :: rest =>
                        (case cmpRow r of
                           SqliteValue.Int 1 => (boolToVal (not negated), false)
                         | SqliteValue.Null => loopRows (rest, true)
                         | _ => loopRows (rest, sawNull))
                in
                  loopRows (rows, false)
                end
            | _ =>
                let
                  val lv = normVal (evalSub value)
                  val lAff = exprAffinity (env, value)
                  val coll = #getCollation hooks (Option.getOpt (exprCollation (env, value), "BINARY"))
                  fun loopRows (rs, sawNull) =
                    case rs of
                      [] => if sawNull then (SqliteValue.Null, false) else (boolToVal negated, false)
                    | r :: rest =>
                        let
                          val rvRaw =
                            case r of
                              [v] => v
                            | _ => raise ExprError "subquery must return 1 column"
                          val rv = applyOptAff (lAff, rvRaw)
                        in
                          case compareScalarPair (coll, SqliteSql.OpEq, lv, rv) of
                            SqliteValue.Int 1 => (boolToVal (not negated), false)
                          | SqliteValue.Null => loopRows (rest, true)
                          | _ => loopRows (rest, sawNull)
                        end
                in
                  loopRows (rows, false)
                end
        end
    | SqliteSql.EInTable {value, negated, schema, table, args} =>
        let
          val synSel = SqliteSql.SelectStmt
            {recursive = false,
             ctes = [],
             head = SqliteSql.SelectCore
               {distinct = false,
                columns = [SqliteSql.ResAll],
                from = SOME (SqliteSql.FromTable
                  {schema = schema, name = table, args = args,
                   alias = NONE, indexedBy = NONE, notIndexed = false}),
                whereExpr = NONE, groupBy = [], having = NONE, windows = []},
             compounds = [],
             orderBy = [],
             limit = NONE}
        in
          evalTypedSub (SqliteSql.EInSelect {value = value, negated = negated, query = synSel})
        end
    | SqliteSql.ELike {value, negated, pattern, escape, isGlob} =>
        let
          val vv = normVal (evalSub value)
          val pv = normVal (evalSub pattern)
          val evOpt = Option.map (fn ex => normVal (evalSub ex)) escape
          val anyNull =
            SqliteValue.isNull vv orelse SqliteValue.isNull pv
            orelse (case evOpt of SOME ev => SqliteValue.isNull ev | NONE => false)
        in
          if anyNull then (SqliteValue.Null, false)
          else
            let
              val txt = SqliteValue.toText vv
              val pat = SqliteValue.toText pv
              val () =
                case #maxLikePatternLength lims of
                  NONE => ()
                | SOME mx =>
                    if mx < 0 orelse String.size pat > mx then
                      raise ExprError "LIKE or GLOB pattern too complex"
                    else ()
              val matched =
                if isGlob then
                  globMatch {text = txt, pattern = pat}
                else
                  likeMatch
                    {text = txt,
                     pattern = pat,
                     escape = Option.map SqliteValue.toText evOpt,
                     caseSensitive = #caseSensitiveLike envRec}
            in
              (boolToVal (if negated then not matched else matched), false)
            end
        end
    | SqliteSql.EMatch {value, negated, pattern, matchOp} =>
        let
          val uOp = Ascii.toUpper matchOp
        in
          if uOp = "REGEXP" then
            let
              val vv = normVal (evalSub value)
              val pv = normVal (evalSub pattern)
            in
              if SqliteValue.isNull vv orelse SqliteValue.isNull pv then (SqliteValue.Null, false)
              else
                let
                  val patStr = SqliteValue.toText pv
                  val re =
                    Regex.compile
                      {dialect = Regex.XPath3_1, flags = Regex.defaultFlags, maxSteps = NONE}
                      patStr
                    handle Regex.RegexError {message, ...} =>
                      raise ExprError ("REGEXP error: " ^ message)
                  val matched =
                    Regex.isMatch (re, SqliteValue.toText vv)
                    handle Regex.RegexError {message, ...} =>
                      raise ExprError ("REGEXP error: " ^ message)
                in
                  (boolToVal (if negated then not matched else matched), false)
                end
            end
          else
            let
              val vv = evalSub value
              val pv = evalSub pattern
              val res = normVal (#evalMatch hooks (matchOp, vv, pv))
            in
              (if negated then not3vl res else res, false)
            end
        end
    | SqliteSql.ECall {name, distinct = _, args, star, filter, over} =>
        let
          val _ =
            case over of
              SOME _ => raise ExprError ("misuse of window function " ^ name ^ "()")
            | NONE => ()
          val _ =
            case filter of
              SOME _ => raise ExprError ("FILTER clause may only be used with aggregate functions")
            | NONE => ()
          val lowerName = Ascii.toLower name
        in
          if lowerName = "coalesce" andalso not star then
            if List.length args < 2 then
              raise ExprError "wrong number of arguments to function coalesce()"
            else
              let
                fun loop [] = (SqliteValue.Null, false)
                  | loop (a :: rest) =
                      let
                        val (v, isJ) = evalTypedSub a
                        val vn = normVal v
                      in
                        if not (SqliteValue.isNull vn) then (vn, isJ) else loop rest
                      end
              in
                loop args
              end
          else if lowerName = "nullif" andalso not star andalso List.length args = 2 then
            (case args of
               [a0, a1] =>
                 let
                   val (v0, j0) = evalTypedSub a0
                   val v0n = normVal v0
                   val v1n = normVal (evalSub a1)
                 in
                   case (v0n, v1n) of
                     (SqliteValue.Null, _) => (SqliteValue.Null, false)
                   | (_, SqliteValue.Null) => (v0n, j0)
                   | _ =>
                       let val coll = chooseCollation (hooks, env, a0, a1)
                       in
                         if SqliteValue.compareWith coll (v0n, v1n) = EQUAL then
                           (SqliteValue.Null, false)
                         else (v0n, j0)
                       end
                 end
             | _ => (SqliteValue.Null, false))
          else if lowerName = "ifnull" andalso not star then
            (case args of
               [a0, a1] =>
                 let
                   val (v0, j0) = evalTypedSub a0
                   val v0n = normVal v0
                 in
                   if not (SqliteValue.isNull v0n) then (v0n, j0)
                   else
                     let val (v1, j1) = evalTypedSub a1
                     in (normVal v1, j1)
                     end
                 end
             | _ =>
                 case #callFnWithSubtypes hooks of
                   SOME f =>
                     let
                       val argsWithSub = if star then [] else List.map evalTypedSub args
                       val (resV, isJ) = f (name, argsWithSub)
                     in
                       (normVal resV, isJ)
                     end
                 | NONE =>
                     let val argVals = if star then [] else List.map evalSub args
                     in (normVal (#callFn hooks (name, argVals)), false)
                     end)
          else if lowerName = "iif" andalso not star then
            (case args of
               [a0, a1, a2] =>
                 let
                   val cond = normVal (evalSub a0)
                   val (vr, jr) =
                     if SqliteValue.isTruthy cond then evalTypedSub a1
                     else evalTypedSub a2
                 in
                   (normVal vr, jr)
                 end
             | _ =>
                 case #callFnWithSubtypes hooks of
                   SOME f =>
                     let
                       val argsWithSub = if star then [] else List.map evalTypedSub args
                       val (resV, isJ) = f (name, argsWithSub)
                     in
                       (normVal resV, isJ)
                     end
                 | NONE =>
                     let val argVals = if star then [] else List.map evalSub args
                     in (normVal (#callFn hooks (name, argVals)), false)
                     end)
          else
            case #callFnWithSubtypes hooks of
              SOME f =>
                let
                  val argsWithSub = if star then [] else List.map evalTypedSub args
                  val (resV, isJ) = f (name, argsWithSub)
                in
                  (normVal resV, isJ)
                end
            | NONE =>
                let
                  val argVals = if star then [] else List.map evalSub args
                in
                  (normVal (#callFn hooks (name, argVals)), false)
                end
        end
    | SqliteSql.ESubquery query =>
        (case #evalSubquery hooks (query, env) of
           [] => (SqliteValue.Null, false)
         | [v] :: _ => (normVal v, false)
         | _ => raise ExprError "scalar subquery must return 1 column")
    | SqliteSql.EExists {negated, query} =>
        let
          val nonEmpty = not (List.null (#evalSubquery hooks (query, env)))
        in
          (boolToVal (if negated then not nonEmpty else nonEmpty), false)
        end
    | SqliteSql.ERaise {action, message} =>
        raise RaiseError {action = action, message = Option.getOpt (message, "")}
    | SqliteSql.ETuple _ => raise ExprError "row value misused"
    end

  and evalWithLimits (lims : limits) (hooks : eval_hooks) (env : env) (e : SqliteSql.expr) : SqliteValue.value =
    #1 (evalTypedWithLimits lims hooks env e)

  and eval (hooks : eval_hooks) (env : env) (e : SqliteSql.expr) : SqliteValue.value =
    let
      val lims = case #getLimits hooks of SOME f => f () | NONE => defaultLimits
    in
      evalWithLimits lims hooks env e
    end

  fun evalWithSubtypes (hooks : eval_hooks) (env : env) (e : SqliteSql.expr) : SqliteValue.value * bool =
    let
      val lims = case #getLimits hooks of SOME f => f () | NONE => defaultLimits
    in
      evalTypedWithLimits lims hooks env e
    end

  fun isTrueWithLimits (lims : limits) (hooks : eval_hooks) (env : env) (e : SqliteSql.expr) : bool =
    let val v = evalWithLimits lims hooks env e
    in not (SqliteValue.isNull v) andalso SqliteValue.isTruthy v
    end

  fun isTrue (hooks : eval_hooks) (env : env) (e : SqliteSql.expr) : bool =
    let
      val lims = case #getLimits hooks of SOME f => f () | NONE => defaultLimits
    in
      isTrueWithLimits lims hooks env e
    end

  fun checkStrictValue (col : SqliteSchemaInternal.column_info, v : SqliteValue.value) : SqliteValue.value =
    let
      val v' = SqliteValue.applyAffinity (#affinity col, normVal v)
      val tyU = Ascii.toUpper (Ascii.trim (#typeName col))
    in
      case v' of
        SqliteValue.Null => SqliteValue.Null
      | SqliteValue.Int _ =>
          if tyU = "INT" orelse tyU = "INTEGER" orelse tyU = "ANY" then v'
          else if tyU = "REAL" then SqliteValue.Real (SqliteValue.toReal v')
          else raise ExprError ("cannot store INTEGER value in " ^ tyU ^ " column " ^ #name col)
      | SqliteValue.Real _ =>
          if tyU = "REAL" orelse tyU = "ANY" then v'
          else raise ExprError ("cannot store REAL value in " ^ tyU ^ " column " ^ #name col)
      | SqliteValue.Text _ =>
          if tyU = "TEXT" orelse tyU = "ANY" then v'
          else raise ExprError ("cannot store TEXT value in " ^ tyU ^ " column " ^ #name col)
      | SqliteValue.Blob _ =>
          if tyU = "BLOB" orelse tyU = "ANY" then v'
          else raise ExprError ("cannot store BLOB value in " ^ tyU ^ " column " ^ #name col)
    end

  fun evalDefaultExpr (hooks : eval_hooks) (defOpt : SqliteSql.expr option) : SqliteValue.value =
    case defOpt of
      NONE => SqliteValue.Null
    | SOME e => eval hooks emptyEnv e

  fun evalGeneratedColumns (hooks : eval_hooks)
                           (tbl : SqliteSchemaInternal.table_info,
                            rowidOpt : Int64.int option,
                            baseVals : SqliteValue.value list) : SqliteValue.value list =
    let
      val cols = #columns tbl
      val n = List.length cols
      val baseVec = Vector.fromList baseVals
      val baseLen = Vector.length baseVec
      val arr = Array.tabulate (n, fn i =>
        if i < baseLen then Vector.sub (baseVec, i) else SqliteValue.Null)
      val colVec = Vector.fromList cols
      val isGen = Vector.tabulate (n, fn i => Option.isSome (#generated (Vector.sub (colVec, i))))
      val computed = Array.tabulate (n, fn i => not (Vector.sub (isGen, i)))
      val visiting = Array.array (n, false)

      val colIdxMap : int StringMap.map =
        let
          fun build (i, m) =
            if i >= n then m
            else build (i + 1, StringMap.insert (m, norm (#name (Vector.sub (colVec, i))), i))
        in
          build (0, StringMap.empty)
        end

      val tblNameNorm = norm (#name tbl)
      fun tblMatches ({schema = scOpt, table = tOpt, column = _} : col_ref) : bool =
        (case scOpt of NONE => true | SOME _ => false)
        andalso (case tOpt of NONE => true | SOME t => norm t = tblNameNorm)

      fun currentVals () : SqliteValue.value list =
        Array.foldr (fn (x, acc) => x :: acc) [] arr

      fun getCol (i : int) : SqliteValue.value =
        if Array.sub (computed, i) then Array.sub (arr, i)
        else if Array.sub (visiting, i) then
          raise ExprError ("cyclic generated column dependency: " ^ #name (Vector.sub (colVec, i)))
        else
          let
            val col = Vector.sub (colVec, i)
            val () = Array.update (visiting, i, true)
            val vRaw =
              (case #generated col of
                 NONE => Array.sub (arr, i)
               | SOME (genExpr, _) =>
                   let
                     val env0 = Env
                       {lookupCol = fn cr =>
                          if not (tblMatches cr) then NONE
                          else
                            (case StringMap.find (colIdxMap, norm (#column cr)) of
                               SOME j => SOME (getCol j)
                             | NONE =>
                                 if isRowidAliasName (#column cr) andalso not (#withoutRowid tbl) then
                                   Option.map SqliteValue.Int rowidOpt
                                 else NONE),
                        lookupAffinity = fn cr =>
                          if not (tblMatches cr) then NONE
                          else
                            (case StringMap.find (colIdxMap, norm (#column cr)) of
                               SOME j => SOME (#affinity (Vector.sub (colVec, j)))
                             | NONE =>
                                 if isRowidAliasName (#column cr) andalso not (#withoutRowid tbl) then
                                   SOME SqliteValue.AffinityInteger
                                 else NONE),
                        lookupCollation = fn cr =>
                          if not (tblMatches cr) then NONE
                          else
                            (case StringMap.find (colIdxMap, norm (#column cr)) of
                               SOME j => SOME (#collation (Vector.sub (colVec, j)))
                             | NONE => NONE),
                        caseSensitiveLike = false,
                        outer = NONE}
                   in
                     eval hooks env0 genExpr
                   end)
              handle ex => (Array.update (visiting, i, false); raise ex)
            val v = SqliteValue.applyAffinity (#affinity col, vRaw)
          in
            Array.update (visiting, i, false);
            Array.update (arr, i, v);
            Array.update (computed, i, true);
            v
          end

      fun loop i = if i >= n then () else (ignore (getCol i); loop (i + 1))
    in
      loop 0;
      currentVals ()
    end

  fun evalCheckConstraints (hooks : eval_hooks)
                           (tbl : SqliteSchemaInternal.table_info,
                            rowidOpt : Int64.int option,
                            fullRowVals : SqliteValue.value list) : bool =
    let
      val env = tableRowEnv
        {schema = NONE,
         table = NONE,
         tblInfo = tbl,
         rowVals = fullRowVals,
         rowid = rowidOpt,
         outer = NONE}
    in
      List.all (fn ce =>
        let val v = normVal (eval hooks env ce)
        in SqliteValue.isNull v orelse SqliteValue.isTruthy v
        end) (#checkExprs tbl)
    end
end
