(* Typed TOML path expressions: native dotted/index paths and RFC 6901 JSON Pointer (M7). *)

(* Implements: TOML_PATH *)
structure TomlPath :> TOML_PATH =
struct
  datatype segment =
      Key of string
    | Index of int
    | Append
    | Wildcard
    | Recursive

  type path = segment list

  fun pathErr (code, msg) =
    raise TomlPos.TomlError {
      category = TomlPos.Path,
      code = code,
      message = msg,
      span = TomlPos.emptySpan,
      context = NONE
    }

  val root : path = []
  fun fromSegments segs = segs
  fun segments p = p
  fun child (p, k) = p @ [Key k]
  fun index (p, i) = p @ [Index i]
  fun append p = p @ [Append]
  fun concat (p1, p2) = p1 @ p2

  fun isConcrete p =
    List.all (fn Wildcard => false | Recursive => false | _ => true) p

  fun equal (p1 : path, p2 : path) = p1 = p2

  fun parse (s : string) : path =
    let
      val n = String.size s
      fun isWs c = c = #" " orelse c = #"\t"
      fun skipWs i = if i < n andalso isWs (String.sub (s, i)) then skipWs (i + 1) else i

      fun readQuoted (i, q) =
        let
          val buf = CharBuf.new 16
          fun loop j =
            if j >= n then pathErr ("P001", "unterminated quoted key in TOML path")
            else
              let val c = String.sub (s, j) in
                if c = q then (CharBuf.contents buf, j + 1)
                else if q = #"\"" andalso c = #"\\" then
                  if j + 1 >= n then pathErr ("P002", "truncated escape in TOML path")
                  else
                    let val nc = String.sub (s, j + 1) in
                      case nc of
                        #"\"" => (CharBuf.pushChar (buf, #"\""); loop (j + 2))
                      | #"\\" => (CharBuf.pushChar (buf, #"\\"); loop (j + 2))
                      | #"n" => (CharBuf.pushChar (buf, #"\n"); loop (j + 2))
                      | #"t" => (CharBuf.pushChar (buf, #"\t"); loop (j + 2))
                      | #"r" => (CharBuf.pushChar (buf, #"\r"); loop (j + 2))
                      | _ => pathErr ("P002", "unsupported escape in TOML path")
                    end
                else (CharBuf.pushChar (buf, c); loop (j + 1))
              end
        in
          loop (i + 1)
        end

      fun readBare i =
        let
          fun loop j =
            if j < n andalso TomlLexer.isBareKeyChar (String.sub (s, j)) then loop (j + 1)
            else j
          val e = loop i
        in
          if e = i then pathErr ("P003", "expected key segment in TOML path")
          else (String.substring (s, i, e - i), e)
        end

      fun readBracket i =
        let
          val j = skipWs (i + 1)
        in
          if j >= n then pathErr ("P004", "unterminated '[' in TOML path")
          else if String.sub (s, j) = #"]" then (Wildcard, j + 1)
          else if String.sub (s, j) = #"-" andalso j + 1 < n andalso String.sub (s, skipWs (j + 1)) = #"]" then
            (Append, skipWs (j + 1) + 1)
          else if String.sub (s, j) = #"*" andalso j + 1 < n andalso String.sub (s, skipWs (j + 1)) = #"]" then
            (Wildcard, skipWs (j + 1) + 1)
          else
            let
              fun scanEnd k =
                if k >= n then pathErr ("P004", "unterminated '[' in TOML path")
                else if String.sub (s, k) = #"]" then k
                else scanEnd (k + 1)
              val closeIdx = scanEnd j
              val inner = String.substring (s, j, closeIdx - j)
              val trimmed =
                let
                  val m = String.size inner
                  fun rtrim k = if k > 0 andalso isWs (String.sub (inner, k - 1)) then rtrim (k - 1) else k
                in
                  String.substring (inner, 0, rtrim m)
                end
              val idxOpt =
                if String.size trimmed > 0 andalso String.sub (trimmed, 0) = #"-" then
                  (case Int.fromString (String.extract (trimmed, 1, NONE)) of
                     SOME v => SOME (~v)
                   | NONE => NONE)
                else Int.fromString trimmed
            in
              case idxOpt of
                SOME idx => (Index idx, closeIdx + 1)
              | NONE => pathErr ("P005", "invalid array index in TOML path: " ^ trimmed)
            end
        end

      fun loop (i, acc, expectKey) =
        let
          val j = skipWs i
        in
          if j >= n then
            if expectKey then pathErr ("P006", "trailing '.' in TOML path")
            else List.rev acc
          else
            let val c = String.sub (s, j) in
              if c = #"." then
                if j + 1 < n andalso String.sub (s, j + 1) = #"." then
                  if expectKey then pathErr ("P007", "unexpected '..' in TOML path")
                  else loop (j + 2, Recursive :: acc, false)
                else if expectKey then pathErr ("P007", "unexpected '.' in TOML path")
                else if j + 1 = n andalso List.null acc then [] (* "." is root *)
                else loop (j + 1, acc, true)
              else if c = #"[" then
                if expectKey then pathErr ("P008", "expected key after '.' before '['")
                else
                  let val (seg, nextI) = readBracket j
                  in loop (nextI, seg :: acc, false) end
              else if c = #"*" then
                loop (j + 1, Wildcard :: acc, false)
              else if c = #"\"" orelse c = #"'" then
                let val (k, nextI) = readQuoted (j, c)
                in loop (nextI, Key k :: acc, false) end
              else if TomlLexer.isBareKeyChar c then
                let val (k, nextI) = readBare j
                in loop (nextI, Key k :: acc, false) end
              else
                pathErr ("P009", "unexpected character in TOML path: " ^ String.str c)
            end
        end

      val startI = skipWs 0
    in
      if startI >= n then []
      else loop (startI, [], false)
    end

  fun toString (p : path) : string =
    let
      fun step (seg, (buf, isFirst)) =
        case seg of
          Key k =>
            let
              val fk = TomlEmitter.formatKey k
              val sep = if isFirst then "" else "."
            in
              (buf ^ sep ^ fk, false)
            end
        | Index i =>
            let
              val istr = if i < 0 then "-" ^ Int.toString (~i) else Int.toString i
            in
              (buf ^ "[" ^ istr ^ "]", false)
            end
        | Append => (buf ^ "[-]", false)
        | Wildcard =>
            if isFirst then ("*", false)
            else (buf ^ "[]", false)
        | Recursive => (buf ^ "..", true)
    in
      #1 (List.foldl step ("", true) p)
    end

  fun unescapePtr (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new n
      fun loop i =
        if i >= n then CharBuf.contents buf
        else
          let val c = String.sub (s, i) in
            if c = #"~" then
              if i + 1 >= n then pathErr ("P010", "dangling '~' in JSON Pointer")
              else
                case String.sub (s, i + 1) of
                  #"0" => (CharBuf.pushChar (buf, #"~"); loop (i + 2))
                | #"1" => (CharBuf.pushChar (buf, #"/"); loop (i + 2))
                | _ => pathErr ("P010", "invalid '~' escape in JSON Pointer")
            else (CharBuf.pushChar (buf, c); loop (i + 1))
          end
    in
      loop 0
    end

  fun escapePtr (s : string) : string =
    String.translate (fn #"~" => "~0" | #"/" => "~1" | c => String.str c) s

  fun isNonNegIntTok (s : string) : int option =
    let
      val n = String.size s
    in
      if n = 0 then NONE
      else if s = "0" then SOME 0
      else if String.sub (s, 0) = #"0" then NONE
      else
        let
          fun allDigits i =
            if i >= n then true
            else
              let val c = String.sub (s, i)
              in c >= #"0" andalso c <= #"9" andalso allDigits (i + 1) end
        in
          if allDigits 0 then Int.fromString s else NONE
        end
    end

  fun parseJsonPointer (s : string) : path =
    if s = "" then []
    else if String.sub (s, 0) <> #"/" then
      pathErr ("P011", "RFC 6901 JSON Pointer must be empty or begin with '/'")
    else
      let
        val parts = String.fields (fn c => c = #"/") (String.extract (s, 1, NONE))
        fun toSeg raw =
          let val u = unescapePtr raw in
            if u = "-" then Append
            else
              case isNonNegIntTok u of
                SOME idx => Index idx
              | NONE => Key u
          end
      in
        List.map toSeg parts
      end

  fun toJsonPointer (p : path) : string =
    let
      fun segStr seg =
        case seg of
          Key k => "/" ^ escapePtr k
        | Index i =>
            if i < 0 then pathErr ("P012", "RFC 6901 JSON Pointer does not allow negative index")
            else "/" ^ Int.toString i
        | Append => "/-"
        | Wildcard => pathErr ("P013", "RFC 6901 JSON Pointer does not support wildcards")
        | Recursive => pathErr ("P013", "RFC 6901 JSON Pointer does not support recursive descent")
    in
      String.concat (List.map segStr p)
    end

  fun resolveIndex (i : int, xs : 'a list) : 'a option =
    let
      val n = List.length xs
      val idx = if i < 0 then n + i else i
    in
      if idx < 0 orelse idx >= n then NONE
      else SOME (List.nth (xs, idx))
    end

  fun stepOne (seg : segment, v : Toml.value) : Toml.value list =
    case (seg, v) of
      (Key k, Toml.Table kvs) =>
        (case List.find (fn (kk, _) => kk = k) kvs of
           SOME (_, vv) => [vv]
         | NONE => [])
    | (Index i, Toml.Array xs) =>
        (case resolveIndex (i, xs) of SOME vv => [vv] | NONE => [])
    | (Index i, Toml.Table kvs) =>
        (* Allow RFC 6901 numeric key access on tables *)
        let val k = Int.toString i in
          case List.find (fn (kk, _) => kk = k) kvs of
            SOME (_, vv) => [vv]
          | NONE => []
        end
    | (Append, _) => []
    | (Wildcard, Toml.Array xs) => xs
    | (Wildcard, Toml.Table kvs) => List.map #2 kvs
    | (Wildcard, _) => []
    | (Recursive, _) =>
        let
          fun collect node =
            case node of
              Toml.Array xs => node :: List.concat (List.map collect xs)
            | Toml.Table kvs => node :: List.concat (List.map (fn (_, vv) => collect vv) kvs)
            | _ => [node]
        in
          collect v
        end
    | _ => []

  fun getAll (p : path, v : Toml.value) : Toml.value list =
    List.foldl (fn (seg, vals) => List.concat (List.map (fn cur => stepOne (seg, cur)) vals)) [v] p

  fun get (p : path, v : Toml.value) : Toml.value option =
    if not (isConcrete p) then NONE
    else
      case getAll (p, v) of
        [res] => SOME res
      | _ => NONE

  fun exists (p : path, v : Toml.value) : bool =
    not (List.null (getAll (p, v)))
end
