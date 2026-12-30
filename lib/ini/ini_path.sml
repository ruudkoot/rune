(* Structured INI paths and RFC 6901 JSON Pointer bridge
   (docs/plans/lib/ini.md, M7). *)

(* Implements: INI_PATH *)
structure IniPath :> INI_PATH =
struct
  datatype target =
      DocRoot
    | SectionTarget of Ini.section_key
    | KeyTarget of Ini.section_key * string
    | IndexTarget of Ini.section_key * string * int

  type path = target

  val root : path = DocRoot
  fun section s : path = SectionTarget s
  fun key (s, k) : path = KeyTarget (s, k)
  fun index (s, k, i) : path = IndexTarget (s, k, i)
  fun targetOf (p : path) = p
  fun equal (a : path, b : path) = (a = b)

  fun pathErr (code, msg) =
    raise IniPos.IniError {
      category = IniPos.Path,
      code = code,
      message = msg,
      span = IniPos.emptySpan,
      context = NONE
    }

  fun formatSignedInt (i : int) : string =
    String.translate (fn #"~" => "-" | c => String.str c) (Int.toString i)

  fun parseSignedInt (s : string) : int option =
    let
      val n = String.size s
    in
      if n = 0 then NONE
      else
        let
          val (neg, startIdx) =
            if String.sub (s, 0) = #"-" then (true, 1) else (false, 0)
          fun loop (i, sigCount, acc) =
            if i >= n then
              let val v = if neg then IntInf.~ acc else acc
              in SOME (IntInf.toInt v) handle Overflow => NONE end
            else
              let val c = String.sub (s, i)
              in
                if Ascii.isDigit c then
                  let
                    val d = Char.ord c - Char.ord #"0"
                    val sig1 = if sigCount = 0 andalso d = 0 then 0 else sigCount + 1
                  in
                    if sig1 > 20 then NONE
                    else loop (i + 1, sig1, IntInf.+ (IntInf.* (acc, IntInf.fromInt 10), IntInf.fromInt d))
                  end
                else NONE
              end
        in
          if startIdx >= n then NONE
          else loop (startIdx, 0, IntInf.fromInt 0)
        end
    end

  fun parseBracketIndex (s : string, openIdx : int) : int =
    let
      val n = String.size s
    in
      if openIdx >= n orelse String.sub (s, openIdx) <> #"[" orelse String.sub (s, n - 1) <> #"]" then
        pathErr ("P007", "malformed index suffix in path: " ^ s)
      else
        let val idxStr = String.substring (s, openIdx + 1, n - openIdx - 2)
        in
          case parseSignedInt idxStr of
            SOME idx => idx
          | NONE => pathErr ("P007", "invalid index in path: " ^ idxStr)
        end
    end

  fun splitKeyIndex (raw : string) : string * int option =
    let
      val n = String.size raw
    in
      if n >= 3 andalso String.sub (raw, n - 1) = #"]" then
        let
          fun findOpen i =
            if i < 0 then NONE
            else if String.sub (raw, i) = #"[" then SOME i
            else findOpen (i - 1)
        in
          case findOpen (n - 2) of
            NONE => (raw, NONE)
          | SOME oi =>
              let
                val idxStr = String.substring (raw, oi + 1, n - oi - 2)
              in
                case parseSignedInt idxStr of
                  SOME idx =>
                    let val base = String.substring (raw, 0, oi)
                    in
                      if String.size base = 0 then pathErr ("P002", "empty key before index in path")
                      else (base, SOME idx)
                    end
                | NONE => (raw, NONE) (* Could be Freedesktop localized key Name[fr] *)
              end
        end
      else (raw, NONE)
    end

  fun parseQuoted (s : string, start : int) : string * int =
    let
      val n = String.size s
      val buf = CharBuf.new 64
      fun loop i =
        if i >= n then pathErr ("P003", "unterminated quoted segment in path")
        else
          let val c = String.sub (s, i)
          in
            if c = #"\"" then (CharBuf.toString buf, i + 1)
            else if c = #"\\" then
              if i + 1 >= n then pathErr ("P003", "dangling escape in path")
              else (CharBuf.pushChar (buf, String.sub (s, i + 1)); loop (i + 2))
            else (CharBuf.pushChar (buf, c); loop (i + 1))
          end
    in
      loop (start + 1)
    end

  fun escapeQuoted (s : string) : string =
    let
      val buf = CharBuf.new 64
      val () = CharBuf.pushChar (buf, #"\"")
      val n = String.size s
      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (s, i)
          in
            if c = #"\"" then CharBuf.pushString (buf, "\\\"")
            else if c = #"\\" then CharBuf.pushString (buf, "\\\\")
            else CharBuf.pushChar (buf, c);
            loop (i + 1)
          end
      val () = loop 0
      val () = CharBuf.pushChar (buf, #"\"")
    in
      CharBuf.toString buf
    end

  fun parse (s : string) : path =
    let
      val n = String.size s
    in
      if n = 0 then DocRoot
      else if s = "[]" then SectionTarget Ini.Root
      else if String.sub (s, 0) = #"[" then
        (* Section-only target: `[sec]` or `[sec "sub"]` *)
        if n < 3 orelse String.sub (s, n - 1) <> #"]" then
          pathErr ("P001", "unclosed section target in path: " ^ s)
        else
          let
            val inner = String.substring (s, 1, n - 2)
            (* Check if Git `[sec "sub"]` *)
            fun findQuote i =
              if i >= String.size inner then NONE
              else if String.sub (inner, i) = #"\"" then SOME i
              else findQuote (i + 1)
          in
            case findQuote 0 of
              NONE => SectionTarget (Ini.sec inner)
            | SOME qi =>
                let
                  val secName = IniLexer.trimHspace (String.substring (inner, 0, qi))
                  val (subName, nextIdx) = parseQuoted (inner, qi)
                in
                  if String.size secName = 0 orelse nextIdx <> String.size inner then
                    pathErr ("P004", "malformed subsection target in path: " ^ s)
                  else SectionTarget (Ini.subsec (secName, subName))
                end
          end
      else if String.sub (s, 0) = #"." then
        (* Root key target: `.key`, `."a.b"`, `.key[i]`, or `."a.b"[i]` *)
        let
          val rest = String.substring (s, 1, n - 1)
          val rn = String.size rest
        in
          if rn = 0 then pathErr ("P005", "empty root key in path")
          else if String.sub (rest, 0) = #"\"" then
            let val (k, nxt) = parseQuoted (rest, 0)
            in
              if nxt = rn then KeyTarget (Ini.Root, k)
              else IndexTarget (Ini.Root, k, parseBracketIndex (rest, nxt))
            end
          else
            case splitKeyIndex rest of
              (k, NONE) => KeyTarget (Ini.Root, k)
            | (k, SOME i) => IndexTarget (Ini.Root, k, i)
        end
      else
        (* Parse dotted segments: sec | sec.key | sec."sub".key | sec.key[i] | sec."k.1"[i] *)
        let
          fun scanSegs (i : int, acc : (string * bool * int option) list) : (string * bool * int option) list =
            if i >= n then List.rev acc
            else if String.sub (s, i) = #"\"" then
              let
                val (q, nxt) = parseQuoted (s, i)
              in
                if nxt = n then List.rev ((q, true, NONE) :: acc)
                else if String.sub (s, nxt) = #"." then
                  if nxt + 1 >= n then pathErr ("P006", "trailing '.' in path")
                  else scanSegs (nxt + 1, (q, true, NONE) :: acc)
                else if String.sub (s, nxt) = #"[" then
                  let val idx = parseBracketIndex (s, nxt)
                  in List.rev ((q, true, SOME idx) :: acc) end
                else pathErr ("P007", "expected '.' or '[' after quoted segment in path")
              end
            else
              let
                fun findDot j =
                  if j >= n then n
                  else if String.sub (s, j) = #"." then j
                  else findDot (j + 1)
                val dIdx = findDot i
                val seg = String.substring (s, i, dIdx - i)
                val () = if String.size seg = 0 then pathErr ("P006", "empty segment in path") else ()
              in
                if dIdx = n then List.rev ((seg, false, NONE) :: acc)
                else if dIdx + 1 >= n then pathErr ("P006", "trailing '.' in path")
                else scanSegs (dIdx + 1, (seg, false, NONE) :: acc)
              end
          val segs = scanSegs (0, [])
        in
          case segs of
            [(secName, _, NONE)] => SectionTarget (Ini.sec secName)
          | [(secName, _, NONE), (kRaw, false, NONE)] =>
              (case splitKeyIndex kRaw of
                 (k, NONE) => KeyTarget (Ini.sec secName, k)
               | (k, SOME idx) => IndexTarget (Ini.sec secName, k, idx))
          | [(secName, _, NONE), (kRaw, true, NONE)] =>
              KeyTarget (Ini.sec secName, kRaw)
          | [(secName, _, NONE), (kRaw, true, SOME idx)] =>
              IndexTarget (Ini.sec secName, kRaw, idx)
          | [(secName, _, NONE), (subName, _, NONE), (kRaw, false, NONE)] =>
              (case splitKeyIndex kRaw of
                 (k, NONE) => KeyTarget (Ini.subsec (secName, subName), k)
               | (k, SOME idx) => IndexTarget (Ini.subsec (secName, subName), k, idx))
          | [(secName, _, NONE), (subName, _, NONE), (kRaw, true, NONE)] =>
              KeyTarget (Ini.subsec (secName, subName), kRaw)
          | [(secName, _, NONE), (subName, _, NONE), (kRaw, true, SOME idx)] =>
              IndexTarget (Ini.subsec (secName, subName), kRaw, idx)
          | _ => pathErr ("P008", "too many or malformed segments in INI path: " ^ s)
        end
    end

  fun needsQuote (s : string) : bool =
    String.size s = 0 orelse CharVector.exists (fn c => c = #"." orelse c = #"\"" orelse c = #"\\") s

  fun needsQuoteKey (s : string) : bool =
    needsQuote s
    orelse ((Option.isSome (#2 (splitKeyIndex s))) handle IniPos.IniError _ => true)

  fun fmtSeg (s : string) : string =
    if needsQuote s then escapeQuoted s else s

  fun fmtKey (s : string) : string =
    if needsQuoteKey s then escapeQuoted s else s

  fun fmtIdx (i : int) : string =
    "[" ^ formatSignedInt i ^ "]"

  fun toString (p : path) : string =
    case p of
      DocRoot => ""
    | SectionTarget Ini.Root => "[]"
    | SectionTarget (Ini.Section {name, subsection = NONE}) => "[" ^ name ^ "]"
    | SectionTarget (Ini.Section {name, subsection = SOME sub}) =>
        "[" ^ name ^ " " ^ escapeQuoted sub ^ "]"
    | KeyTarget (Ini.Root, k) => "." ^ fmtKey k
    | KeyTarget (Ini.Section {name, subsection = NONE}, k) => fmtSeg name ^ "." ^ fmtKey k
    | KeyTarget (Ini.Section {name, subsection = SOME sub}, k) =>
        fmtSeg name ^ "." ^ escapeQuoted sub ^ "." ^ fmtKey k
    | IndexTarget (Ini.Root, k, i) => "." ^ fmtKey k ^ fmtIdx i
    | IndexTarget (Ini.Section {name, subsection = NONE}, k, i) =>
        fmtSeg name ^ "." ^ fmtKey k ^ fmtIdx i
    | IndexTarget (Ini.Section {name, subsection = SOME sub}, k, i) =>
        fmtSeg name ^ "." ^ escapeQuoted sub ^ "." ^ fmtKey k ^ fmtIdx i

  (* ---- RFC 6901 JSON Pointer (delegating escaping/parsing to JsonPointer) ---- *)

  fun jpToSecKey (tok : string) : Ini.section_key =
    if tok = "" then Ini.Root
    else Ini.sec tok

  fun parseJsonPointer (s : string) : path =
    if s = "" then DocRoot
    else if String.sub (s, 0) <> #"/" then
      pathErr ("P009", "JSON Pointer must be empty or begin with '/'")
    else
      let
        val ptr =
          JsonPointer.parse s
          handle JsonPos.JsonError e => pathErr ("P010", #message e)
        val toks = JsonPointer.tokens ptr
      in
        case toks of
          [sTok] => SectionTarget (jpToSecKey sTok)
        | [sTok, kTok] => KeyTarget (jpToSecKey sTok, kTok)
        | [sTok, kTok, iTok] =>
            (case parseSignedInt iTok of
               SOME idx => IndexTarget (jpToSecKey sTok, kTok, idx)
             | NONE => pathErr ("P011", "invalid array index in JSON Pointer: " ^ iTok))
        | _ => pathErr ("P012", "INI JSON Pointer has at most 3 tokens (section/key/index)")
      end

  fun secToken (s : Ini.section_key) : string =
    case s of
      Ini.Root => ""
    | Ini.Section {name, subsection = NONE} => name
    | Ini.Section {name, subsection = SOME sub} => name ^ "." ^ sub

  fun toJsonPointer (p : path) : string =
    case p of
      DocRoot => ""
    | SectionTarget s => JsonPointer.toString (JsonPointer.fromTokens [secToken s])
    | KeyTarget (s, k) => JsonPointer.toString (JsonPointer.fromTokens [secToken s, k])
    | IndexTarget (s, k, i) => JsonPointer.toString (JsonPointer.fromTokens [secToken s, k, formatSignedInt i])

  (* ---- Evaluation against Ini.document ---- *)

  fun resolveIndex (xs : 'a list, i : int) : 'a option =
    let
      val len = List.length xs
      val eff = if i < 0 then len + i else i
    in
      if eff < 0 orelse eff >= len then NONE
      else SOME (List.nth (xs, eff))
    end

  fun get (p : path, d : Ini.document) : string option =
    case p of
      DocRoot => NONE
    | SectionTarget _ => NONE
    | KeyTarget (s, k) => Ini.get (d, s, k)
    | IndexTarget (s, k, i) => resolveIndex (Ini.getAll (d, s, k), i)

  fun getAll (p : path, d : Ini.document) : string list =
    case p of
      DocRoot => []
    | SectionTarget s =>
        List.mapPartial #value (Ini.entries (d, s))
    | KeyTarget (s, k) => Ini.getAll (d, s, k)
    | IndexTarget (s, k, i) =>
        (case resolveIndex (Ini.getAll (d, s, k), i) of
           SOME v => [v]
         | NONE => [])

  fun exists (p : path, d : Ini.document) : bool =
    case p of
      DocRoot => true
    | SectionTarget s => Ini.hasSection (d, s)
    | KeyTarget (s, k) => Ini.hasKey (d, s, k)
    | IndexTarget (s, k, i) => Option.isSome (resolveIndex (Ini.getAll (d, s, k), i))
end
