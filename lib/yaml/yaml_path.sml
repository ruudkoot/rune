(* YAML path expressions: RFC 6901 JSON Pointer and dot/yq syntax
   (docs/plans/lib/yaml.md, M7). *)

(* Implements: YAML_PATH *)
structure YamlPath :> YAML_PATH =
struct
  datatype segment =
      Key of string
    | ValueKey of Yaml.value
    | Index of int
    | Append
    | Wildcard
    | Recursive

  type path = segment list

  fun pathError (code, msg) =
    raise YamlPos.YamlError {
      category = YamlPos.Path,
      code = code,
      message = msg,
      span = YamlPos.emptySpan,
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

  fun equalSeg (a, b) =
    case (a, b) of
      (Key x, Key y) => x = y
    | (ValueKey x, ValueKey y) => Yaml.equal (x, y)
    | (Index x, Index y) => x = y
    | (Append, Append) => true
    | (Wildcard, Wildcard) => true
    | (Recursive, Recursive) => true
    | _ => false

  fun equal ([], []) = true
    | equal (x :: xs, y :: ys) = equalSeg (x, y) andalso equal (xs, ys)
    | equal _ = false

  (* ---- RFC 6901 JSON Pointer ---- *)

  fun unescapePtrToken (s : string) : string =
    let
      val n = String.size s
      val cb = CharBuf.new n
      fun loop i =
        if i >= n then CharBuf.contents cb
        else if String.sub (s, i) = #"~" then
          if i + 1 >= n then pathError ("P001", "dangling '~' escape in JSON Pointer")
          else
            case String.sub (s, i + 1) of
              #"0" => (CharBuf.pushChar (cb, #"~"); loop (i + 2))
            | #"1" => (CharBuf.pushChar (cb, #"/"); loop (i + 2))
            | c => pathError ("P001", "invalid JSON Pointer escape '~" ^ String.str c ^ "'")
        else (CharBuf.pushChar (cb, String.sub (s, i)); loop (i + 1))
    in
      loop 0
    end

  fun escapePtrToken (s : string) : string =
    String.translate (fn #"~" => "~0" | #"/" => "~1" | c => String.str c) s

  fun isNonNegIntToken (s : string) : int option =
    let val n = String.size s in
      if n = 0 then NONE
      else if n = 1 andalso String.sub (s, 0) = #"0" then SOME 0
      else if String.sub (s, 0) >= #"1" andalso String.sub (s, 0) <= #"9"
              andalso CharVector.all Ascii.isDigit s then
        Int.fromString s
      else NONE
    end

  fun parseJsonPointer (s : string) : path =
    if String.size s = 0 then []
    else if String.sub (s, 0) <> #"/" then
      pathError ("P002", "JSON Pointer must be empty or start with '/'")
    else
      let
        val rawTokens = String.fields (fn c => c = #"/") (String.extract (s, 1, NONE))
        fun toSeg tok =
          if tok = "-" then Append
          else
            let val unesc = unescapePtrToken tok in
              case isNonNegIntToken unesc of
                SOME idx => Index idx
              | NONE => Key unesc
            end
      in
        List.map toSeg rawTokens
      end

  fun toJsonPointer (p : path) : string =
    let
      fun segStr seg =
        case seg of
          Key k => "/" ^ escapePtrToken k
        | ValueKey (Yaml.String k) => "/" ^ escapePtrToken k
        | Index i =>
            if i < 0 then pathError ("P003", "negative index cannot be rendered as JSON Pointer")
            else "/" ^ Int.toString i
        | Append => "/-"
        | _ => pathError ("P004", "non-concrete or non-string segment cannot be rendered as JSON Pointer")
    in
      String.concat (List.map segStr p)
    end

  (* ---- Dot / yq path syntax ---- *)

  fun isBareIdentChar c =
    Ascii.isAlphaNum c orelse c = #"_" orelse c = #"-"

  fun parseDot (s : string) : path =
    let
      val n = String.size s
      fun parseQuoted (i : int, q : char) : string * int =
        let
          val cb = CharBuf.new 16
          fun loop j =
            if j >= n then pathError ("P005", "unterminated quoted segment in path")
            else
              let val c = String.sub (s, j) in
                if c = q then (CharBuf.contents cb, j + 1)
                else if q = #"\"" andalso c = #"\\" andalso j + 1 < n then
                  let val esc = String.sub (s, j + 1) in
                    (case esc of
                       #"n" => CharBuf.pushChar (cb, #"\n")
                     | #"t" => CharBuf.pushChar (cb, #"\t")
                     | #"r" => CharBuf.pushChar (cb, #"\r")
                     | #"\\" => CharBuf.pushChar (cb, #"\\")
                     | #"\"" => CharBuf.pushChar (cb, #"\"")
                     | _ => CharBuf.pushChar (cb, esc));
                    loop (j + 2)
                  end
                else (CharBuf.pushChar (cb, c); loop (j + 1))
              end
        in
          loop (i + 1)
        end

      fun parseSignedInt (str : string) : int option =
        let val m = String.size str in
          if m = 0 then NONE
          else if String.sub (str, 0) = #"-" then
            if m > 1 andalso CharVector.all Ascii.isDigit (String.extract (str, 1, NONE)) then
              (case Int.fromString (String.extract (str, 1, NONE)) of
                 SOME k => SOME (~k)
               | NONE => NONE)
            else NONE
          else if CharVector.all Ascii.isDigit str then Int.fromString str
          else NONE
        end

      fun parseBracket (i : int) : segment * int =
        let
          val j = i + 1 (* after '[' *)
        in
          if j >= n then pathError ("P006", "unterminated '[' in path")
          else if String.sub (s, j) = #"]" then (Wildcard, j + 1)
          else if String.sub (s, j) = #"\"" orelse String.sub (s, j) = #"'" then
            let
              val (k, nextI) = parseQuoted (j, String.sub (s, j))
            in
              if nextI < n andalso String.sub (s, nextI) = #"]" then (Key k, nextI + 1)
              else pathError ("P007", "expected ']' after quoted key in path")
            end
          else
            let
              fun findClose k =
                if k >= n then pathError ("P006", "unterminated '[' in path")
                else if String.sub (s, k) = #"]" then k
                else findClose (k + 1)
              val closeI = findClose j
              val inner = Ascii.trim (String.substring (s, j, closeI - j))
            in
              if inner = "*" then (Wildcard, closeI + 1)
              else if inner = "+" orelse inner = "-" then (Append, closeI + 1)
              else
                case parseSignedInt inner of
                  SOME idx => (Index idx, closeI + 1)
                | NONE => pathError ("P008", "invalid bracket index '" ^ inner ^ "' in path")
            end
        end

      fun loop (i : int, acc : segment list) : path =
        if i >= n then List.rev acc
        else
          let val c = String.sub (s, i) in
            if c = #"." then
              if i + 1 >= n then
                if null acc then [] else pathError ("P009", "trailing '.' in path")
              else if String.sub (s, i + 1) = #"." then
                let val nextI = i + 2 in
                  if nextI < n andalso (String.sub (s, nextI) = #"\"" orelse String.sub (s, nextI) = #"'") then
                    let val (k, afterQ) = parseQuoted (nextI, String.sub (s, nextI)) in
                      loop (afterQ, Key k :: Recursive :: acc)
                    end
                  else if nextI < n andalso isBareIdentChar (String.sub (s, nextI)) then
                    let
                      fun scanIdent k =
                        if k < n andalso isBareIdentChar (String.sub (s, k)) then scanIdent (k + 1) else k
                      val endI = scanIdent nextI
                    in
                      loop (endI, Key (String.substring (s, nextI, endI - nextI)) :: Recursive :: acc)
                    end
                  else
                    loop (nextI, Recursive :: acc)
                end
              else if String.sub (s, i + 1) = #"*" then
                loop (i + 2, Wildcard :: acc)
              else if String.sub (s, i + 1) = #"\"" orelse String.sub (s, i + 1) = #"'" then
                let val (k, nextI) = parseQuoted (i + 1, String.sub (s, i + 1)) in
                  loop (nextI, Key k :: acc)
                end
              else if String.sub (s, i + 1) = #"[" then
                loop (i + 1, acc)
              else
                let
                  fun scanIdent k =
                    if k < n andalso isBareIdentChar (String.sub (s, k)) then scanIdent (k + 1) else k
                  val endI = scanIdent (i + 1)
                in
                  if endI = i + 1 then pathError ("P010", "empty key after '.' in path")
                  else loop (endI, Key (String.substring (s, i + 1, endI - (i + 1))) :: acc)
                end
            else if c = #"[" then
              let val (seg, nextI) = parseBracket i in
                loop (nextI, seg :: acc)
              end
            else
              pathError ("P011", "unexpected character '" ^ String.str c ^ "' in dot path")
          end
    in
      if n = 0 orelse s = "." then []
      else if String.sub (s, 0) <> #"." andalso String.sub (s, 0) <> #"[" then
        pathError ("P012", "dot path must start with '.' or '['")
      else
        loop (0, [])
    end

  fun isBareKey s =
    String.size s > 0 andalso CharVector.all isBareIdentChar s

  fun quoteDotKey s =
    let
      val esc = String.translate (fn #"\"" => "\\\"" | #"\\" => "\\\\" | #"\n" => "\\n" | #"\t" => "\\t" | c => String.str c) s
    in
      "\"" ^ esc ^ "\""
    end

  fun toDot (p : path) : string =
    if null p then "."
    else
      let
        fun fmt seg =
          case seg of
            Key k => if isBareKey k then "." ^ k else "." ^ quoteDotKey k
          | ValueKey (Yaml.String k) => if isBareKey k then "." ^ k else "." ^ quoteDotKey k
          | ValueKey v => "[" ^ YamlEmitter.formatDoubleQuoted (Ascii.trim (Yaml.encode v)) ^ "]"
          | Index i => "[" ^ (if i < 0 then "-" ^ Int.toString (~i) else Int.toString i) ^ "]"
          | Append => "[-]"
          | Wildcard => "[]"
          | Recursive => ".."
      in
        String.concat (List.map fmt p)
      end

  (* ---- Evaluation over Yaml.value ---- *)

  fun resolveIndex (len : int, i : int) : int option =
    let val idx = if i < 0 then len + i else i in
      if idx >= 0 andalso idx < len then SOME idx else NONE
    end

  fun descendants (v : Yaml.value) : Yaml.value list =
    let
      val acc = ref ([] : Yaml.value list)
      fun walk x =
        (acc := x :: !acc;
         case x of
           Yaml.Seq xs => List.app walk xs
         | Yaml.Map kvs => List.app (fn (_, vv) => walk vv) kvs
         | _ => ())
      val () = walk v
    in
      List.rev (!acc)
    end

  fun stepSeg (seg : segment, v : Yaml.value) : Yaml.value list =
    case seg of
      Key k =>
        (case Yaml.getField (k, v) of
           SOME x => [x]
         | NONE =>
             (* JSON Pointer compatibility: numeric string may index sequence *)
             case (v, isNonNegIntToken k) of
               (Yaml.Seq xs, SOME idx) =>
                 (case Yaml.getIndex (idx, Yaml.Seq xs) of SOME x => [x] | NONE => [])
             | _ => [])
    | ValueKey k =>
        (case Yaml.getKey (k, v) of SOME x => [x] | NONE => [])
    | Index i =>
        (case v of
           Yaml.Seq xs =>
             (case resolveIndex (List.length xs, i) of
                SOME idx => (case Yaml.getIndex (idx, Yaml.Seq xs) of SOME x => [x] | NONE => [])
              | NONE => [])
         | Yaml.Map _ =>
             (* JSON Pointer compatibility: integer segment may match string or int key in map *)
             (case Yaml.getField (Int.toString i, v) of
                SOME x => [x]
              | NONE =>
                  (case Yaml.getKey (Yaml.Int (IntInf.fromInt i), v) of SOME x => [x] | NONE => []))
         | _ => [])
    | Append => []
    | Wildcard =>
        (case v of
           Yaml.Seq xs => xs
         | Yaml.Map kvs => List.map #2 kvs
         | _ => [])
    | Recursive => descendants v

  fun getAll (p : path, v : Yaml.value) : Yaml.value list =
    List.foldl (fn (seg, cur) => List.concat (List.map (fn x => stepSeg (seg, x)) cur)) [v] p

  fun get (p : path, v : Yaml.value) : Yaml.value option =
    if not (isConcrete p) then NONE
    else
      case getAll (p, v) of
        [x] => SOME x
      | _ => NONE

  fun exists (p : path, v : Yaml.value) : bool =
    not (null (getAll (p, v)))
end
