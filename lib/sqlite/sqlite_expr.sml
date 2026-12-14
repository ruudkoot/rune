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

  fun norm (s : string) : string = Ascii.toLower s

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

  fun normVal (v : SqliteValue.value) : SqliteValue.value =
    case v of
      SqliteValue.Real r => if Real.isNan r then SqliteValue.Null else v
    | _ => v

  fun boolToVal (b : bool) : SqliteValue.value =
    SqliteValue.Int (if b then 1 else 0)

  fun not3vl (v : SqliteValue.value) : SqliteValue.value =
    case normVal v of
      SqliteValue.Null => SqliteValue.Null
    | other => boolToVal (not (SqliteValue.isTruthy other))

  (* Pattern matching: LIKE & GLOB over UTF-8 code points *)
  fun foldAsciiCodePoint (cp : int) : int =
    if cp >= 65 andalso cp <= 90 then cp + 32 else cp

  datatype like_tok =
      LikeAnySeq
    | LikeAnyOne
    | LikeLit of int

  fun compileLikePattern (pat : string, escOpt : string option, caseSens : bool) : like_tok list =
    let
      val escCpOpt : int option =
        case escOpt of
          NONE => NONE
        | SOME es =>
            (case Utf8.explode es of
               [cp] => SOME cp
             | _ => raise ExprError "ESCAPE expression must be a single character")
      val patCps = Utf8.explode pat
      val foldCp = if caseSens then (fn x => x) else foldAsciiCodePoint
      fun loop (xs, acc) =
        case xs of
          [] => SOME (List.rev acc)
        | cp :: rest =>
            if escCpOpt = SOME cp then
              (case rest of
                 [] => NONE (* trailing escape never matches *)
               | nextCp :: rest2 => loop (rest2, LikeLit (foldCp nextCp) :: acc))
            else if cp = 37 (* '%' *) then
              case acc of
                LikeAnySeq :: _ => loop (rest, acc)
              | _ => loop (rest, LikeAnySeq :: acc)
            else if cp = 95 (* '_' *) then
              loop (rest, LikeAnyOne :: acc)
            else
              loop (rest, LikeLit (foldCp cp) :: acc)
    in
      case loop (patCps, []) of
        SOME toks => toks
      | NONE => [LikeLit ~1]
    end

  fun matchLikeToks (toks : like_tok list, s : string, caseSens : bool) : bool =
    let
      val patVec = Vector.fromList toks
      val plen = Vector.length patVec
      val foldCp = if caseSens then (fn x => x) else foldAsciiCodePoint
      val strVec = Vector.fromList (List.map foldCp (Utf8.explode s))
      val slen = Vector.length strVec
      fun step (pi : int, si : int, starPi : int, starSi : int) : bool =
        if si < slen then
          if pi < plen then
            case Vector.sub (patVec, pi) of
              LikeAnySeq => step (pi + 1, si, pi + 1, si)
            | LikeAnyOne => step (pi + 1, si + 1, starPi, starSi)
            | LikeLit cp =>
                if Vector.sub (strVec, si) = cp then step (pi + 1, si + 1, starPi, starSi)
                else if starPi >= 0 then step (starPi, starSi + 1, starPi, starSi + 1)
                else false
          else if starPi >= 0 then
            step (starPi, starSi + 1, starPi, starSi + 1)
          else false
        else
          let
            fun restAllWild i =
              if i >= plen then true
              else
                case Vector.sub (patVec, i) of
                  LikeAnySeq => restAllWild (i + 1)
                | _ => false
          in
            restAllWild pi
          end
    in
      step (0, 0, ~1, ~1)
    end

  fun likeMatch {text : string, pattern : string, escape : string option, caseSensitive : bool} : bool =
    let
      val toks = compileLikePattern (pattern, escape, caseSensitive)
    in
      matchLikeToks (toks, text, caseSensitive)
    end

  datatype glob_tok =
      GlobStar
    | GlobQMark
    | GlobLit of int
    | GlobClass of {negated : bool, ranges : (int * int) list}
    | GlobInvalid

  fun parseGlobClass (cps : int list) : (glob_tok * int list) =
    let
      val (neg, rest0) =
        case cps of
          94 (* '^' *) :: r => (true, r)
        | _ => (false, cps)
      val (firstClose, rest1) =
        case rest0 of
          93 (* ']' *) :: r => ([(93, 93)], r)
        | _ => ([], rest0)
      fun loop (xs, ranges) =
        case xs of
          [] => (GlobInvalid, [])
        | 93 (* ']' *) :: r =>
            (GlobClass {negated = neg, ranges = List.rev ranges}, r)
        | c1 :: 45 (* '-' *) :: c2 :: r =>
            if c2 = 93 then
              (GlobClass {negated = neg, ranges = List.rev ((45, 45) :: (c1, c1) :: ranges)}, r)
            else
              loop (r, (c1, c2) :: ranges)
        | c1 :: r => loop (r, (c1, c1) :: ranges)
    in
      loop (rest1, firstClose)
    end

  fun compileGlob (pat : string) : glob_tok list =
    let
      fun loop (cps, acc) =
        case cps of
          [] => List.rev acc
        | 42 (* '*' *) :: r =>
            (case acc of
               GlobStar :: _ => loop (r, acc)
             | _ => loop (r, GlobStar :: acc))
        | 63 (* '?' *) :: r => loop (r, GlobQMark :: acc)
        | 91 (* '[' *) :: r =>
            let val (tok, r') = parseGlobClass r
            in
              case tok of
                GlobInvalid => [GlobInvalid]
              | _ => loop (r', tok :: acc)
            end
        | c :: r => loop (r, GlobLit c :: acc)
    in
      loop (Utf8.explode pat, [])
    end

  fun matchGlobClass (negated : bool, ranges : (int * int) list, cp : int) : bool =
    let
      val hit = List.exists (fn (lo, hi) => cp >= lo andalso cp <= hi) ranges
    in
      if negated then not hit else hit
    end

  fun globMatch {text : string, pattern : string} : bool =
    let
      val toks = compileGlob pattern
    in
      if List.exists (fn t => case t of GlobInvalid => true | _ => false) toks then false
      else
        let
          val patVec = Vector.fromList toks
          val plen = Vector.length patVec
          val strVec = Vector.fromList (Utf8.explode text)
          val slen = Vector.length strVec
          fun step (pi : int, si : int, starPi : int, starSi : int) : bool =
            if si < slen then
              if pi < plen then
                case Vector.sub (patVec, pi) of
                  GlobStar => step (pi + 1, si, pi + 1, si)
                | GlobQMark => step (pi + 1, si + 1, starPi, starSi)
                | GlobLit cp =>
                    if Vector.sub (strVec, si) = cp then step (pi + 1, si + 1, starPi, starSi)
                    else if starPi >= 0 then step (starPi, starSi + 1, starPi, starSi + 1)
                    else false
                | GlobClass {negated, ranges} =>
                    if matchGlobClass (negated, ranges, Vector.sub (strVec, si)) then
                      step (pi + 1, si + 1, starPi, starSi)
                    else if starPi >= 0 then
                      step (starPi, starSi + 1, starPi, starSi + 1)
                    else false
                | GlobInvalid => false
              else if starPi >= 0 then
                step (starPi, starSi + 1, starPi, starSi + 1)
              else false
            else
              let
                fun restAllStar i =
                  if i >= plen then true
                  else
                    case Vector.sub (patVec, i) of
                      GlobStar => restAllStar (i + 1)
                    | _ => false
              in
                restAllStar pi
              end
        in
          step (0, 0, ~1, ~1)
        end
    end

  (* Basic JSON1 -> / ->> support for defaultHooks *)
  fun parseJsonPath (p : string) : string list =
    let
      val n = String.size p
      fun readIdent (i, acc) =
        if i >= n then (String.implode (List.rev acc), i)
        else
          let val c = String.sub (p, i)
          in
            if c = #"." orelse c = #"[" then (String.implode (List.rev acc), i)
            else readIdent (i + 1, c :: acc)
          end
      fun readBracket (i, acc) =
        if i >= n then raise ExprError ("bad JSON path: " ^ p)
        else
          let val c = String.sub (p, i)
          in
            if c = #"]" then (String.implode (List.rev acc), i + 1)
            else readBracket (i + 1, c :: acc)
          end
      fun loop (i, acc) =
        if i >= n then List.rev acc
        else
          let val c = String.sub (p, i)
          in
            if c = #"." then
              let val (k, ni) = readIdent (i + 1, [])
              in loop (ni, k :: acc)
              end
            else if c = #"[" then
              let val (k, ni) = readBracket (i + 1, [])
              in loop (ni, ("[" ^ k ^ "]") :: acc)
              end
            else raise ExprError ("bad JSON path: " ^ p)
          end
    in
      if p = "$" then []
      else if String.isPrefix "$" p then loop (1, [])
      else [p]
    end

  fun jsonLookup (jv : Json.value, segs : string list) : Json.value option =
    case segs of
      [] => SOME jv
    | seg :: rest =>
        if String.isPrefix "[" seg andalso String.isSuffix "]" seg then
          let
            val inner = String.substring (seg, 1, String.size seg - 2)
          in
            case jv of
              Json.Array xs =>
                (case Int.fromString inner of
                   SOME idx =>
                     if idx >= 0 andalso idx < List.length xs then
                       jsonLookup (List.nth (xs, idx), rest)
                     else NONE
                 | NONE => NONE)
            | _ => NONE
          end
        else
          case jv of
            Json.Object kvs =>
              (case List.find (fn (k, _) => k = seg) kvs of
                 SOME (_, v) => jsonLookup (v, rest)
               | NONE => NONE)
          | Json.Array xs =>
              (case Int.fromString seg of
                 SOME idx =>
                   if idx >= 0 andalso idx < List.length xs then
                     jsonLookup (List.nth (xs, idx), rest)
                   else NONE
               | NONE => NONE)
          | _ => NONE

  fun jsonToSqlArrow (extractText : bool, jv : Json.value) : SqliteValue.value =
    if not extractText then
      SqliteValue.Text (Json.encode jv)
    else
      case jv of
        Json.Null => SqliteValue.Null
      | Json.Bool true => SqliteValue.Int 1
      | Json.Bool false => SqliteValue.Int 0
      | Json.String s => SqliteValue.Text s
      | Json.Number s =>
          let
            val smlNum = String.map (fn c => if c = #"-" then #"~" else c) s
            val isFloat = CharVector.exists (fn c => c = #"." orelse c = #"e" orelse c = #"E") s
          in
            if not isFloat then
              (case IntInf.fromString smlNum of
                 SOME iv =>
                   let
                     val minI = Int64.toLarge (Option.valOf Int64.minInt)
                     val maxI = Int64.toLarge (Option.valOf Int64.maxInt)
                   in
                     if iv >= minI andalso iv <= maxI then SqliteValue.Int (Int64.fromLarge iv)
                     else SqliteValue.Real (Option.getOpt (Real.fromString smlNum, 0.0))
                   end
               | NONE => SqliteValue.Text s)
            else
              case Real.fromString smlNum of
                SOME r => if Real.isNan r then SqliteValue.Null else SqliteValue.Real r
              | NONE => SqliteValue.Text s
          end
      | Json.Array _ => SqliteValue.Text (Json.encode jv)
      | Json.Object _ => SqliteValue.Text (Json.encode jv)

  fun defaultJsonArrow (extractText : bool, lhs : SqliteValue.value, rhs : SqliteValue.value)
      : SqliteValue.value =
    case (normVal lhs, normVal rhs) of
      (SqliteValue.Null, _) => SqliteValue.Null
    | (_, SqliteValue.Null) => SqliteValue.Null
    | _ =>
        let
          val jsonStr = SqliteValue.toText lhs
          val pathStr = SqliteValue.toText rhs
          val jv =
            Json.decode jsonStr
            handle Json.Syntax (_, msg) => raise ExprError ("malformed JSON: " ^ msg)
          val segs = parseJsonPath pathStr
        in
          case jsonLookup (jv, segs) of
            NONE => SqliteValue.Null
          | SOME found => jsonToSqlArrow (extractText, found)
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
    | ("coalesce", xs) =>
        (case List.find (fn v => not (SqliteValue.isNull v)) xs of
           SOME v => normVal v
         | NONE => SqliteValue.Null)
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
         | SqliteValue.Blob b => SqliteValue.Text (Hex.encodeBytesUpper b)
         | other => SqliteValue.Text (Hex.encodeBytesUpper (Byte.stringToBytes (SqliteValue.toText other))))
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
        if SqliteValue.isNull v orelse SqliteValue.isNull startV then SqliteValue.Null
        else
          let
            val cps = Vector.fromList (Utf8.explode (SqliteValue.toText v))
            val n = Vector.length cps
            val st0 = Int64.toInt (SqliteValue.toInt64 startV)
            val st = if st0 > 0 then st0 - 1 else if st0 < 0 then Int.max (0, n + st0) else 0
            val len = if st0 = 0 then Int.max (0, n - 1) else Int.max (0, n - st)
            val effSt = if st0 = 0 then 0 else st
            fun sliceCps (i, k, acc) =
              if k <= 0 orelse i >= n then Utf8.implode (List.rev acc)
              else sliceCps (i + 1, k - 1, Vector.sub (cps, i) :: acc)
          in
            SqliteValue.Text (sliceCps (effSt, len, []))
          end
    | ("substr", [v, startV, lenV]) =>
        if SqliteValue.isNull v orelse SqliteValue.isNull startV orelse SqliteValue.isNull lenV then
          SqliteValue.Null
        else
          let
            val cps = Vector.fromList (Utf8.explode (SqliteValue.toText v))
            val n = Vector.length cps
            val st0 = Int64.toInt (SqliteValue.toInt64 startV)
            val ln0 = Int64.toInt (SqliteValue.toInt64 lenV)
            val (effSt, effLen) =
              if ln0 >= 0 then
                let
                  val st = if st0 > 0 then st0 - 1 else if st0 < 0 then Int.max (0, n + st0) else 0
                  val ln = if st0 = 0 then Int.max (0, ln0 - 1) else ln0
                in (st, ln)
                end
              else
                let
                  val endPos = if st0 > 0 then st0 - 1 else if st0 < 0 then n + st0 else 0
                  val rawSt = endPos + ln0
                  val effS = Int.max (0, rawSt)
                  val effE = Int.min (n, endPos)
                in (effS, Int.max (0, effE - effS))
                end
            fun sliceCps (i, k, acc) =
              if k <= 0 orelse i >= n then Utf8.implode (List.rev acc)
              else sliceCps (i + 1, k - 1, Vector.sub (cps, i) :: acc)
          in
            SqliteValue.Text (sliceCps (effSt, effLen, []))
          end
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

  (* Cast semantics matching SQLite CAST(x AS type) *)
  fun castAsNumeric (v : SqliteValue.value) : SqliteValue.value =
    case normVal v of
      SqliteValue.Null => SqliteValue.Null
    | SqliteValue.Int i => SqliteValue.Int i
    | SqliteValue.Real r =>
        let
          val minI = ~9223372036854775808.0
          val maxI = 9223372036854775808.0
        in
          if Real.isFinite r andalso r >= minI andalso r < maxI andalso Real.== (Real.realTrunc r, r) then
            SqliteValue.Int (Int64.fromLarge (Real.toLargeInt IEEEReal.TO_ZERO r))
          else SqliteValue.Real r
        end
    | SqliteValue.Text s =>
        let
          val r = SqliteValue.toReal (SqliteValue.Text s)
          val i = SqliteValue.toInt64 (SqliteValue.Text s)
          val minI = ~9223372036854775808.0
          val maxI = 9223372036854775808.0
        in
          if Real.isFinite r andalso r >= minI andalso r < maxI andalso Real.== (Real.realTrunc r, r) then
            let
              (* Distinguish exact integer prefix vs out-of-range float text like 9223372036854775808 *)
              val ri = Real.fromLargeInt (Int64.toLarge i)
            in
              if Real.== (ri, r) then SqliteValue.Int i else SqliteValue.Real r
            end
          else SqliteValue.Real r
        end
    | SqliteValue.Blob b => castAsNumeric (SqliteValue.Text (Byte.bytesToString b))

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
        else if a1 = SqliteValue.AffinityBlob then
          (SOME a2, NONE)
        else if a2 = SqliteValue.AffinityBlob then
          (NONE, SOME a1)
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
             (case (l, r) of
                (SqliteSql.ETuple ls, SqliteSql.ETuple rs) =>
                  (compareTuples lims hooks env (opKind, ls, rs), false)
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
                  end))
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
          val ge = evalSub (SqliteSql.EBinary (SqliteSql.OpGe, value, low))
          val le = evalSub (SqliteSql.EBinary (SqliteSql.OpLe, value, high))
          val both =
            if not (SqliteValue.isNull ge) andalso not (SqliteValue.isTruthy ge) then
              SqliteValue.Int 0
            else if not (SqliteValue.isNull le) andalso not (SqliteValue.isTruthy le) then
              SqliteValue.Int 0
            else if SqliteValue.isNull ge orelse SqliteValue.isNull le then
              SqliteValue.Null
            else
              SqliteValue.Int 1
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
                             val (a1, a2) = comparisonAffinities (exprAffinity (env, lx), exprAffinity (env, rx))
                             val lv' = applyOptAff (a1, lv)
                             val rv' = applyOptAff (a2, evalSub rx)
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
                         val (a1, a2) = comparisonAffinities (lAff, exprAffinity (env, it))
                         val lv' = applyOptAff (a1, lv)
                         val rv' = applyOptAff (a2, evalSub it)
                       in
                         case compareScalarPair (coll, SqliteSql.OpEq, lv', rv') of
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
          if lowerName = "coalesce" andalso not star andalso not (List.null args) then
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
          else if lowerName = "ifnull" andalso not star andalso List.length args = 2 then
            let
              val (v0, j0) = evalTypedSub (List.nth (args, 0))
              val v0n = normVal v0
            in
              if not (SqliteValue.isNull v0n) then (v0n, j0)
              else
                let val (v1, j1) = evalTypedSub (List.nth (args, 1))
                in (normVal v1, j1)
                end
            end
          else if lowerName = "iif" andalso not star andalso List.length args = 3 then
            let
              val cond = normVal (evalSub (List.nth (args, 0)))
              val (vr, jr) =
                if SqliteValue.isTruthy cond then evalTypedSub (List.nth (args, 1))
                else evalTypedSub (List.nth (args, 2))
            in
              (normVal vr, jr)
            end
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
      val arr = Array.tabulate (n, fn i =>
        if i < List.length baseVals then List.nth (baseVals, i) else SqliteValue.Null)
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
