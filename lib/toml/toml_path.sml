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

      fun hexDigit c =
        if c >= #"0" andalso c <= #"9" then SOME (Char.ord c - Char.ord #"0")
        else if c >= #"a" andalso c <= #"f" then SOME (Char.ord c - Char.ord #"a" + 10)
        else if c >= #"A" andalso c <= #"F" then SOME (Char.ord c - Char.ord #"A" + 10)
        else NONE

      fun readHex (startIdx, count) =
        let
          fun go (k, acc) =
            if k >= count then (acc, startIdx + count)
            else if startIdx + k >= n then pathErr ("P002", "truncated unicode escape in TOML path")
            else
              case hexDigit (String.sub (s, startIdx + k)) of
                SOME d => go (k + 1, acc * 16 + d)
              | NONE => pathErr ("P002", "invalid hex digit in TOML path escape")
        in
          go (0, 0)
        end

      fun readQuoted (i, q) =
        let
          val buf = CharBuf.new 16
          fun loop j =
            if j >= n then pathErr ("P001", "unterminated quoted key in TOML path")
            else
              let val c = String.sub (s, j) in
                if c = q then (CharBuf.toString buf, j + 1)
                else if q = #"\"" andalso c = #"\\" then
                  if j + 1 >= n then pathErr ("P002", "truncated escape in TOML path")
                  else
                    let val nc = String.sub (s, j + 1) in
                      case nc of
                        #"\"" => (CharBuf.pushChar (buf, #"\""); loop (j + 2))
                      | #"\\" => (CharBuf.pushChar (buf, #"\\"); loop (j + 2))
                      | #"b" => (CharBuf.pushChar (buf, #"\008"); loop (j + 2))
                      | #"f" => (CharBuf.pushChar (buf, #"\012"); loop (j + 2))
                      | #"n" => (CharBuf.pushChar (buf, #"\n"); loop (j + 2))
                      | #"t" => (CharBuf.pushChar (buf, #"\t"); loop (j + 2))
                      | #"r" => (CharBuf.pushChar (buf, #"\r"); loop (j + 2))
                      | #"e" => (CharBuf.pushChar (buf, #"\027"); loop (j + 2))
                      | #"x" =>
                          let val (cp, nextJ) = readHex (j + 2, 2) in
                            CharBuf.pushString (buf, Utf8.encode cp);
                            loop nextJ
                          end
                      | #"u" =>
                          let val (cp, nextJ) = readHex (j + 2, 4) in
                            if Utf8.isScalar cp then
                              (CharBuf.pushString (buf, Utf8.encode cp); loop nextJ)
                            else pathErr ("P002", "invalid unicode scalar in TOML path escape")
                          end
                      | #"U" =>
                          let val (cp, nextJ) = readHex (j + 2, 8) in
                            if Utf8.isScalar cp then
                              (CharBuf.pushString (buf, Utf8.encode cp); loop nextJ)
                            else pathErr ("P002", "invalid unicode scalar in TOML path escape")
                          end
                      | _ => pathErr ("P002", "unsupported escape in TOML path")
                    end
                else (CharBuf.pushChar (buf, c); loop (j + 1))
              end
        in
          loop (i + 1)
        end

      fun parseSignedIntExact (txt : string) : int option =
        let
          val m = String.size txt
          val (neg, i0) =
            if m > 0 andalso String.sub (txt, 0) = #"-" then (true, 1)
            else (false, 0)
          val ten = IntInf.fromInt 10
          fun go (k, acc) =
            if k >= m then
              let val v = if neg then ~acc else acc in
                SOME (IntInf.toInt v) handle Overflow => NONE
              end
            else
              let val c = String.sub (txt, k) in
                if c >= #"0" andalso c <= #"9" then
                  go (k + 1, acc * ten + IntInf.fromInt (Char.ord c - Char.ord #"0"))
                else NONE
              end
        in
          if i0 >= m then NONE else go (i0, IntInf.fromInt 0)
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
          fun readIndexFrom startJ =
            let
              fun scanEnd k =
                if k >= n then pathErr ("P004", "unterminated '[' in TOML path")
                else if String.sub (s, k) = #"]" then k
                else scanEnd (k + 1)
              val closeIdx = scanEnd startJ
              val inner = String.substring (s, startJ, closeIdx - startJ)
              val trimmed =
                let
                  val m = String.size inner
                  fun rtrim k = if k > 0 andalso isWs (String.sub (inner, k - 1)) then rtrim (k - 1) else k
                in
                  String.substring (inner, 0, rtrim m)
                end
            in
              case parseSignedIntExact trimmed of
                SOME idx => (Index idx, closeIdx + 1)
              | NONE => pathErr ("P005", "invalid array index in TOML path: " ^ trimmed)
            end
        in
          if j >= n then pathErr ("P004", "unterminated '[' in TOML path")
          else if String.sub (s, j) = #"]" then (Wildcard, j + 1)
          else if String.sub (s, j) = #"-" then
            let val k = skipWs (j + 1) in
              if k < n andalso String.sub (s, k) = #"]" then (Append, k + 1)
              else readIndexFrom j
            end
          else if String.sub (s, j) = #"*" then
            let val k = skipWs (j + 1) in
              if k >= n then pathErr ("P004", "unterminated '[' in TOML path")
              else if String.sub (s, k) = #"]" then (Wildcard, k + 1)
              else pathErr ("P005", "invalid wildcard in TOML path")
            end
          else
            readIndexFrom j
        end

      fun loop (i, acc, expectKey) =
        let
          val j = skipWs i
          val afterRecursive = case acc of Recursive :: _ => true | _ => false
          val canStartKey = expectKey orelse List.null acc orelse afterRecursive
        in
          if j >= n then
            if expectKey then pathErr ("P006", "trailing '.' in TOML path")
            else List.rev acc
          else
            let val c = String.sub (s, j) in
              if c = #"." then
                if j + 1 < n andalso String.sub (s, j + 1) = #"." then
                  if expectKey orelse afterRecursive then pathErr ("P007", "unexpected '..' in TOML path")
                  else loop (j + 2, Recursive :: acc, false)
                else if expectKey orelse afterRecursive then pathErr ("P007", "unexpected '.' in TOML path")
                else if j + 1 = n andalso List.null acc then [] (* "." is root *)
                else loop (j + 1, acc, true)
              else if c = #"[" then
                if expectKey then pathErr ("P008", "expected key after '.' before '['")
                else
                  let val (seg, nextI) = readBracket j
                  in loop (nextI, seg :: acc, false) end
              else if c = #"*" then
                if not canStartKey then pathErr ("P009", "expected '.' before '*' in TOML path")
                else loop (j + 1, Wildcard :: acc, false)
              else if c = #"\"" orelse c = #"'" then
                if not canStartKey then pathErr ("P009", "expected '.' before key segment in TOML path")
                else
                  let val (k, nextI) = readQuoted (j, c)
                  in loop (nextI, Key k :: acc, false) end
              else if TomlLexer.isBareKeyChar c then
                if not canStartKey then pathErr ("P009", "expected '.' before key segment in TOML path")
                else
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
      val buf = CharBuf.new 32
      fun step (seg, isFirst) =
        case seg of
          Key k =>
            (if not isFirst then CharBuf.pushChar (buf, #".") else ();
             CharBuf.pushString (buf, TomlEmitter.formatKey k);
             false)
        | Index i =>
            let
              val istr = String.translate (fn #"~" => "-" | c => String.str c) (Int.toString i)
            in
              CharBuf.pushChar (buf, #"[");
              CharBuf.pushString (buf, istr);
              CharBuf.pushChar (buf, #"]");
              false
            end
        | Append => (CharBuf.pushString (buf, "[-]"); false)
        | Wildcard =>
            (if isFirst then CharBuf.pushChar (buf, #"*")
             else CharBuf.pushString (buf, "[]");
             false)
        | Recursive => (CharBuf.pushString (buf, ".."); true)
      val _ = List.foldl step true p
    in
      CharBuf.toString buf
    end

  fun formatSignedInt (i : int) : string =
    String.translate (fn #"~" => "-" | c => String.str c) (Int.toString i)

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
          if allDigits 0 then (Int.fromString s handle Overflow => NONE) else NONE
        end
    end

  fun parseJsonPointer (s : string) : path =
    let
      val ptr =
        JsonPointer.parse s
        handle JsonPos.JsonError e =>
          pathErr (if String.size s = 0 orelse String.sub (s, 0) = #"/" then "P010" else "P011", #message e)
      fun toSeg tok =
        if tok = "-" then Append
        else
          case isNonNegIntTok tok of
            SOME idx => Index idx
          | NONE => Key tok
    in
      List.map toSeg (JsonPointer.tokens ptr)
    end

  fun toJsonPointer (p : path) : string =
    let
      fun segTok seg =
        case seg of
          Key k => k
        | Index i =>
            if i < 0 then pathErr ("P012", "RFC 6901 JSON Pointer does not allow negative index")
            else Int.toString i
        | Append => "-"
        | Wildcard => pathErr ("P013", "RFC 6901 JSON Pointer does not support wildcards")
        | Recursive => pathErr ("P013", "RFC 6901 JSON Pointer does not support recursive descent")
    in
      JsonPointer.toString (JsonPointer.fromTokens (List.map segTok p))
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
        let val k = formatSignedInt i in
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
