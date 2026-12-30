(* file: lib/sqlite/sqlite_json1.sml *)
(* SQLite 3 JSON1 scalar/aggregate functions and eponymous read-only virtual
   tables (`json_each`, `json_tree`) over `lib/json`, `lib/unicode`,
   `SqliteValue`, and `SqliteVtab`. *)
structure SqliteJson1 =
struct
  exception JsonError of string

  datatype arg_val =
      Plain of SqliteValue.value
    | JsonTagged of SqliteValue.value

  datatype path_step = datatype SqliteUtil.json_path_step

  (* ---- JSON5 & Strict RFC 8259 parsing via lib/json ---- *)

  val maxJsonPathDepth : int = 1000

  fun normalizeJson5Number (s : string) : Json.value =
    if s = "NaN" orelse s = "+NaN" orelse s = "-NaN" then Json.Null
    else if s = "Infinity" orelse s = "+Infinity" then Json.Number "9e999"
    else if s = "-Infinity" then Json.Number "-9e999"
    else
      let
        val n = String.size s
        val (neg, body) =
          if n > 0 andalso String.sub (s, 0) = #"-" then (true, String.extract (s, 1, NONE))
          else if n > 0 andalso String.sub (s, 0) = #"+" then (false, String.extract (s, 1, NONE))
          else (false, s)
        val bn = String.size body
      in
        if bn >= 2 andalso String.sub (body, 0) = #"0"
           andalso (String.sub (body, 1) = #"x" orelse String.sub (body, 1) = #"X") then
          let
            fun parseHex (i, acc : IntInf.int) =
              if i >= bn then acc
              else
                case Hex.digitVal (String.sub (body, i)) of
                  SOME d => parseHex (i + 1, IntInf.+ (IntInf.* (acc, 16), IntInf.fromInt d))
                | NONE => raise JsonError ("malformed JSON number: " ^ s)
            val v = parseHex (2, 0)
            val txt =
              if neg andalso IntInf.> (v, 0) then "-" ^ IntInf.toString v
              else IntInf.toString v
          in
            Json.Number txt
          end
        else
          let
            val b1 =
              if bn > 0 andalso String.sub (body, 0) = #"." then "0" ^ body
              else body
            val l1 = String.size b1
            fun findDot i =
              if i >= l1 then NONE
              else if String.sub (b1, i) = #"." then SOME i
              else findDot (i + 1)
            val b2 =
              case findDot 0 of
                NONE => b1
              | SOME di =>
                  if di + 1 >= l1 then b1 ^ "0"
                  else
                    let val nextC = String.sub (b1, di + 1)
                    in
                      if nextC = #"e" orelse nextC = #"E" then
                        String.substring (b1, 0, di + 1) ^ "0" ^ String.extract (b1, di + 1, NONE)
                      else b1
                    end
          in
            Json.Number ((if neg then "-" else "") ^ b2)
          end
      end

  fun normalizeJson5Value (jv : Json.value) : Json.value =
    case jv of
      Json.Null => Json.Null
    | Json.Bool b => Json.Bool b
    | Json.String s => Json.String s
    | Json.Number s => normalizeJson5Number s
    | Json.Array xs => Json.Array (List.map normalizeJson5Value xs)
    | Json.Object kvs => Json.Object (List.map (fn (k, v) => (k, normalizeJson5Value v)) kvs)

  fun parseJsonStrictOrJson5 (s : string) : Json.value =
    (Json.decode s)
    handle JsonPos.JsonError _ =>
      let
        val raw =
          Json.parseWith JsonConfig.json5 s
          handle JsonPos.JsonError err => raise JsonError ("malformed JSON: " ^ #message err)
      in
        normalizeJson5Value raw
      end

  fun parseArgToJson (arg : arg_val) : Json.value =
    case arg of
      JsonTagged (SqliteValue.Text s) => parseJsonStrictOrJson5 s
    | JsonTagged v => SqliteUtil.valToJson JsonError v
    | Plain v => SqliteUtil.valToJson JsonError v

  fun parseInputJsonVal (v : SqliteValue.value) : Json.value option =
    case v of
      SqliteValue.Null => NONE
    | SqliteValue.Blob _ => raise JsonError "JSON cannot hold BLOB values"
    | SqliteValue.Int i => SOME (Json.Number (SqliteValue.toText (SqliteValue.Int i)))
    | SqliteValue.Real r =>
        if not (Real.isFinite r) then NONE
        else SOME (Json.Number (SqliteValue.toText (SqliteValue.Real r)))
    | SqliteValue.Text s => SOME (parseJsonStrictOrJson5 s)

  fun jsonNumberToSql (numStr : string) : SqliteValue.value =
    let
      val isFloat =
        CharVector.exists (fn c => c = #"." orelse c = #"e" orelse c = #"E") numStr
      val smlStr =
        String.translate
          (fn #"-" => "~" | #"+" => "" | #"e" => "E" | c => String.str c)
          numStr
      fun parseReal () =
        let
          val parsed =
            Real.fromString smlStr
            handle Overflow =>
              if String.size numStr > 0 andalso String.sub (numStr, 0) = #"-" then SOME Real.negInf
              else SOME Real.posInf
        in
          case parsed of
            SOME rv => if Real.isNan rv then SqliteValue.Null else SqliteValue.Real rv
          | NONE =>
              if String.isSubstring "9e999" numStr orelse String.isSubstring "9E999" numStr then
                if String.size numStr > 0 andalso String.sub (numStr, 0) = #"-" then
                  SqliteValue.Real Real.negInf
                else
                  SqliteValue.Real Real.posInf
              else
                SqliteValue.Null
        end
    in
      if not isFloat then
        case (Int64.fromString smlStr handle Overflow => NONE) of
          SOME iv => SqliteValue.Int iv
        | NONE => parseReal ()
      else
        parseReal ()
    end

  fun jsonToSqlVal (jv : Json.value) : SqliteValue.value =
    case jv of
      Json.Null => SqliteValue.Null
    | Json.Bool true => SqliteValue.Int (1 : Int64.int)
    | Json.Bool false => SqliteValue.Int (0 : Int64.int)
    | Json.Number s => jsonNumberToSql s
    | Json.String s => SqliteValue.Text s
    | Json.Array _ => SqliteValue.Text (Json.encode jv)
    | Json.Object _ => SqliteValue.Text (Json.encode jv)

  fun jsonTypeName (jv : Json.value) : string =
    case jv of
      Json.Null => "null"
    | Json.Bool true => "true"
    | Json.Bool false => "false"
    | Json.Number s =>
        if CharVector.exists (fn c => c = #"." orelse c = #"e" orelse c = #"E") s then "real"
        else "integer"
    | Json.String _ => "text"
    | Json.Array _ => "array"
    | Json.Object _ => "object"

  (* ---- JSON Path parsing and evaluation ---- *)

  fun checkPathDepth (steps : path_step list) : path_step list =
    if List.length steps > maxJsonPathDepth then
      raise JsonError "JSON path too deep"
    else steps

  fun parsePath (p : string) : path_step list =
    checkPathDepth (SqliteUtil.parseJsonPath JsonError p)

  fun parseArrowPath (v : SqliteValue.value) : path_step list =
    checkPathDepth (SqliteUtil.parseJsonArrowVal JsonError v)

  val resolveArrayIdx = SqliteUtil.resolveArrayIdx
  val extractAtPath = SqliteUtil.extractAtPath

  fun checkJsonSizeBound (onTooBig : string -> exn, limit : int, jv : Json.value) : unit =
    if limit < 0 then raise onTooBig "string or blob too big"
    else
      let
        val used = ref 0
        fun addBytes k =
          if k > limit - !used then raise onTooBig "string or blob too big"
          else used := !used + k
        fun walk node =
          case node of
            Json.Null => addBytes 4
          | Json.Bool true => addBytes 4
          | Json.Bool false => addBytes 5
          | Json.Number s => addBytes (String.size s)
          | Json.String s => addBytes (String.size s + 2)
          | Json.Array xs =>
              let
                fun lp ([], first) = addBytes 2
                  | lp (x :: rest, first) =
                      (if not first then addBytes 1 else ();
                       walk x;
                       lp (rest, false))
              in
                lp (xs, true)
              end
          | Json.Object kvs =>
              let
                fun lp ([], first) = addBytes 2
                  | lp ((k, v) :: rest, first) =
                      (if not first then addBytes 1 else ();
                       addBytes (String.size k + 3);
                       walk v;
                       lp (rest, false))
              in
                lp (kvs, true)
              end
      in
        walk jv
      end

  fun encodeBounded (onTooBig : string -> exn, limitOpt : int option, jv : Json.value) : string =
    case limitOpt of
      NONE => Json.encode jv
    | SOME limit =>
        let
          val () = checkJsonSizeBound (onTooBig, limit, jv)
          val s = Json.encode jv
          val () = if String.size s > limit then raise onTooBig "string or blob too big" else ()
        in
          s
        end

  datatype mutate_mode =
      MutInsert
    | MutReplace
    | MutSet

  fun mutateAtPath (mode : mutate_mode, jv : Json.value, steps : path_step list, newVal : Json.value) : Json.value =
    case steps of
      [] =>
        (case mode of
           MutInsert => jv
         | MutReplace => newVal
         | MutSet => newVal)
    | [lastStep] =>
        (case (jv, lastStep) of
           (Json.Object kvs, KeyStep k) =>
             let
               fun exists [] = false
                 | exists ((key, _) :: xs) = key = k orelse exists xs
               fun replaceFirst [] = []
                 | replaceFirst ((key, v) :: xs) =
                     if key = k then (key, newVal) :: xs
                     else (key, v) :: replaceFirst xs
             in
               if exists kvs then
                 (case mode of
                    MutInsert => jv
                  | MutReplace => Json.Object (replaceFirst kvs)
                  | MutSet => Json.Object (replaceFirst kvs))
               else
                 (case mode of
                    MutReplace => jv
                  | MutInsert => Json.Object (kvs @ [(k, newVal)])
                  | MutSet => Json.Object (kvs @ [(k, newVal)]))
             end
         | (Json.Array xs, TailAppend) =>
             (case mode of
                MutReplace => jv
              | MutInsert => Json.Array (xs @ [newVal])
              | MutSet => Json.Array (xs @ [newVal]))
         | (Json.Array xs, _) =>
             (case resolveArrayIdx (List.length xs, lastStep) of
                NONE => jv
              | SOME idx =>
                  (case mode of
                     MutInsert => jv
                   | MutReplace =>
                       Json.Array (SqliteUtil.listReplaceAt (xs, idx, fn _ => newVal))
                   | MutSet =>
                       Json.Array (SqliteUtil.listReplaceAt (xs, idx, fn _ => newVal))))
         | _ => jv)
    | step :: rest =>
        (case (jv, step) of
           (Json.Object kvs, KeyStep k) =>
             let
               fun updateFirst [] = []
                 | updateFirst ((key, v) :: xs) =
                     if key = k then (key, mutateAtPath (mode, v, rest, newVal)) :: xs
                     else (key, v) :: updateFirst xs
             in
               Json.Object (updateFirst kvs)
             end
         | (Json.Array xs, _) =>
             (case resolveArrayIdx (List.length xs, step) of
                NONE => jv
              | SOME idx =>
                  Json.Array
                    (SqliteUtil.listReplaceAt (xs, idx, fn el => mutateAtPath (mode, el, rest, newVal))))
         | _ => jv)

  fun removeAtPath (jv : Json.value, steps : path_step list) : Json.value option =
    case steps of
      [] => NONE
    | [lastStep] =>
        (case (jv, lastStep) of
           (Json.Object kvs, KeyStep k) =>
             let
               fun removeFirst [] = []
                 | removeFirst ((key, v) :: xs) =
                     if key = k then xs
                     else (key, v) :: removeFirst xs
             in
               SOME (Json.Object (removeFirst kvs))
             end
         | (Json.Array xs, _) =>
             (case resolveArrayIdx (List.length xs, lastStep) of
                NONE => SOME jv
              | SOME idx =>
                  let
                    fun dropIdx (_, []) = []
                      | dropIdx (i, x :: rest) =
                          if i = idx then rest else x :: dropIdx (i + 1, rest)
                  in
                    SOME (Json.Array (dropIdx (0, xs)))
                  end)
         | _ => SOME jv)
    | step :: rest =>
        (case (jv, step) of
           (Json.Object kvs, KeyStep k) =>
             let
               fun updateFirst [] = []
                 | updateFirst ((key, v) :: xs) =
                     if key = k then
                       case removeAtPath (v, rest) of
                         NONE => xs
                       | SOME v2 => (key, v2) :: xs
                     else (key, v) :: updateFirst xs
             in
               SOME (Json.Object (updateFirst kvs))
             end
         | (Json.Array xs, _) =>
             (case resolveArrayIdx (List.length xs, step) of
                NONE => SOME jv
              | SOME idx =>
                  let
                    fun loop (_, []) = []
                      | loop (i, x :: restXs) =
                          if i = idx then
                            case removeAtPath (x, rest) of
                              NONE => restXs
                            | SOME x2 => x2 :: restXs
                          else x :: loop (i + 1, restXs)
                  in
                    SOME (Json.Array (loop (0, xs)))
                  end)
         | _ => SOME jv)

  (* ---- RFC 7396 JSON Merge Patch delegated to JsonPatch.applyMergePatch ---- *)

  (* ---- Public scalar JSON1 functions ---- *)

  fun fnJsonBounded (onTooBig : string -> exn, limitOpt : int option, args : SqliteValue.value list)
      : SqliteValue.value =
    case args of
      [v] =>
        (case parseInputJsonVal v of
           NONE => SqliteValue.Null
         | SOME jv => SqliteValue.Text (encodeBounded (onTooBig, limitOpt, jv)))
    | _ => raise JsonError "json() takes 1 argument"

  fun fnJson (args : SqliteValue.value list) : SqliteValue.value =
    fnJsonBounded (JsonError, NONE, args)

  fun fnJsonArrayTaggedBounded (onTooBig : string -> exn, limitOpt : int option, args : arg_val list)
      : SqliteValue.value =
    let
      val () =
        case limitOpt of
          NONE => ()
        | SOME limit =>
            if limit < 2 then raise onTooBig "string or blob too big"
            else
              let
                fun minArgLen (Plain (SqliteValue.Text s)) = String.size s + 2
                  | minArgLen (JsonTagged (SqliteValue.Text s)) = Int.max (1, if s = "" then 0 else 1)
                  | minArgLen _ = 1
                fun checkSum ([], used) = if used > limit then raise onTooBig "string or blob too big" else ()
                  | checkSum (a :: rest, used) =
                      let val d = minArgLen a + (if used > 2 then 1 else 0)
                      in if d > limit - used then raise onTooBig "string or blob too big"
                         else checkSum (rest, used + d)
                      end
              in
                checkSum (args, 2)
              end
      val arr = Json.Array (List.map parseArgToJson args)
    in
      SqliteValue.Text (encodeBounded (onTooBig, limitOpt, arr))
    end

  fun fnJsonArrayTagged (args : arg_val list) : SqliteValue.value =
    fnJsonArrayTaggedBounded (JsonError, NONE, args)

  fun fnJsonArray (args : SqliteValue.value list) : SqliteValue.value =
    fnJsonArrayTagged (List.map Plain args)

  fun fnJsonObjectTaggedBounded (onTooBig : string -> exn, limitOpt : int option, args : arg_val list)
      : SqliteValue.value =
    let
      fun pairUp ([], acc, used) = (List.rev acc, used)
        | pairUp ([_], _, _) = raise JsonError "json_object() requires an even number of arguments"
        | pairUp (kArg :: vArg :: rest, acc, used) =
            let
              val keyVal =
                case kArg of
                  Plain v => v
                | JsonTagged v => v
              val keyStr =
                case keyVal of
                  SqliteValue.Text s => s
                | _ => raise JsonError "json_object() labels must be TEXT"
              val nextUsed =
                case limitOpt of
                  NONE => used
                | SOME limit =>
                    let
                      val d = String.size keyStr + 4 + (if used > 2 then 1 else 0)
                    in
                      if d > limit - used then raise onTooBig "string or blob too big"
                      else used + d
                    end
              val jv = parseArgToJson vArg
            in
              pairUp (rest, (keyStr, jv) :: acc, nextUsed)
            end
      val (kvs, _) = pairUp (args, [], 2)
    in
      SqliteValue.Text (encodeBounded (onTooBig, limitOpt, Json.Object kvs))
    end

  fun fnJsonObjectTagged (args : arg_val list) : SqliteValue.value =
    fnJsonObjectTaggedBounded (JsonError, NONE, args)

  fun fnJsonObject (args : SqliteValue.value list) : SqliteValue.value =
    fnJsonObjectTagged (List.map Plain args)

  fun fnJsonArrayLength (args : SqliteValue.value list) : SqliteValue.value =
    case args of
      [x] =>
        (case parseInputJsonVal x of
           NONE => SqliteValue.Null
         | SOME (Json.Array xs) => SqliteValue.Int (Int64.fromInt (List.length xs))
         | SOME _ => SqliteValue.Int (0 : Int64.int))
    | [x, p] =>
        (case (parseInputJsonVal x, p) of
           (NONE, _) => SqliteValue.Null
         | (_, SqliteValue.Null) => SqliteValue.Null
         | (SOME jv, SqliteValue.Text pStr) =>
             (case extractAtPath (jv, parsePath pStr) of
                NONE => SqliteValue.Null
              | SOME (Json.Array xs) => SqliteValue.Int (Int64.fromInt (List.length xs))
              | SOME _ => SqliteValue.Int (0 : Int64.int))
         | (SOME _, _) => raise JsonError "JSON path must be TEXT")
    | _ => raise JsonError "json_array_length() requires 1 or 2 arguments"

  fun fnJsonErrorPosition (args : SqliteValue.value list) : SqliteValue.value =
    case args of
      [SqliteValue.Null] => SqliteValue.Null
    | [SqliteValue.Blob _] => raise JsonError "JSON cannot hold BLOB values"
    | [v] =>
        let
          val s = SqliteValue.toText v
        in
          (ignore (Json.parseWith JsonConfig.json5 s); SqliteValue.Int (0 : Int64.int))
          handle JsonPos.JsonError err =>
            SqliteValue.Int (Int64.fromLarge (IntInf.+ (#byteOffset (#startPos (#span err)), IntInf.fromInt 1)))
        end
    | _ => raise JsonError "json_error_position() requires 1 argument"

  fun fnJsonValid (args : SqliteValue.value list) : SqliteValue.value =
    let
      fun check (v : SqliteValue.value, flags : int) : SqliteValue.value =
        if flags <= 0 orelse flags > 15 then
          raise JsonError "FLAGS parameter to json_valid() must be between 1 and 15"
        else
          case v of
            SqliteValue.Null => SqliteValue.Null
          | SqliteValue.Blob _ => SqliteValue.Int (0 : Int64.int)
          | _ =>
              let
                val s = SqliteValue.toText v
                val strictOk =
                  ((Json.decode s; true) handle JsonPos.JsonError _ => false)
                val json5Ok =
                  if strictOk then true
                  else ((ignore (Json.parseWith JsonConfig.json5 s); true) handle JsonPos.JsonError _ => false)
                val allowRfc = (flags mod 2) = 1
                val allowJson5 = ((flags div 2) mod 2) = 1
                val ok =
                  (allowRfc andalso strictOk)
                  orelse (allowJson5 andalso json5Ok)
              in
                SqliteValue.Int (if ok then 1 : Int64.int else 0 : Int64.int)
              end
    in
      case args of
        [v] => check (v, 1)
      | [v, SqliteValue.Null] => SqliteValue.Null
      | [v, fVal] => check (v, Int64.toInt (SqliteValue.toInt64 fVal) handle Overflow => 0)
      | _ => raise JsonError "json_valid() requires 1 or 2 arguments"
    end

  fun fnJsonType (args : SqliteValue.value list) : SqliteValue.value =
    case args of
      [v] =>
        (case parseInputJsonVal v of
           NONE => SqliteValue.Null
         | SOME jv => SqliteValue.Text (jsonTypeName jv))
    | [v, p] =>
        (case (parseInputJsonVal v, p) of
           (NONE, _) => SqliteValue.Null
         | (_, SqliteValue.Null) => SqliteValue.Null
         | (SOME jv, SqliteValue.Text pStr) =>
             (case extractAtPath (jv, parsePath pStr) of
                NONE => SqliteValue.Null
              | SOME target => SqliteValue.Text (jsonTypeName target))
         | (SOME _, _) => raise JsonError "JSON path must be TEXT")
    | _ => raise JsonError "json_type() requires 1 or 2 arguments"

  fun isJsonContainer (jv : Json.value) : bool =
    case jv of
      Json.Array _ => true
    | Json.Object _ => true
    | _ => false

  fun fnJsonExtractWithSubtypeBounded (onTooBig : string -> exn, limitOpt : int option,
                                       args : SqliteValue.value list) : SqliteValue.value * bool =
    let
      fun toSqlBounded jv =
        case jv of
          Json.Array _ => SqliteValue.Text (encodeBounded (onTooBig, limitOpt, jv))
        | Json.Object _ => SqliteValue.Text (encodeBounded (onTooBig, limitOpt, jv))
        | Json.String s =>
            (case limitOpt of
               SOME lim =>
                 if lim < 0 orelse String.size s > lim then raise onTooBig "string or blob too big"
                 else SqliteValue.Text s
             | NONE => SqliteValue.Text s)
        | _ => jsonToSqlVal jv
    in
      case args of
        [] => raise JsonError "json_extract() requires at least 1 argument"
      | [x] =>
          (case parseInputJsonVal x of
             NONE => (SqliteValue.Null, false)
           | SOME jv => (toSqlBounded jv, isJsonContainer jv))
      | x :: [p] =>
          (case (parseInputJsonVal x, p) of
             (NONE, _) => (SqliteValue.Null, false)
           | (_, SqliteValue.Null) => (SqliteValue.Null, false)
           | (SOME jv, SqliteValue.Text pStr) =>
               (case extractAtPath (jv, parsePath pStr) of
                  NONE => (SqliteValue.Null, false)
                | SOME target => (toSqlBounded target, isJsonContainer target))
           | (SOME _, _) => raise JsonError "JSON path must be TEXT")
      | x :: paths =>
          (case parseInputJsonVal x of
             NONE => (SqliteValue.Null, false)
           | SOME jv =>
               if List.exists SqliteValue.isNull paths then (SqliteValue.Null, false)
               else
                 let
                   fun evalOne p =
                     case p of
                       SqliteValue.Text pStr =>
                         (case extractAtPath (jv, parsePath pStr) of
                            NONE => Json.Null
                          | SOME target => target)
                     | _ => raise JsonError "JSON path must be TEXT"
                   val arr = Json.Array (List.map evalOne paths)
                 in
                   (SqliteValue.Text (encodeBounded (onTooBig, limitOpt, arr)), true)
                 end)
    end

  fun fnJsonExtractWithSubtype (args : SqliteValue.value list) : SqliteValue.value * bool =
    fnJsonExtractWithSubtypeBounded (JsonError, NONE, args)

  fun fnJsonExtract (args : SqliteValue.value list) : SqliteValue.value =
    #1 (fnJsonExtractWithSubtype args)

  fun fnJsonExtractArrow (x : SqliteValue.value, p : SqliteValue.value) : SqliteValue.value =
    case (parseInputJsonVal x, p) of
      (NONE, _) => SqliteValue.Null
    | (_, SqliteValue.Null) => SqliteValue.Null
    | (SOME jv, _) =>
        (case extractAtPath (jv, parseArrowPath p) of
           NONE => SqliteValue.Null
         | SOME target => SqliteValue.Text (Json.encode target))

  fun fnJsonExtractArrowText (x : SqliteValue.value, p : SqliteValue.value) : SqliteValue.value =
    case (parseInputJsonVal x, p) of
      (NONE, _) => SqliteValue.Null
    | (_, SqliteValue.Null) => SqliteValue.Null
    | (SOME jv, _) =>
        (case extractAtPath (jv, parseArrowPath p) of
           NONE => SqliteValue.Null
         | SOME target => jsonToSqlVal target)

  fun applyMutateBounded (onTooBig : string -> exn, limitOpt : int option,
                          mode : mutate_mode, args : arg_val list) : SqliteValue.value =
    case args of
      [] => raise JsonError "missing JSON input argument"
    | xArg :: rest =>
        let
          val xVal = case xArg of Plain v => v | JsonTagged v => v
        in
          case parseInputJsonVal xVal of
            NONE => SqliteValue.Null
          | SOME initJv =>
              let
                fun stepPairs ([], jv) = jv
                  | stepPairs ([_], _) = raise JsonError "expected path/value pairs"
                  | stepPairs (pArg :: vArg :: more, jv) =
                      let
                        val pVal = case pArg of Plain v => v | JsonTagged v => v
                      in
                        case pVal of
                          SqliteValue.Null => stepPairs (more, jv)
                        | SqliteValue.Text pStr =>
                            let
                              val steps = parsePath pStr
                              val newVal = parseArgToJson vArg
                              val nextJv = mutateAtPath (mode, jv, steps, newVal)
                            in
                              stepPairs (more, nextJv)
                            end
                        | _ => raise JsonError "JSON path must be TEXT"
                      end
              in
                SqliteValue.Text (encodeBounded (onTooBig, limitOpt, stepPairs (rest, initJv)))
              end
        end

  fun fnJsonInsertTaggedBounded (onTooBig, limitOpt, args) =
    applyMutateBounded (onTooBig, limitOpt, MutInsert, args)
  fun fnJsonReplaceTaggedBounded (onTooBig, limitOpt, args) =
    applyMutateBounded (onTooBig, limitOpt, MutReplace, args)
  fun fnJsonSetTaggedBounded (onTooBig, limitOpt, args) =
    applyMutateBounded (onTooBig, limitOpt, MutSet, args)

  fun fnJsonInsertTagged (args : arg_val list) : SqliteValue.value =
    applyMutateBounded (JsonError, NONE, MutInsert, args)
  fun fnJsonReplaceTagged (args : arg_val list) : SqliteValue.value =
    applyMutateBounded (JsonError, NONE, MutReplace, args)
  fun fnJsonSetTagged (args : arg_val list) : SqliteValue.value =
    applyMutateBounded (JsonError, NONE, MutSet, args)

  fun fnJsonInsert (args : SqliteValue.value list) : SqliteValue.value =
    fnJsonInsertTagged (List.map Plain args)

  fun fnJsonReplace (args : SqliteValue.value list) : SqliteValue.value =
    fnJsonReplaceTagged (List.map Plain args)

  fun fnJsonSet (args : SqliteValue.value list) : SqliteValue.value =
    fnJsonSetTagged (List.map Plain args)

  fun fnJsonRemoveBounded (onTooBig : string -> exn, limitOpt : int option, args : SqliteValue.value list)
      : SqliteValue.value =
    case args of
      [] => raise JsonError "json_remove() requires at least 1 argument"
    | x :: paths =>
        (case parseInputJsonVal x of
           NONE => SqliteValue.Null
         | SOME initJv =>
             let
               fun step ([], SOME jv) = SOME jv
                 | step (_, NONE) = NONE
                 | step (p :: rest, SOME jv) =
                     case p of
                       SqliteValue.Null => NONE
                     | SqliteValue.Text pStr => step (rest, removeAtPath (jv, parsePath pStr))
                     | _ => raise JsonError "JSON path must be TEXT"
             in
               case step (paths, SOME initJv) of
                 NONE => SqliteValue.Null
               | SOME res => SqliteValue.Text (encodeBounded (onTooBig, limitOpt, res))
             end)

  fun fnJsonRemove (args : SqliteValue.value list) : SqliteValue.value =
    fnJsonRemoveBounded (JsonError, NONE, args)

  fun fnJsonPatchBounded (onTooBig : string -> exn, limitOpt : int option, args : SqliteValue.value list)
      : SqliteValue.value =
    case args of
      [tVal, pVal] =>
        (case (parseInputJsonVal tVal, parseInputJsonVal pVal) of
           (NONE, _) => SqliteValue.Null
         | (_, NONE) => SqliteValue.Null
         | (SOME targetJv, SOME patchJv) =>
             SqliteValue.Text
               (encodeBounded (onTooBig, limitOpt, JsonPatch.applyMergePatch (patchJv, targetJv))))
    | _ => raise JsonError "json_patch() requires 2 arguments"

  fun fnJsonPatch (args : SqliteValue.value list) : SqliteValue.value =
    fnJsonPatchBounded (JsonError, NONE, args)

  fun fnJsonQuoteTaggedBounded (onTooBig : string -> exn, limitOpt : int option, args : arg_val list)
      : SqliteValue.value =
    case args of
      [arg] => SqliteValue.Text (encodeBounded (onTooBig, limitOpt, parseArgToJson arg))
    | _ => raise JsonError "json_quote() requires 1 argument"

  fun fnJsonQuoteTagged (args : arg_val list) : SqliteValue.value =
    fnJsonQuoteTaggedBounded (JsonError, NONE, args)

  fun fnJsonQuote (args : SqliteValue.value list) : SqliteValue.value =
    fnJsonQuoteTagged (List.map Plain args)

  (* ---- Aggregate / Window accumulators ---- *)

  type group_array_acc = (Json.value list * Json.value list) ref

  fun groupArrayNew () : group_array_acc = ref ([], [])

  fun groupArrayStepTagged (acc : group_array_acc, arg : arg_val) : unit =
    let val (f, b) = !acc
    in acc := (f, parseArgToJson arg :: b)
    end

  fun groupArrayStep (acc : group_array_acc, v : SqliteValue.value) : unit =
    groupArrayStepTagged (acc, Plain v)

  fun groupArrayInverse (acc : group_array_acc, _ : SqliteValue.value) : unit =
    case !acc of
      (_ :: fRest, b) => acc := (fRest, b)
    | ([], b) =>
        (case List.rev b of
           [] => ()
         | _ :: fRest => acc := (fRest, []))

  fun groupArrayValue (acc : group_array_acc) : SqliteValue.value =
    let val (f, b) = !acc
    in SqliteValue.Text (Json.encode (Json.Array (f @ List.rev b)))
    end

  fun groupArrayFinalBounded (onTooBig : string -> exn, limitOpt : int option, acc : group_array_acc)
      : SqliteValue.value =
    let val (f, b) = !acc
    in SqliteValue.Text (encodeBounded (onTooBig, limitOpt, Json.Array (f @ List.rev b)))
    end

  fun groupArrayFinal (acc : group_array_acc) : SqliteValue.value =
    groupArrayValue acc

  type group_object_acc = (string * Json.value) list ref

  fun groupObjectNew () : group_object_acc = ref []

  fun groupObjectStepTagged (acc : group_object_acc, kVal : SqliteValue.value, vArg : arg_val) : unit =
    case kVal of
      SqliteValue.Null => ()
    | SqliteValue.Blob _ => raise JsonError "json_group_object() labels must be TEXT"
    | _ =>
        let
          val kStr = SqliteValue.toText kVal
          val jv = parseArgToJson vArg
        in
          acc := (kStr, jv) :: (!acc)
        end

  fun groupObjectStep (acc : group_object_acc, kVal : SqliteValue.value, vVal : SqliteValue.value) : unit =
    groupObjectStepTagged (acc, kVal, Plain vVal)

  fun groupObjectValue (acc : group_object_acc) : SqliteValue.value =
    SqliteValue.Text (Json.encode (Json.Object (List.rev (!acc))))

  fun groupObjectFinalBounded (onTooBig : string -> exn, limitOpt : int option, acc : group_object_acc)
      : SqliteValue.value =
    SqliteValue.Text (encodeBounded (onTooBig, limitOpt, Json.Object (List.rev (!acc))))

  fun groupObjectFinal (acc : group_object_acc) : SqliteValue.value =
    groupObjectValue acc

  (* ---- Eponymous read-only virtual tables: json_each and json_tree ---- *)

  type vtab_row =
    {key : SqliteValue.value,
     value : SqliteValue.value,
     typ : SqliteValue.value,
     atom : SqliteValue.value,
     id : Int64.int,
     parent : SqliteValue.value,
     fullkey : SqliteValue.value,
     path : SqliteValue.value}

  fun quotePathKey (k : string) : string =
    let
      fun isSimpleChar c =
        Ascii.isAlphaNum c orelse c = #"_" orelse c = #"$"
      val isSimple =
        String.size k > 0 andalso CharVector.all isSimpleChar k
    in
      if isSimple then "." ^ k
      else "." ^ Json.encode (Json.String k)
    end

  fun atomOfJson (jv : Json.value) : SqliteValue.value =
    case jv of
      Json.Array _ => SqliteValue.Null
    | Json.Object _ => SqliteValue.Null
    | _ => jsonToSqlVal jv

  fun makeVtabRow (keyVal : SqliteValue.value, jv : Json.value, id : int,
                   parentOpt : int option, fullkeyStr : string, pathStr : string) : vtab_row =
    {key = keyVal,
     value = jsonToSqlVal jv,
     typ = SqliteValue.Text (jsonTypeName jv),
     atom = atomOfJson jv,
     id = Int64.fromInt id,
     parent =
       (case parentOpt of
          NONE => SqliteValue.Null
        | SOME pid => SqliteValue.Int (Int64.fromInt pid)),
     fullkey = SqliteValue.Text fullkeyStr,
     path = SqliteValue.Text pathStr}

  fun resolveTargetWithContext (jv : Json.value, steps : path_step list)
      : (Json.value * SqliteValue.value * string * string) option =
    let
      fun walk (cur : Json.value, rem : path_step list, curKey : SqliteValue.value,
                curFull : string, curParentPath : string) =
        case rem of
          [] => SOME (cur, curKey, curFull, curParentPath)
        | step :: rest =>
            (case (cur, step) of
               (Json.Object kvs, KeyStep k) =>
                 let
                   fun findK [] = NONE
                     | findK ((key, v) :: xs) = if key = k then SOME v else findK xs
                 in
                   case findK kvs of
                     NONE => NONE
                   | SOME child =>
                       walk (child, rest, SqliteValue.Text k, curFull ^ quotePathKey k, curFull)
                 end
             | (Json.Array xs, _) =>
                 (case resolveArrayIdx (List.length xs, step) of
                    NONE => NONE
                  | SOME idx =>
                      case SqliteUtil.listNthOpt (xs, idx) of
                        NONE => NONE
                      | SOME elem =>
                          walk (elem, rest, SqliteValue.Int (Int64.fromInt idx),
                                curFull ^ "[" ^ Int.toString idx ^ "]", curFull))
             | _ => NONE)
    in
      walk (jv, steps, SqliteValue.Null, "$", "$")
    end

  fun buildEachRows (rootJv : Json.value, pathOpt : string option) : vtab_row vector =
    let
      val steps = case pathOpt of NONE => [] | SOME p => parsePath p
    in
      case resolveTargetWithContext (rootJv, steps) of
        NONE => Vector.fromList []
      | SOME (target, keyVal, fullPath, parentPath) =>
          (case target of
             Json.Array xs =>
               let
                 fun build (i, [], acc) = List.rev acc
                   | build (i, x :: rest, acc) =
                       let
                         val fk = fullPath ^ "[" ^ Int.toString i ^ "]"
                         val r = makeVtabRow (SqliteValue.Int (Int64.fromInt i), x, i + 1, NONE, fk, fullPath)
                       in
                         build (i + 1, rest, r :: acc)
                       end
               in
                 Vector.fromList (build (0, xs, []))
               end
           | Json.Object kvs =>
               let
                 fun build (i, [], acc) = List.rev acc
                   | build (i, (k, v) :: rest, acc) =
                       let
                         val fk = fullPath ^ quotePathKey k
                         val r = makeVtabRow (SqliteValue.Text k, v, i + 1, NONE, fk, fullPath)
                       in
                         build (i + 1, rest, r :: acc)
                       end
               in
                 Vector.fromList (build (0, kvs, []))
               end
           | _ =>
               Vector.fromList [makeVtabRow (keyVal, target, 0, NONE, fullPath, parentPath)])
    end

  fun buildTreeRows (rootJv : Json.value, pathOpt : string option) : vtab_row vector =
    let
      val steps = case pathOpt of NONE => [] | SOME p => parsePath p
    in
      case resolveTargetWithContext (rootJv, steps) of
        NONE => Vector.fromList []
      | SOME (target, keyVal, fullPath, parentPath) =>
          let
            val nextId = ref 0
            val rows = ref ([] : vtab_row list)
            fun emit (kv, jv, parentOpt, fk, pth) =
              let
                val myId = !nextId
                val () = nextId := myId + 1
                val r = makeVtabRow (kv, jv, myId, parentOpt, fk, pth)
                val () = rows := r :: (!rows)
              in
                case jv of
                  Json.Array xs =>
                    let
                      fun loop (_, []) = ()
                        | loop (i, x :: rest) =
                            (emit (SqliteValue.Int (Int64.fromInt i), x, SOME myId,
                                   fk ^ "[" ^ Int.toString i ^ "]", fk);
                             loop (i + 1, rest))
                    in
                      loop (0, xs)
                    end
                | Json.Object kvs =>
                    List.app
                      (fn (k, v) =>
                         emit (SqliteValue.Text k, v, SOME myId, fk ^ quotePathKey k, fk))
                      kvs
                | _ => ()
              end
            val () = emit (keyVal, target, NONE, fullPath, parentPath)
          in
            Vector.fromList (List.rev (!rows))
          end
    end

  fun makeJsonVtabModule (isTree : bool) : SqliteVtab.module_impl =
    let
      val schemaSql =
        "CREATE TABLE x(key,value,type,atom,id,parent,fullkey,path,root HIDDEN,path HIDDEN)"

      fun bestIndex (info : SqliteVtab.index_info) : SqliteVtab.index_plan =
        let
          val constraints = #constraints info
          val hasRoot =
            List.exists
              (fn c => #usable c andalso #col c = 8 andalso #cOp c = SqliteVtab.Eq)
              constraints
          val hasPath =
            List.exists
              (fn c => #usable c andalso #col c = 9 andalso #cOp c = SqliteVtab.Eq)
              constraints
          val rootArgIdx = if hasRoot then 1 else 0
          val pathArgIdx = if hasPath then (if hasRoot then 2 else 1) else 0
          val usedRoot = ref false
          val usedPath = ref false
          fun mapConstraint (c : SqliteVtab.index_constraint) : SqliteVtab.constraint_usage =
            if #usable c andalso #cOp c = SqliteVtab.Eq andalso #col c = 8 andalso not (!usedRoot) then
              (usedRoot := true; {argvIndex = SOME rootArgIdx, omit = true})
            else if #usable c andalso #cOp c = SqliteVtab.Eq andalso #col c = 9 andalso not (!usedPath) then
              (usedPath := true; {argvIndex = SOME pathArgIdx, omit = true})
            else
              {argvIndex = NONE, omit = false}
          val usage = List.map mapConstraint constraints
          val idxNum = (if hasRoot then 1 else 0) + (if hasPath then 2 else 0)
        in
          {usage = usage,
           idxNum = idxNum,
           idxStr = "",
           orderByConsumed = false,
           estimatedCost = if hasRoot then 1.0 else 1.0e10,
           estimatedRows = if hasRoot then 25 : Int64.int else 1000000 : Int64.int,
           unique = false}
        end

      fun openCursor () : SqliteVtab.cursor =
        let
          val rowsRef : vtab_row vector ref = ref (Vector.fromList [])
          val posRef : int ref = ref 0
          val rootArgRef : SqliteValue.value ref = ref SqliteValue.Null
          val pathArgRef : SqliteValue.value ref = ref SqliteValue.Null

          fun filter (idxNum : int, _ : string, args : SqliteValue.value list) : unit =
            let
              val hasRoot = (idxNum mod 2) = 1
              val hasPath = ((idxNum div 2) mod 2) = 1
              val (rootVal, restArgs) =
                if hasRoot then
                  case args of
                    v :: rest => (v, rest)
                  | [] => (SqliteValue.Null, [])
                else
                  (SqliteValue.Null, args)
              val pathVal =
                if hasPath then
                  case restArgs of
                    v :: _ => v
                  | [] => SqliteValue.Null
                else
                  SqliteValue.Null
              val () = rootArgRef := rootVal
              val () = pathArgRef := pathVal
              val () = posRef := 0
            in
              if not hasRoot orelse SqliteValue.isNull rootVal then
                rowsRef := Vector.fromList []
              else if hasPath andalso SqliteValue.isNull pathVal then
                rowsRef := Vector.fromList []
              else
                let
                  val jvOpt = parseInputJsonVal rootVal
                  val pathOpt =
                    if hasPath then
                      case pathVal of
                        SqliteValue.Text pStr => SOME pStr
                      | _ => raise JsonError "JSON path must be TEXT"
                    else
                      NONE
                in
                  case jvOpt of
                    NONE => rowsRef := Vector.fromList []
                  | SOME jv =>
                      rowsRef :=
                        (if isTree then buildTreeRows (jv, pathOpt)
                         else buildEachRows (jv, pathOpt))
                end
            end

          fun next () : unit = posRef := !posRef + 1

          fun eof () : bool = !posRef >= Vector.length (!rowsRef)

          fun column (colIdx : int) : SqliteValue.value =
            if eof () then SqliteValue.Null
            else
              let
                val r = Vector.sub (!rowsRef, !posRef)
              in
                case colIdx of
                  0 => #key r
                | 1 => #value r
                | 2 => #typ r
                | 3 => #atom r
                | 4 => SqliteValue.Int (#id r)
                | 5 => #parent r
                | 6 => #fullkey r
                | 7 => #path r
                | 8 => !rootArgRef
                | 9 => !pathArgRef
                | _ => SqliteValue.Null
              end

          fun rowid () : Int64.int =
            if eof () then 0 : Int64.int
            else #id (Vector.sub (!rowsRef, !posRef))

          fun close () : unit =
            (rowsRef := Vector.fromList []; posRef := 0)
        in
          {filter = filter,
           next = next,
           eof = eof,
           column = column,
           rowid = rowid,
           close = close}
        end

      fun connect (_ : SqliteVtab.exec_sql, _ : string, _ : string, _ : string list) : SqliteVtab.vtab =
        {schemaSql = schemaSql,
         bestIndex = bestIndex,
         openCursor = openCursor,
         update = NONE,
         beginTx = NONE,
         syncTx = NONE,
         commitTx = NONE,
         rollbackTx = NONE,
         savepoint = NONE,
         release = NONE,
         rollbackTo = NONE,
         rename = NONE,
         disconnect = fn () => (),
         destroy = fn () => ()}
    in
      SqliteVtab.readOnlyModule connect
    end

  val jsonEachModule : SqliteVtab.module_impl = makeJsonVtabModule false
  val jsonTreeModule : SqliteVtab.module_impl = makeJsonVtabModule true
end
