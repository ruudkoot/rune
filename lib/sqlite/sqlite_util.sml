(* file: lib/sqlite/sqlite_util.sml *)
(* Internal shared normalization, JSON conversion, and JSON path helpers
   used across `lib/sqlite` (`SqliteExpr`, `SqliteWindow`, `SqliteExec`,
   `SqliteJson1`, `SqliteDml`, `SqlitePragma`, `SqlitePlanner`,
   `SqliteSchema`, `SqliteCatalogOps`, `SqliteBuiltins`, `Sqlite`). *)
structure SqliteUtil =
struct
  fun norm (s : string) : string = Ascii.toLower s

  fun normVal (v : SqliteValue.value) : SqliteValue.value =
    case v of
      SqliteValue.Real r => if Real.isNan r then SqliteValue.Null else v
    | _ => v

  (* ---- SqliteValue <-> Json.value conversions ---- *)

  fun valToJson (onBlob : string -> exn) (v : SqliteValue.value) : Json.value =
    case normVal v of
      SqliteValue.Null => Json.Null
    | SqliteValue.Int i => Json.Number (SqliteValue.toText (SqliteValue.Int i))
    | SqliteValue.Real r =>
        if not (Real.isFinite r) then
          if r < 0.0 then Json.Number "-9e999" else Json.Number "9e999"
        else Json.Number (SqliteValue.toText (SqliteValue.Real r))
    | SqliteValue.Text s => Json.String s
    | SqliteValue.Blob _ => raise onBlob "JSON cannot hold BLOB values"

  fun valToJsonTagged (onBlob : string -> exn) (v : SqliteValue.value, isJson : bool) : Json.value =
    if isJson then
      case normVal v of
        SqliteValue.Null => Json.Null
      | SqliteValue.Text s => (Json.decode s handle _ => Json.String s)
      | vn => valToJson onBlob vn
    else valToJson onBlob v

  fun jsonNumberToSql (numStr : string) : SqliteValue.value =
    let
      val isFloat =
        CharVector.exists (fn c => c = #"." orelse c = #"e" orelse c = #"E") numStr
      val smlStr =
        String.translate
          (fn #"-" => "~" | #"+" => "" | #"e" => "E" | c => String.str c)
          numStr
    in
      if not isFloat then
        case Int64.fromString smlStr of
          SOME iv => SqliteValue.Int iv
        | NONE =>
            (case Real.fromString smlStr of
               SOME rv => if Real.isNan rv then SqliteValue.Null else SqliteValue.Real rv
             | NONE => SqliteValue.Null)
      else
        case Real.fromString smlStr of
          SOME rv =>
            if Real.isNan rv then SqliteValue.Null
            else SqliteValue.Real rv
        | NONE =>
            if String.isSubstring "9e999" numStr orelse String.isSubstring "9E999" numStr then
              if String.size numStr > 0 andalso String.sub (numStr, 0) = #"-" then
                SqliteValue.Real Real.negInf
              else
                SqliteValue.Real Real.posInf
            else
              SqliteValue.Null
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

  fun jsonToSqlArrow (extractText : bool, jv : Json.value) : SqliteValue.value =
    if not extractText then
      SqliteValue.Text (Json.encode jv)
    else
      jsonToSqlVal jv

  (* ---- JSON Path parsing & lookup ---- *)

  datatype json_path_step =
      KeyStep of string
    | IndexStep of int
    | TailStep of int
    | TailAppend

  fun parseJsonPath (onErr : string -> exn) (p : string) : json_path_step list =
    let
      val n = String.size p
      fun parseQuotedKey i =
        let
          val buf = CharBuf.new 16
          fun loop j =
            if j >= n then raise onErr ("JSON path error near " ^ p)
            else
              let
                val c = String.sub (p, j)
              in
                if c = #"\"" then (CharBuf.toString buf, j + 1)
                else if c = #"\\" then
                  if j + 1 >= n then raise onErr ("JSON path error near " ^ p)
                  else
                    let
                      val esc = String.sub (p, j + 1)
                    in
                      case esc of
                        #"\"" => (CharBuf.pushChar (buf, #"\""); loop (j + 2))
                      | #"\\" => (CharBuf.pushChar (buf, #"\\"); loop (j + 2))
                      | #"/" => (CharBuf.pushChar (buf, #"/"); loop (j + 2))
                      | #"b" => (CharBuf.pushChar (buf, #"\b"); loop (j + 2))
                      | #"f" => (CharBuf.pushChar (buf, #"\f"); loop (j + 2))
                      | #"n" => (CharBuf.pushChar (buf, #"\n"); loop (j + 2))
                      | #"r" => (CharBuf.pushChar (buf, #"\r"); loop (j + 2))
                      | #"t" => (CharBuf.pushChar (buf, #"\t"); loop (j + 2))
                      | _ => (CharBuf.pushChar (buf, esc); loop (j + 2))
                    end
                else
                  (CharBuf.pushChar (buf, c); loop (j + 1))
              end
        in
          loop i
        end
      fun loop (i, acc) =
        if i >= n then List.rev acc
        else
          let
            val c = String.sub (p, i)
          in
            if c = #"." then
              if i + 1 >= n then raise onErr ("JSON path error near " ^ p)
              else if String.sub (p, i + 1) = #"\"" then
                let val (k, nextI) = parseQuotedKey (i + 2)
                in loop (nextI, KeyStep k :: acc) end
              else
                let
                  fun scanKey j =
                    if j >= n then j
                    else
                      let val ch = String.sub (p, j)
                      in if ch = #"." orelse ch = #"[" then j else scanKey (j + 1) end
                  val endI = scanKey (i + 1)
                in
                  if endI = i + 1 then raise onErr ("JSON path error near " ^ p)
                  else loop (endI, KeyStep (String.substring (p, i + 1, endI - (i + 1))) :: acc)
                end
            else if c = #"[" then
              if i + 1 >= n then raise onErr ("JSON path error near " ^ p)
              else if String.sub (p, i + 1) = #"#" then
                if i + 2 < n andalso String.sub (p, i + 2) = #"]" then
                  if i + 3 = n then List.rev (TailAppend :: acc)
                  else raise onErr ("JSON path error near " ^ p)
                else if i + 3 < n andalso String.sub (p, i + 2) = #"-" then
                  let
                    fun scanD j =
                      if j < n andalso Ascii.isDigit (String.sub (p, j)) then scanD (j + 1) else j
                    val endD = scanD (i + 3)
                  in
                    if endD = i + 3 orelse endD >= n orelse String.sub (p, endD) <> #"]" then
                      raise onErr ("JSON path error near " ^ p)
                    else
                      case Int.fromString (String.substring (p, i + 3, endD - (i + 3))) of
                        SOME offset =>
                          if offset <= 0 then raise onErr ("JSON path error near " ^ p)
                          else loop (endD + 1, TailStep offset :: acc)
                      | NONE => raise onErr ("JSON path error near " ^ p)
                  end
                else
                  raise onErr ("JSON path error near " ^ p)
              else
                let
                  fun scanD j =
                    if j < n andalso Ascii.isDigit (String.sub (p, j)) then scanD (j + 1) else j
                  val endD = scanD (i + 1)
                in
                  if endD = i + 1 orelse endD >= n orelse String.sub (p, endD) <> #"]" then
                    raise onErr ("JSON path error near " ^ p)
                  else
                    case Int.fromString (String.substring (p, i + 1, endD - (i + 1))) of
                      SOME idx => loop (endD + 1, IndexStep idx :: acc)
                    | NONE => raise onErr ("JSON path error near " ^ p)
                end
            else
              raise onErr ("JSON path error near " ^ p)
          end
    in
      if n = 0 orelse String.sub (p, 0) <> #"$" then
        raise onErr ("JSON path error near " ^ p)
      else
        loop (1, [])
    end

  fun parseJsonArrowStr (onErr : string -> exn) (s : string) : json_path_step list =
    if String.size s > 0 andalso String.sub (s, 0) = #"$" then
      parseJsonPath onErr s
    else if String.size s > 0 andalso String.sub (s, 0) = #"[" then
      parseJsonPath onErr ("$" ^ s)
    else if String.size s > 0 andalso CharVector.all Ascii.isDigit s then
      (case Int.fromString s of
         SOME idx => [IndexStep idx]
       | NONE => [IndexStep ~1])
    else
      [KeyStep s]

  fun parseJsonArrowVal (onErr : string -> exn) (v : SqliteValue.value) : json_path_step list =
    case v of
      SqliteValue.Int i =>
        if i >= 0 then
          (let val ii = Int64.toInt i
           in [IndexStep ii]
           end
           handle Overflow => [IndexStep ~1])
        else
          [KeyStep (SqliteValue.toText v)]
    | SqliteValue.Real _ => [KeyStep (SqliteValue.toText v)]
    | SqliteValue.Text s => parseJsonArrowStr onErr s
    | SqliteValue.Blob _ => parseJsonArrowStr onErr (SqliteValue.toText v)
    | SqliteValue.Null => []

  fun listNthOpt (xs : 'a list, idx : int) : 'a option =
    if idx < 0 then NONE
    else
      let
        fun go (_, []) = NONE
          | go (0, x :: _) = SOME x
          | go (k, _ :: rest) = go (k - 1, rest)
      in
        go (idx, xs)
      end

  fun listReplaceAt (xs : 'a list, idx : int, f : 'a -> 'a) : 'a list =
    let
      fun go (_, []) = []
        | go (0, x :: rest) = f x :: rest
        | go (k, x :: rest) = x :: go (k - 1, rest)
    in
      if idx < 0 then xs else go (idx, xs)
    end

  fun resolveArrayIdx (len : int, step : json_path_step) : int option =
    case step of
      IndexStep idx => if idx >= 0 andalso idx < len then SOME idx else NONE
    | TailStep off =>
        let val idx = len - off
        in if idx >= 0 andalso idx < len then SOME idx else NONE end
    | _ => NONE

  fun extractAtPath (jv : Json.value, steps : json_path_step list) : Json.value option =
    case steps of
      [] => SOME jv
    | step :: rest =>
        (case (jv, step) of
           (Json.Object kvs, KeyStep k) =>
             (case List.find (fn (key, _) => key = k) kvs of
                NONE => NONE
              | SOME (_, child) => extractAtPath (child, rest))
         | (Json.Array xs, _) =>
             (case resolveArrayIdx (List.length xs, step) of
                NONE => NONE
              | SOME idx =>
                  case listNthOpt (xs, idx) of
                    NONE => NONE
                  | SOME elem => extractAtPath (elem, rest))
         | _ => NONE)
end
