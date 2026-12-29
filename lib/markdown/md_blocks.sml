(* Span-accurate CommonMark 0.31.2 + GFM 0.29 + extensions block parser (M2).

   Zero full-string String.explode; tracks 63-bit byte offsets & 1-based lines
   for every top-level block, enforces MdConfig.limits, parses YAML/TOML/JSON
   frontmatter via lib/yaml, lib/toml & lib/json, GFM tables (with \| inside
   code spans), GFM task lists, footnotes, GitHub alerts, math blocks, heading
   IDs, and definition lists. *)

structure MdBlocks =
struct
  type line_rec = {
    rawStart : int,
    rawEnd : int,
    lineNo : int,
    text : string (* tab-expanded to stops of 4 for CommonMark indentation *)
  }

  fun mdErr (sp, cat, code, msg) =
    raise MdPos.MdError {
      category = cat,
      code = code,
      message = msg,
      span = sp,
      context = NONE
    }

  fun makeSpan (srcName : string option, startOff : int, startLine : int, endOff : int, endLine : int) : MdPos.span =
    {
      source = srcName,
      startPos = {byteOffset = IntInf.fromInt startOff, bitOffset = 0, line = startLine, column = 1},
      endPos = {byteOffset = IntInf.fromInt endOff, bitOffset = 0, line = endLine, column = 1}
    }

  fun isSpaceTab c = c = #" " orelse c = #"\t"
  fun isBlank s = CharVector.all isSpaceTab s
  fun lead s =
    let
      val n = String.size s
      fun go i = if i < n andalso String.sub (s, i) = #" " then go (i + 1) else i
    in go 0 end

  fun dropSpaces (s, k) =
    let
      val n = String.size s
      fun go (i, r) = if r > 0 andalso i < n andalso String.sub (s, i) = #" " then go (i + 1, r - 1) else i
    in String.extract (s, go (0, k), NONE) end

  fun trimLeft s = Ascii.trimLeftWith MdUnicode.isAsciiWhite s
  fun trimRight s = Ascii.trimRightWith MdUnicode.isAsciiWhite s
  fun trim s = Ascii.trimWith MdUnicode.isAsciiWhite s
  fun lower s = Ascii.toLower s
  fun startsWith (s, i, t) =
    let
      val sn = String.size s
      val tn = String.size t
      fun loop k =
        if k >= tn then true
        else if String.sub (s, i + k) <> String.sub (t, k) then false
        else loop (k + 1)
    in
      i + tn <= sn andalso loop 0
    end
  fun countChar (s, i, c) =
    let val n = String.size s
        fun go j = if j < n andalso String.sub (s, j) = c then go (j + 1) else j - i
    in go i end

  fun expandFrom (s : string, col : int) : string =
    let
      val n = String.size s
      fun hasLeadTab i =
        if i >= n then false
        else case String.sub (s, i) of
               #" " => hasLeadTab (i + 1)
             | #"\t" => true
             | _ => false
    in
      if not (hasLeadTab 0) then s
      else
        let
          val buf = CharBuf.new (n + 8)
          fun go (i, c) =
            if i < n andalso String.sub (s, i) = #" " then
              (CharBuf.pushChar (buf, #" "); go (i + 1, c + 1))
            else if i < n andalso String.sub (s, i) = #"\t" then
              let val sp = 4 - c mod 4 in
                CharBuf.pushString (buf, CharVector.tabulate (sp, fn _ => #" "));
                go (i + 1, c + sp)
              end
            else
              (if i < n then CharBuf.pushSubstring (buf, Substring.substring (s, i, n - i)) else ();
               CharBuf.toString buf)
        in
          go (0, col)
        end
    end

  fun expandLead s = expandFrom (s, 0)

  (* Split input into line records WITHOUT String.explode, tracking exact raw byte offsets *)
  fun scanLines (rawText : string, startOffset : int, startLineNo : int) : line_rec list =
    let
      val n = String.size rawText
      fun loop (i, lineNo, acc) =
        if i >= n then List.rev acc
        else
          let
            fun findEol j =
              if j >= n then (j, j)
              else
                let val c = String.sub (rawText, j) in
                  if c = #"\n" then (j, j + 1)
                  else if c = #"\r" then
                    if j + 1 < n andalso String.sub (rawText, j + 1) = #"\n" then (j, j + 2)
                    else (j, j + 1)
                  else findEol (j + 1)
                end
            val (contentEnd, nextI) = findEol i
            val rawLine = MdUnicode.sanitizeNul (String.substring (rawText, i, contentEnd - i))
            val rec' : line_rec = {
              rawStart = i,
              rawEnd = nextI,
              lineNo = lineNo,
              text = expandLead rawLine
            }
          in
            loop (nextI, lineNo + 1, rec' :: acc)
          end
    in
      loop (startOffset, startLineNo, [])
    end

  fun body s = if lead s < 4 then SOME (String.extract (s, lead s, NONE)) else NONE

  fun jsonBraceDelta (l : string, depth0 : int) : int =
    let
      val m = String.size l
      fun go (i, d, inStr) =
        if i >= m then d
        else
          let val c = String.sub (l, i) in
            if inStr then
              if c = #"\\" then go (i + 2, d, true)
              else if c = #"\"" then go (i + 1, d, false)
              else go (i + 1, d, true)
            else
              if c = #"\"" then go (i + 1, d, true)
              else if c = #"{" then go (i + 1, d + 1, false)
              else if c = #"}" then go (i + 1, d - 1, false)
              else go (i + 1, d, false)
          end
    in
      go (0, depth0, false)
    end

  (* ---- Frontmatter extraction at byte offset 0 ---- *)
  fun extractFrontmatter (cfg : MdConfig.config, src : string, startOff : int) : (MdAst.frontmatter option * int * int) =
    if not (MdConfig.frontmatterOf cfg) then (NONE, startOff, 1)
    else
      let
        val n = String.size src
        val srcName = MdConfig.sourceNameOf cfg
        fun readLine i =
          let
            fun findEol j =
              if j >= n then (j, j)
              else if String.sub (src, j) = #"\n" then (j, j + 1)
              else if String.sub (src, j) = #"\r" then
                if j + 1 < n andalso String.sub (src, j + 1) = #"\n" then (j, j + 2)
                else (j, j + 1)
              else findEol (j + 1)
            val (ce, ni) = findEol i
          in
            (String.substring (src, i, ce - i), ni)
          end
        val (firstLine, afterFirst) = readLine startOff
        val tFirst = trimRight firstLine
      in
        if tFirst = "---" andalso afterFirst < n then
          let
            fun findClose (i, ln) =
              if i >= n then NONE
              else
                let
                  val (l, ni) = readLine i
                  val tl = trimRight l
                in
                  if tl = "---" orelse tl = "..." then SOME (i, ni, ln + 1)
                  else findClose (ni, ln + 1)
                end
          in
            case findClose (afterFirst, 2) of
              NONE => (NONE, startOff, 1) (* No closing delimiter: treat --- as normal thematic break *)
            | SOME (bodyEnd, afterClose, nextLine) =>
                let
                  val rawBody = String.substring (src, afterFirst, bodyEnd - afterFirst)
                  val sp = makeSpan (srcName, startOff, 1, afterClose, nextLine - 1)
                in
                  (SOME {kind = MdAst.FmYaml, raw = rawBody, span = sp}, afterClose, nextLine)
                end
          end
        else if tFirst = "+++" andalso afterFirst < n then
          let
            fun findClose (i, ln) =
              if i >= n then NONE
              else
                let
                  val (l, ni) = readLine i
                  val tl = trimRight l
                in
                  if tl = "+++" then SOME (i, ni, ln + 1)
                  else findClose (ni, ln + 1)
                end
          in
            case findClose (afterFirst, 2) of
              NONE => (NONE, startOff, 1)
            | SOME (bodyEnd, afterClose, nextLine) =>
                let
                  val rawBody = String.substring (src, afterFirst, bodyEnd - afterFirst)
                  val sp = makeSpan (srcName, startOff, 1, afterClose, nextLine - 1)
                in
                  (SOME {kind = MdAst.FmToml, raw = rawBody, span = sp}, afterClose, nextLine)
                end
          end
        else if tFirst = "{" andalso afterFirst < n then
          let
            fun findClose (i, ln, depth) =
              if i >= n then NONE
              else
                let
                  val (l, ni) = readLine i
                  val tl = trim l
                  val d' = jsonBraceDelta (l, depth)
                in
                  if d' = 0 andalso tl = "}" then SOME (ni, ln + 1)
                  else findClose (ni, ln + 1, d')
                end
          in
            case findClose (afterFirst, 2, 1) of
              NONE => (NONE, startOff, 1)
            | SOME (afterClose, nextLine) =>
                let
                  val rawBody = String.substring (src, startOff, afterClose - startOff)
                  val sp = makeSpan (srcName, startOff, 1, afterClose, nextLine - 1)
                in
                  (SOME {kind = MdAst.FmJson, raw = rawBody, span = sp}, afterClose, nextLine)
                end
          end
        else (NONE, startOff, 1)
      end

  (* ---- CommonMark 0.31.2 HTML block types 1..7 ---- *)
  val htmlType6 = [
    "address", "article", "aside", "base", "basefont", "blockquote", "body",
    "caption", "center", "col", "colgroup", "dd", "details", "dialog", "dir",
    "div", "dl", "dt", "fieldset", "figcaption", "figure", "footer", "form",
    "frame", "frameset", "h1", "h2", "h3", "h4", "h5", "h6", "head", "header",
    "hr", "html", "iframe", "legend", "li", "link", "main", "menu", "menuitem",
    "nav", "noframes", "ol", "optgroup", "option", "p", "param", "search",
    "section", "summary", "table", "tbody", "td", "tfoot", "th", "thead",
    "title", "tr", "track", "ul"
  ]

  val htmlType6Set : unit StringMap.map =
    List.foldl (fn (t, m) => StringMap.insert (m, t, ())) StringMap.empty htmlType6

  fun htmlStart l =
    case body l of
      NONE => NONE
    | SOME t =>
        if String.size t = 0 orelse String.sub (t, 0) <> #"<" then NONE
        else
          let
            val lo = lower t
            fun afterTag w =
              let val k = String.size w in
                startsWith (lo, 0, w)
                andalso (String.size lo = k orelse isSpaceTab (String.sub (lo, k)) orelse String.sub (lo, k) = #">")
              end
            fun nameAt i =
              let fun go j = if j < String.size lo andalso (Char.isAlphaNum (String.sub (lo, j)) orelse String.sub (lo, j) = #"-")
                             then go (j + 1) else j
              in String.substring (lo, i, go i - i) end
          in
            if afterTag "<pre" orelse afterTag "<script" orelse afterTag "<style" orelse afterTag "<textarea" then SOME 1
            else if startsWith (t, 0, "<!--") then SOME 2
            else if startsWith (t, 0, "<?") then SOME 3
            else if String.size t >= 3 andalso String.sub (t, 1) = #"!" andalso Char.isAlpha (String.sub (t, 2)) then SOME 4
            else if startsWith (t, 0, "<![CDATA[") then SOME 5
            else
              let
                val j = if String.size t >= 2 andalso String.sub (t, 1) = #"/" then 2 else 1
                val nm = nameAt j
                val endJ = j + String.size nm
                val ok =
                  Option.isSome (StringMap.find (htmlType6Set, nm))
                  andalso (endJ = String.size t orelse isSpaceTab (String.sub (t, endJ))
                           orelse String.sub (t, endJ) = #">" orelse startsWith (t, endJ, "/>"))
              in
                if ok then SOME 6
                else
                  case MdInlines.scanHtmlTag (t, 0) of
                    SOME k => if isBlank (String.extract (t, k, NONE)) then SOME 7 else NONE
                  | NONE => NONE
              end
          end

  fun htmlEnds (kind, l) =
    let val lo = lower l in
      case kind of
        1 => String.isSubstring "</pre>" lo orelse String.isSubstring "</script>" lo
             orelse String.isSubstring "</style>" lo orelse String.isSubstring "</textarea>" lo
      | 2 => String.isSubstring "-->" l
      | 3 => String.isSubstring "?>" l
      | 4 => String.isSubstring ">" l
      | 5 => String.isSubstring "]]>" l
      | _ => false
    end

  (* ---- ATX / Setext / Thematic / Fence / Quote / List / Table detectors ---- *)
  fun atx l =
    case body l of
      NONE => NONE
    | SOME t =>
        let val n = countChar (t, 0, #"#") in
          if n >= 1 andalso n <= 6 andalso (String.size t = n orelse isSpaceTab (String.sub (t, n))) then
            let
              val s = trim (String.extract (t, n, NONE))
              val m = String.size s
              fun stripClose k = if k > 0 andalso String.sub (s, k - 1) = #"#" then stripClose (k - 1) else k
              val j = stripClose m
              val content =
                if j = 0 then ""
                else if j < m andalso isSpaceTab (String.sub (s, j - 1)) then trimRight (String.substring (s, 0, j))
                else s
            in
              SOME (n, content)
            end
          else NONE
        end

  fun thematic l =
    case body l of
      NONE => false
    | SOME t =>
        let
          val stripped = String.translate (fn c => if isSpaceTab c then "" else String.str c) t
        in
          String.size stripped >= 3
          andalso (CharVector.all (fn c => c = #"-" ) stripped
                   orelse CharVector.all (fn c => c = #"*" ) stripped
                   orelse CharVector.all (fn c => c = #"_") stripped)
        end

  fun fence l =
    case body l of
      NONE => NONE
    | SOME t =>
        if String.size t = 0 then NONE
        else
          let
            val ch = String.sub (t, 0)
            val n = countChar (t, 0, ch)
          in
            if (ch = #"`" orelse ch = #"~") andalso n >= 3 then
              let val info = trim (String.extract (t, n, NONE)) in
                if ch = #"`" andalso String.isSubstring "`" info then NONE
                else SOME (ch, n, lead l, info)
              end
            else NONE
          end

  fun closesFence ((ch, n, _, _), l) =
    case body l of
      NONE => false
    | SOME t =>
        let val k = countChar (t, 0, ch) in
          k >= n andalso isBlank (String.extract (t, k, NONE))
        end

  fun setext l =
    case body l of
      NONE => NONE
    | SOME t =>
        let val s = trimRight t in
          if String.size s > 0 andalso CharVector.all (fn c => c = #"=") s then SOME 1
          else if String.size s > 0 andalso CharVector.all (fn c => c = #"-") s then SOME 2
          else NONE
        end

  fun quoteStart l =
    case body l of SOME t => String.size t > 0 andalso String.sub (t, 0) = #">" | NONE => false

  fun quoteRest l =
    let
      val col = lead l
      val t = String.extract (l, col + 1, NONE)
      val t = expandFrom (t, col + 1)
    in
      if String.size t > 0 andalso String.sub (t, 0) = #" " then String.extract (t, 1, NONE) else t
    end

  datatype marker = Bullet of char | Ordered of char * int

  fun listStart l =
    case body l of
      NONE => NONE
    | SOME t =>
        let
          val ind = lead l
          fun make (m, width) =
            let
              val after = expandFrom (String.extract (t, width, NONE), ind + width)
              val sp = lead after
              val empty = isBlank after
            in
              if empty then SOME {marker = m, indent = ind + width + 1, rest = "", empty = true}
              else if sp = 0 then NONE
              else if sp > 4 then SOME {marker = m, indent = ind + width + 1, rest = String.extract (after, 1, NONE), empty = false}
              else SOME {marker = m, indent = ind + width + sp, rest = String.extract (after, sp, NONE), empty = false}
            end
        in
          if String.size t > 0 andalso (String.sub (t, 0) = #"-" orelse String.sub (t, 0) = #"+" orelse String.sub (t, 0) = #"*")
          then make (Bullet (String.sub (t, 0)), 1)
          else
            let
              fun digits i = if i < String.size t andalso Char.isDigit (String.sub (t, i)) then digits (i + 1) else i
              val d = digits 0
            in
              if d >= 1 andalso d <= 9 andalso d < String.size t
                 andalso (String.sub (t, d) = #"." orelse String.sub (t, d) = #")")
              then make (Ordered (String.sub (t, d), valOf (Int.fromString (String.substring (t, 0, d)))), d + 1)
              else NONE
            end
        end

  fun sameKind (Bullet a, Bullet b) = a = b
    | sameKind (Ordered (a, _), Ordered (b, _)) = a = b
    | sameKind _ = false

  (* GFM section 4.10 pipe table row splitter: splits on unescaped '|', unescapes \| -> | *)
  fun tableCells (l : string) : string list =
    let
      val s = trim l
      val n = String.size s
      val s0 = if n > 0 andalso String.sub (s, 0) = #"|" then 1 else 0
      val sEnd =
        let
          fun escapedPipe idx =
            let
              fun countBs j = if j >= 0 andalso String.sub (s, j) = #"\\" then 1 + countBs (j - 1) else 0
            in
              countBs (idx - 1) mod 2 = 1
            end
        in
          if n > s0 andalso String.sub (s, n - 1) = #"|" andalso not (escapedPipe (n - 1)) then n - 1 else n
        end
      val buf = CharBuf.new 32
      fun go (i, acc) =
        if i >= sEnd then List.rev (trim (CharBuf.toString buf) :: acc)
        else
          let val c = String.sub (s, i) in
            if c = #"\\" andalso i + 1 < sEnd andalso String.sub (s, i + 1) = #"|" then
              (* GFM section 4.10: unescape \| inside cell even before code-span parsing! *)
              (CharBuf.pushChar (buf, #"|"); go (i + 2, acc))
            else if c = #"|" then
              let val cell = trim (CharBuf.toString buf) in
                CharBuf.clear buf;
                go (i + 1, cell :: acc)
              end
            else
              (CharBuf.pushChar (buf, c); go (i + 1, acc))
          end
    in
      if s0 >= sEnd then [] else go (s0, [])
    end

  fun delimiterRow (maxCols : int option) (l : string) : MdAst.alignment list option =
    case body l of
      NONE => NONE
    | SOME _ =>
        let
          val s = trim l
        in
          if String.size s = 0 orelse not (CharVector.exists (fn c => c = #"-" orelse c = #"|") s) then NONE
          else
            let
              val parts = tableCells s
              fun one p =
                let val n = String.size p in
                  if n = 0 then NONE
                  else
                    let
                      val left = String.sub (p, 0) = #":"
                      val right = String.sub (p, n - 1) = #":"
                      val a = if left then 1 else 0
                      val b = if right then n - 1 else n
                    in
                      if b > a andalso CharVector.all (fn c => c = #"-") (String.substring (p, a, b - a)) then
                        SOME (case (left, right) of
                                (true, true) => MdAst.AlignCenter
                              | (true, false) => MdAst.AlignLeft
                              | (false, true) => MdAst.AlignRight
                              | (false, false) => MdAst.AlignDefault)
                      else NONE
                    end
                end
              val mapped = List.map one parts
            in
              if not (List.null parts) andalso List.all Option.isSome mapped then
                (case maxCols of
                   SOME mc => if List.length parts > mc then NONE else SOME (List.map valOf mapped)
                 | NONE => SOME (List.map valOf mapped))
              else NONE
            end
        end

  fun stripHeadingId (allowIds : bool, content : string) : (string * string option) =
    if not allowIds then (content, NONE)
    else
      let
        val t = trimRight content
        val n = String.size t
        val found =
          if n >= 4 andalso String.sub (t, n - 1) = #"}" then
            let
              fun findOpen j =
                if j < 0 then NONE
                else if String.sub (t, j) = #"{" then SOME j
                else if MdUnicode.isAsciiWhite (String.sub (t, j)) then NONE
                else findOpen (j - 1)
            in
              case findOpen (n - 2) of
                SOME k =>
                  if k + 2 < n - 1 andalso String.sub (t, k + 1) = #"#"
                     andalso (k = 0 orelse MdUnicode.isSpaceTab (String.sub (t, k - 1))) then
                    SOME (trimRight (String.substring (t, 0, k)), SOME (String.substring (t, k + 2, n - k - 3)))
                  else NONE
              | NONE => NONE
            end
          else NONE
      in
        case found of SOME r => r | NONE => (content, NONE)
      end

  fun parseAlertTag (l : string) : MdAst.alert_kind option =
    let val u = Ascii.toUpper (trim l) in
      if u = "[!NOTE]" then SOME MdAst.AlertNote
      else if u = "[!TIP]" then SOME MdAst.AlertTip
      else if u = "[!IMPORTANT]" then SOME MdAst.AlertImportant
      else if u = "[!WARNING]" then SOME MdAst.AlertWarning
      else if u = "[!CAUTION]" then SOME MdAst.AlertCaution
      else NONE
    end

  fun parseFootnoteStart (l : string) : (string * string) option =
    case body l of
      NONE => NONE
    | SOME t =>
        if not (startsWith (t, 0, "[^")) then NONE
        else
          let
            val n = String.size t
            fun scan k =
              if k >= n orelse k > 128 then NONE
              else
                let val c = String.sub (t, k) in
                  if c = #"]" andalso k + 1 < n andalso String.sub (t, k + 1) = #":" then
                    if k > 2 then SOME (String.substring (t, 2, k - 2), trimLeft (String.extract (t, k + 2, NONE)))
                    else NONE
                  else if MdUnicode.isAsciiWhite c orelse c = #"[" orelse c = #"\\" then NONE
                  else scan (k + 1)
                end
          in
            scan 2
          end

  fun isDefLine (l : string) : string option =
    case body l of
      NONE => NONE
    | SOME t =>
        if String.size t >= 2 andalso String.sub (t, 0) = #":" andalso isSpaceTab (String.sub (t, 1)) then
          SOME (trimLeft (String.extract (t, 2, NONE)))
        else NONE

  fun isMathFence l =
    case body l of
      SOME t => trimRight t = "$$"
    | NONE => false

  (* ---- Raw block intermediate tree carrying exact spans ---- *)
  datatype raw =
      RHeading of {level : int, style : MdConfig.heading_style, text : string, span : MdPos.span}
    | RPara of {text : string, span : MdPos.span}
    | RCode of {info : string, fenced : bool, text : string, span : MdPos.span}
    | RMath of {tex : string, span : MdPos.span}
    | RHtml of {html : string, span : MdPos.span}
    | RQuote of {blocks : raw list, span : MdPos.span}
    | RAlert of {kind : MdAst.alert_kind, blocks : raw list, span : MdPos.span}
    | RList of {ordered : bool, start : int, tight : bool, items : (raw list * MdPos.span) list, span : MdPos.span}
    | RTable of {align : MdAst.alignment list, header : string list, rows : string list list, span : MdPos.span}
    | RDefList of {entries : (string * raw list list * MdPos.span) list, span : MdPos.span}
    | RRule of MdPos.span
    | RNothing

  type stream_defs = {
    defMap : MdInlines.link_target StringMap.map,
    footnoteNames : unit StringMap.map
  }

  val emptyStreamDefs : stream_defs = {
    defMap = StringMap.empty,
    footnoteNames = StringMap.empty
  }

  fun parseDocumentWithDefs (cfg : MdConfig.config, defs : stream_defs) (src : string)
      : MdAst.document * stream_defs =
    let
      val n = String.size src
      val lim = MdConfig.limitsOf cfg
      val srcName = MdConfig.sourceNameOf cfg
      val docSpan = makeSpan (srcName, 0, 1, n, 1)
      val () =
        case #maxInputBytes lim of
          SOME m => if n > m then mdErr (docSpan, MdPos.Limit, "L001", "input exceeds maxInputBytes limit") else ()
        | NONE => ()

      (* Strip optional UTF-8 BOM at byte 0 *)
      val startOff =
        if n >= 3 andalso Char.ord (String.sub (src, 0)) = 0xEF
           andalso Char.ord (String.sub (src, 1)) = 0xBB
           andalso Char.ord (String.sub (src, 2)) = 0xBF
        then 3 else 0

      val (fmOpt, bodyStartOff, bodyStartLine) = extractFrontmatter (cfg, src, startOff)
      val allLines = scanLines (src, bodyStartOff, bodyStartLine)
      val lastLineNo =
        case List.rev allLines of
          lr :: _ => #lineNo lr
        | [] => bodyStartLine

      val blockCount = ref 0
      val defMap : MdInlines.link_target StringMap.map ref = ref (#defMap defs)
      val defListRev : MdAst.link_def list ref = ref []
      val defCount = ref 0
      val footnotesRev : (string * raw list * MdPos.span) list ref = ref []
      val footnoteNames : unit StringMap.map ref = ref (#footnoteNames defs)

      fun bumpBlock sp =
        let val c = !blockCount + 1; val () = blockCount := c in
          case #maxBlocks lim of
            SOME m => if c > m then mdErr (sp, MdPos.Limit, "L002", "block count exceeds maxBlocks limit") else ()
          | NONE => ()
        end

      fun checkDepth (depth, sp) =
        case #maxDepth lim of
          SOME m => if depth > m then mdErr (sp, MdPos.Limit, "L004", "nesting depth exceeds maxDepth limit") else ()
        | NONE => ()

      fun spanOfLines ([] : line_rec list, fallbackSp : MdPos.span) : MdPos.span = fallbackSp
        | spanOfLines (first :: rest, _) =
            let val last = case List.rev rest of x :: _ => x | [] => first in
              makeSpan (srcName, #rawStart first, #lineNo first, #rawEnd last, #lineNo last)
            end

      fun interrupts l =
        Option.isSome (atx l) orelse Option.isSome (fence l) orelse thematic l orelse quoteStart l
        orelse (case htmlStart l of SOME k => k < 7 | NONE => false)
        orelse (case listStart l of
                  SOME {marker = Ordered (_, 1), empty = false, ...} => true
                | SOME {marker = Bullet _, empty = false, ...} => true
                | _ => false)
        orelse (MdConfig.mathOf cfg andalso isMathFence l)

      datatype para_state =
          PSIdle
        | PSIndentCode
        | PSFence of char * int
        | PSHtml of int
        | PSPara
        | PSQuote of para_state

      fun isInPara (st : para_state) : bool =
        case st of
          PSPara => true
        | PSQuote inner => isInPara inner
        | _ => false

      fun stepParaState (qDepth : int, sp : MdPos.span) (st : para_state, l : string) : para_state =
        let
          fun fromIdle () =
            if isBlank l then PSIdle
            else if lead l >= 4 then PSIndentCode
            else
              case fence l of
                SOME (ch, cnt, _, _) => PSFence (ch, cnt)
              | NONE =>
                  if Option.isSome (atx l) orelse thematic l then PSIdle
                  else if quoteStart l then
                    (checkDepth (qDepth + 1, sp);
                     PSQuote (stepParaState (qDepth + 1, sp) (PSIdle, quoteRest l)))
                  else
                    case htmlStart l of
                      SOME k => if k < 6 andalso htmlEnds (k, l) then PSIdle else PSHtml k
                    | NONE => PSPara
        in
          case st of
            PSIdle => fromIdle ()
          | PSIndentCode =>
              if isBlank l orelse lead l >= 4 then PSIndentCode else fromIdle ()
          | PSFence (ch, cnt) =>
              if closesFence ((ch, cnt, 0, ""), l) then PSIdle else PSFence (ch, cnt)
          | PSHtml k =>
              if k >= 6 then (if isBlank l then PSIdle else PSHtml k)
              else (if htmlEnds (k, l) then PSIdle else PSHtml k)
          | PSQuote inner =>
              if quoteStart l then
                (checkDepth (qDepth + 1, sp);
                 PSQuote (stepParaState (qDepth + 1, sp) (inner, quoteRest l)))
              else fromIdle ()
          | PSPara =>
              if isBlank l then PSIdle
              else if Option.isSome (setext l) then PSIdle
              else if interrupts l then fromIdle ()
              else PSPara
        end

      fun lazyLine (lr : line_rec) : line_rec =
        let val l = #text lr in
          if Option.isSome (setext l) then
            {rawStart = #rawStart lr, rawEnd = #rawEnd lr, lineNo = #lineNo lr, text = "\\" ^ trimLeft l}
          else lr
        end

      fun paragraphText (ls : line_rec list) =
        trimRight (String.concatWith "\n" (List.map (fn lr => trimLeft (#text lr)) ls))

      (* CommonMark section 4.7 link reference definitions at start of paragraph *)
      fun takeDefinitions (text : string, sp : MdPos.span) : string =
        let
          val m = String.size text
          fun at j = if j < m then String.sub (text, j) else #"\000"
          fun spaces j = if j < m andalso isSpaceTab (at j) then spaces (j + 1) else j
          fun spacesNl j = let val j1 = spaces j in if at j1 = #"\n" then spaces (j1 + 1) else j1 end
          fun label j =
            if at j <> #"[" then NONE
            else
              let
                fun go k =
                  if k >= m orelse k - j > 1000 then NONE
                  else case at k of
                         #"\\" => go (k + 2)
                       | #"[" => NONE
                       | #"]" => SOME k
                       | _ => go (k + 1)
              in
                case go (j + 1) of
                  SOME k =>
                    let val l = String.substring (text, j + 1, k - j - 1) in
                      if trim l = "" then NONE else SOME (l, k + 1)
                    end
                | NONE => NONE
              end
          fun dest j =
            if at j = #"<" then
              let fun go k = if k >= m orelse at k = #"\n" orelse at k = #"<" then NONE
                             else if at k = #"\\" then go (k + 2)
                             else if at k = #">" then SOME (String.substring (text, j + 1, k - j - 1), k + 1)
                             else go (k + 1)
              in go (j + 1) end
            else
              let
                fun go (k, depth) =
                  if k >= m orelse depth > 32 then (k, depth)
                  else
                    let val c = at k; val ordc = Char.ord c in
                      if ordc <= 32 orelse ordc = 127 then (k, depth)
                      else case c of
                             #"\\" => if k + 1 < m andalso MdUnicode.isAsciiPunct (at (k + 1)) then go (k + 2, depth) else go (k + 1, depth)
                           | #"(" => go (k + 1, depth + 1)
                           | #")" => if depth = 0 then (k, depth) else go (k + 1, depth - 1)
                           | _ => go (k + 1, depth)
                    end
                val (k, depth) = go (j, 0)
              in
                if k = j orelse depth <> 0 then NONE else SOME (String.substring (text, j, k - j), k)
              end
          fun title j =
            let val close = case at j of #"\"" => SOME #"\"" | #"'" => SOME #"'" | #"(" => SOME #")" | _ => NONE in
              case close of
                NONE => NONE
              | SOME c =>
                  let fun go k =
                        if k >= m then NONE
                        else if at k = #"\\" then go (k + 2)
                        else if at k = c then SOME (String.substring (text, j + 1, k - j - 1), k + 1)
                        else if at j = #"(" andalso at k = #"(" then NONE
                        else go (k + 1)
                  in go (j + 1) end
            end
          fun eol j = let val j1 = spaces j in if j1 >= m then SOME m else if at j1 = #"\n" then SOME (j1 + 1) else NONE end
          fun one j =
            case label (spaces j) of
              SOME (l, k) =>
                if at k <> #":" then NONE
                else
                  (case dest (spacesNl (k + 1)) of
                     SOME (d, k2) =>
                       let
                         val t = spacesNl k2
                         val withTitle =
                           if t > k2 then
                             case title t of
                               SOME (ti, k3) => (case eol k3 of SOME e => SOME (SOME ti, e) | NONE => NONE)
                             | NONE => NONE
                           else NONE
                       in
                         case withTitle of
                           SOME (ti, e) => SOME (l, d, ti, e)
                         | NONE => (case eol k2 of SOME e => SOME (l, d, NONE, e) | NONE => NONE)
                       end
                   | NONE => NONE)
            | NONE => NONE
          fun go j =
            case one j of
              SOME (l, d, ti, e) =>
                let
                  val norm = MdUnicode.normalizeLabel l
                  val unescD = MdUnicode.unescape d
                  val unescT = Option.map MdUnicode.unescape ti
                  val cnt = !defCount + 1
                  val () = defCount := cnt
                  val () =
                    case #maxLinkDefs lim of
                      SOME maxD => if cnt > maxD then mdErr (sp, MdPos.Limit, "L005", "link definition count exceeds maxLinkDefs limit") else ()
                    | NONE => ()
                  val () = defListRev := {label = l, normalized = norm, destination = unescD, title = unescT, span = sp} :: !defListRev
                  val () =
                    case StringMap.find (!defMap, norm) of
                      SOME _ => () (* CommonMark: first definition wins *)
                    | NONE => defMap := StringMap.insert (!defMap, norm, {destination = unescD, title = unescT})
                in
                  go e
                end
            | NONE => j
        in
          String.extract (text, go 0, NONE)
        end

      fun parseBlocks (depth : int) (ls : line_rec list) : (raw * bool) list =
        let
          fun go ([], _, acc) = List.rev acc
            | go (lr :: rest, blank, acc) =
                let
                  val l = #text lr
                  val sp1 = makeSpan (srcName, #rawStart lr, #lineNo lr, #rawEnd lr, #lineNo lr)
                in
                  if isBlank l then go (rest, true, acc)
                  else if lead l >= 4 then
                    let
                      val () = bumpBlock sp1
                      fun take (x :: xs : line_rec list, got : line_rec list) =
                            if isBlank (#text x) orelse lead (#text x) >= 4 then
                              take (xs, {rawStart = #rawStart x, rawEnd = #rawEnd x, lineNo = #lineNo x, text = dropSpaces (#text x, 4)} :: got)
                            else (List.rev got, x :: xs)
                        | take ([], got) = (List.rev got, [])
                      val firstLine = {rawStart = #rawStart lr, rawEnd = #rawEnd lr, lineNo = #lineNo lr, text = dropSpaces (l, 4)}
                      val (got0, rest') = take (rest, [firstLine])
                      fun dropTrailBlank (xs : line_rec list) : line_rec list =
                        List.rev (let fun d (y :: ys : line_rec list) = if isBlank (#text y) then d ys else y :: ys | d [] = [] in d (List.rev xs) end)
                      val got = dropTrailBlank got0
                      val sp = spanOfLines (got, sp1)
                      val codeTxt = String.concat (List.map (fn x => #text x ^ "\n") got)
                    in
                      go (rest', false, (RCode {info = "", fenced = false, text = codeTxt, span = sp}, blank) :: acc)
                    end
                  else if MdConfig.mathOf cfg andalso isMathFence l then
                    let
                      val () = bumpBlock sp1
                      fun take ([] : line_rec list, got : line_rec list) = (List.rev got, [])
                        | take (x :: xs, got) =
                            if isMathFence (#text x) then (List.rev got, xs)
                            else take (xs, x :: got)
                      val (got, rest') = take (rest, [])
                      val sp = spanOfLines (lr :: got, sp1)
                      val tex = String.concatWith "\n" (List.map #text got)
                    in
                      go (rest', false, (RMath {tex = tex, span = sp}, blank) :: acc)
                    end
                  else if MdConfig.footnotesOf cfg andalso depth = 0 andalso Option.isSome (parseFootnoteStart l) then
                    let
                      val (lbl, firstRest) = valOf (parseFootnoteStart l)
                      val () = checkDepth (depth + 1, sp1)
                      fun take ([] : line_rec list, got : line_rec list) = (List.rev got, [])
                        | take (x :: xs, got) =
                            if isBlank (#text x) then take (xs, x :: got)
                            else if lead (#text x) >= 4 then
                              take (xs, {rawStart = #rawStart x, rawEnd = #rawEnd x, lineNo = #lineNo x, text = dropSpaces (#text x, 4)} :: got)
                            else (List.rev got, x :: xs)
                      val firstLr = {rawStart = #rawStart lr, rawEnd = #rawEnd lr, lineNo = #lineNo lr, text = firstRest}
                      val (got0, rest') = take (rest, if isBlank firstRest then [] else [firstLr])
                      fun dropTrailBlankFn (xs : line_rec list) : line_rec list =
                        List.rev (let fun d (y :: ys : line_rec list) = if isBlank (#text y) then d ys else y :: ys | d [] = [] in d (List.rev xs) end)
                      val got = dropTrailBlankFn got0
                      val sp = spanOfLines (lr :: got, sp1)
                      val fnBlocks = List.map #1 (parseBlocks (depth + 1) got)
                      val () = footnotesRev := (lbl, fnBlocks, sp) :: !footnotesRev
                      val () = footnoteNames := StringMap.insert (!footnoteNames, lbl, ())
                    in
                      go (rest', false, acc)
                    end
                  else
                    case fence l of
                      SOME (f as (_, _, ind, info)) =>
                        let
                          val () = bumpBlock sp1
                          fun take ([] : line_rec list, got : line_rec list, lastLr : line_rec) = (List.rev got, [], lastLr)
                            | take (x :: xs, got, _) =
                                if closesFence (f, #text x) then (List.rev got, xs, x)
                                else take (xs, {rawStart = #rawStart x, rawEnd = #rawEnd x, lineNo = #lineNo x, text = dropSpaces (#text x, ind)} :: got, x)
                          val (got, rest', lastLr) = take (rest, [], lr)
                          val sp = makeSpan (srcName, #rawStart lr, #lineNo lr, #rawEnd lastLr, #lineNo lastLr)
                          val codeTxt = String.concat (List.map (fn x => #text x ^ "\n") got)
                        in
                          go (rest', false, (RCode {info = MdUnicode.unescape info, fenced = true, text = codeTxt, span = sp}, blank) :: acc)
                        end
                    | NONE =>
                    case atx l of
                      SOME (lvl, txt) =>
                        (bumpBlock sp1;
                         go (rest, false, (RHeading {level = lvl, style = MdConfig.Atx, text = txt, span = sp1}, blank) :: acc))
                    | NONE =>
                    if thematic l then
                      (bumpBlock sp1; go (rest, false, (RRule sp1, blank) :: acc))
                    else if quoteStart l then
                      let
                        val () = bumpBlock sp1
                        val () = checkDepth (depth + 1, sp1)
                        val firstInner = {rawStart = #rawStart lr, rawEnd = #rawEnd lr, lineNo = #lineNo lr, text = quoteRest l}
                        val initPSt = stepParaState (depth + 1, sp1) (PSIdle, #text firstInner)
                        fun take ([] : line_rec list, inner : line_rec list, rawGot : line_rec list, _ : para_state) =
                              (List.rev inner, List.rev rawGot, [])
                          | take (x :: xs, inner, rawGot, pSt) =
                              if quoteStart (#text x) then
                                let
                                  val qText = quoteRest (#text x)
                                  val qLr = {rawStart = #rawStart x, rawEnd = #rawEnd x, lineNo = #lineNo x, text = qText}
                                  val xSp = makeSpan (srcName, #rawStart x, #lineNo x, #rawEnd x, #lineNo x)
                                in
                                  take (xs, qLr :: inner, x :: rawGot, stepParaState (depth + 1, xSp) (pSt, qText))
                                end
                              else if not (isBlank (#text x)) andalso not (interrupts (#text x)) andalso isInPara pSt then
                                let
                                  val lz = lazyLine x
                                  val xSp = makeSpan (srcName, #rawStart x, #lineNo x, #rawEnd x, #lineNo x)
                                in
                                  take (xs, lz :: inner, x :: rawGot, stepParaState (depth + 1, xSp) (pSt, #text lz))
                                end
                              else (List.rev inner, List.rev rawGot, x :: xs)
                        val (inner, rawGot, rest') = take (rest, [firstInner], [lr], initPSt)
                        val sp = spanOfLines (rawGot, sp1)
                        val node =
                          if MdConfig.alertsOf cfg then
                            case inner of
                              h :: tailInner =>
                                (case parseAlertTag (#text h) of
                                   SOME kind => RAlert {kind = kind, blocks = List.map #1 (parseBlocks (depth + 1) tailInner), span = sp}
                                 | NONE => RQuote {blocks = List.map #1 (parseBlocks (depth + 1) inner), span = sp})
                            | [] => RQuote {blocks = [], span = sp}
                          else RQuote {blocks = List.map #1 (parseBlocks (depth + 1) inner), span = sp}
                      in
                        go (rest', false, (node, blank) :: acc)
                      end
                    else
                      case listStart l of
                        SOME first => parseList (depth, lr, first, rest, blank, acc)
                      | NONE =>
                      case htmlStart l of
                        SOME kind =>
                          let
                            val () = bumpBlock sp1
                            fun take ([] : line_rec list, got : line_rec list) = (List.rev got, [])
                              | take (x :: xs, got) =
                                  if kind >= 6 then (if isBlank (#text x) then (List.rev got, x :: xs) else take (xs, x :: got))
                                  else if htmlEnds (kind, #text x) then (List.rev (x :: got), xs)
                                  else take (xs, x :: got)
                            val (got, rest') = if kind < 6 andalso htmlEnds (kind, l) then ([lr], rest) else take (rest, [lr])
                            val sp = spanOfLines (got, sp1)
                          in
                            go (rest', false, (RHtml {html = String.concatWith "\n" (List.map #text got), span = sp}, blank) :: acc)
                          end
                      | NONE =>
                      (* GFM section 4.10 pipe tables *)
                      if MdConfig.tablesOf cfg then
                        case (rest, case rest of x :: _ => delimiterRow (#maxTableCols lim) (#text x) | [] => NONE) of
                          (delimLr :: more, SOME align) =>
                            let val hdrCells = tableCells l in
                              if CharVector.exists (fn c => c = #"|") l andalso List.length hdrCells = List.length align then
                                let
                                  val () = bumpBlock sp1
                                  fun take (x :: xs : line_rec list, got : string list list, rawRows : line_rec list) =
                                        if isBlank (#text x) orelse interrupts (#text x) then (List.rev got, List.rev rawRows, x :: xs)
                                        else take (xs, tableCells (#text x) :: got, x :: rawRows)
                                    | take ([], got, rawRows) = (List.rev got, List.rev rawRows, [])
                                  val (rows, rawRows, rest') = take (more, [], [])
                                  val colCount = List.length align
                                  fun fit r =
                                    let val len = List.length r in
                                      if len >= colCount then List.take (r, colCount)
                                      else r @ List.tabulate (colCount - len, fn _ => "")
                                    end
                                  val sp = spanOfLines (lr :: delimLr :: rawRows, sp1)
                                in
                                  go (rest', false, (RTable {align = align, header = hdrCells, rows = List.map fit rows, span = sp}, blank) :: acc)
                                end
                              else parseParagraph (depth, lr, rest, blank, acc)
                            end
                        | _ => parseParagraph (depth, lr, rest, blank, acc)
                      else parseParagraph (depth, lr, rest, blank, acc)
                end

          and parseParagraph (depth : int, lr : line_rec, rest : line_rec list, blank : bool, acc) =
            let
              val sp1 = makeSpan (srcName, #rawStart lr, #lineNo lr, #rawEnd lr, #lineNo lr)
            in
              (* Opt-in definition list check: single-line term followed immediately by `: def` *)
              if MdConfig.defListsOf cfg then
                case rest of
                  d1 :: _ =>
                    if Option.isSome (isDefLine (#text d1)) then
                      let
                        val () = bumpBlock sp1
                        val () = checkDepth (depth + 1, sp1)
                        fun collectDefs (xs : line_rec list, defsRev, rawAcc : line_rec list) =
                          case xs of
                            x :: more =>
                              (case isDefLine (#text x) of
                                 SOME firstDefTxt =>
                                   let
                                     val firstDefLr : line_rec = {rawStart = #rawStart x, rawEnd = #rawEnd x, lineNo = #lineNo x, text = firstDefTxt}
                                     val defBlocks = List.map #1 (parseBlocks (depth + 1) [firstDefLr])
                                   in
                                     collectDefs (more, defBlocks :: defsRev, x :: rawAcc)
                                   end
                               | NONE => (List.rev defsRev, List.rev rawAcc, xs))
                          | [] => (List.rev defsRev, List.rev rawAcc, [])
                        val (defs, rawUsed, rest') = collectDefs (rest, [], [lr])
                        val sp = spanOfLines (rawUsed, sp1)
                      in
                        go (rest', false, (RDefList {entries = [(trim (#text lr), defs, sp)], span = sp}, blank) :: acc)
                      end
                    else parseRegularParagraph (depth, lr, rest, blank, acc)
                | [] => parseRegularParagraph (depth, lr, rest, blank, acc)
              else parseRegularParagraph (depth, lr, rest, blank, acc)
            end

          and parseRegularParagraph (_ : int, lr : line_rec, rest : line_rec list, blank : bool, acc) =
            let
              fun startsTableAt (x : line_rec, xs : line_rec list) =
                MdConfig.tablesOf cfg
                andalso CharVector.exists (fn c => c = #"|") (#text x)
                andalso (case xs of
                           d :: _ =>
                             (case delimiterRow (#maxTableCols lim) (#text d) of
                                SOME align => List.length (tableCells (#text x)) = List.length align
                              | NONE => false)
                         | [] => false)
              fun take ([] : line_rec list, got : line_rec list) = (List.rev got, [], NONE, NONE)
                | take (x :: xs, got) =
                    if isBlank (#text x) then (List.rev got, x :: xs, NONE, NONE)
                    else
                      case setext (#text x) of
                        SOME k => (List.rev got, xs, SOME k, SOME x)
                      | NONE =>
                          if interrupts (#text x) orelse startsTableAt (x, xs) then
                            (List.rev got, x :: xs, NONE, NONE)
                          else take (xs, x :: got)
              val (got, rest', levelOpt, setextLrOpt) = take (rest, [lr])
              val spLines = case setextLrOpt of SOME sx => got @ [sx] | NONE => got
              val sp = spanOfLines (spLines, makeSpan (srcName, #rawStart lr, #lineNo lr, #rawEnd lr, #lineNo lr))
              val text = takeDefinitions (paragraphText got, sp)
            in
              case levelOpt of
                SOME k =>
                  if text = "" then
                    go (List.drop (rest, List.length got - 1), false, acc)
                  else
                    (bumpBlock sp;
                     go (rest', false, (RHeading {level = k, style = MdConfig.Setext, text = text, span = sp}, blank) :: acc))
              | NONE =>
                  if text = "" then go (rest', false, (RNothing, blank) :: acc)
                  else
                    (bumpBlock sp;
                     go (rest', false, (RPara {text = text, span = sp}, blank) :: acc))
            end

          and parseList (depth : int, firstLr : line_rec, first : {marker : marker, indent : int, rest : string, empty : bool}, rest : line_rec list, blank : bool, acc) =
            let
              val sp0 = makeSpan (srcName, #rawStart firstLr, #lineNo firstLr, #rawEnd firstLr, #lineNo firstLr)
              val () = bumpBlock sp0
              val () = checkDepth (depth + 1, sp0)
              fun takeItem (itemFirstLr : line_rec, {indent, rest = firstLine, empty, ...} : {marker : marker, indent : int, rest : string, empty : bool}, ls : line_rec list) =
                let
                  val initGot : line_rec list =
                    if empty then []
                    else [{rawStart = #rawStart itemFirstLr, rawEnd = #rawEnd itemFirstLr, lineNo = #lineNo itemFirstLr, text = firstLine}]
                  val initPSt =
                    if empty then PSIdle
                    else stepParaState (depth + 1, sp0) (PSIdle, firstLine)
                  fun take ([] : line_rec list, got : line_rec list, rawAcc : line_rec list, _ : para_state) =
                        (List.rev got, List.rev rawAcc, [])
                    | take (x :: xs, got, rawAcc, pSt) =
                        if isBlank (#text x) then
                          if empty andalso List.null got then ([], List.rev rawAcc, x :: xs)
                          else
                            let
                              val bLr = {rawStart = #rawStart x, rawEnd = #rawEnd x, lineNo = #lineNo x, text = ""}
                              val xSp = makeSpan (srcName, #rawStart x, #lineNo x, #rawEnd x, #lineNo x)
                            in
                              take (xs, bLr :: got, x :: rawAcc, stepParaState (depth + 1, xSp) (pSt, ""))
                            end
                        else if lead (#text x) >= indent then
                          let
                            val dTxt = dropSpaces (#text x, indent)
                            val dLr = {rawStart = #rawStart x, rawEnd = #rawEnd x, lineNo = #lineNo x, text = dTxt}
                            val xSp = makeSpan (srcName, #rawStart x, #lineNo x, #rawEnd x, #lineNo x)
                          in
                            take (xs, dLr :: got, x :: rawAcc, stepParaState (depth + 1, xSp) (pSt, dTxt))
                          end
                        else if not (List.null got) andalso not (isBlank (#text (hd got)))
                                andalso isInPara pSt
                                andalso not (interrupts (#text x)) andalso not (Option.isSome (listStart (#text x)))
                        then
                          let
                            val lz = lazyLine x
                            val xSp = makeSpan (srcName, #rawStart x, #lineNo x, #rawEnd x, #lineNo x)
                          in
                            take (xs, lz :: got, x :: rawAcc, stepParaState (depth + 1, xSp) (pSt, #text lz))
                          end
                        else (List.rev got, List.rev rawAcc, x :: xs)
                  val (got, rawUsed, after) = take (ls, initGot, [itemFirstLr], initPSt)
                  fun trailing (xs : line_rec list) =
                    let fun t (y :: ys : line_rec list, k : int) = if isBlank (#text y) then t (ys, k + 1) else (List.rev (y :: ys), k)
                          | t ([], k) = ([], k)
                    in t (List.rev xs, 0) end
                  val (got', blanks) = trailing got
                in
                  (got', rawUsed, after, blanks)
                end

              fun collectItems (curLr : line_rec, curStart, ls : line_rec list, itemsAcc, rawAllAcc : line_rec list, gaps : bool) =
                let
                  val (got, rawUsed, after, blanks) = takeItem (curLr, curStart, ls)
                  val itemSp = spanOfLines (rawUsed, sp0)
                  val itemsAcc' = (got, itemSp) :: itemsAcc
                  val rawAllAcc' = List.revAppend (rawUsed, rawAllAcc)
                  fun skipBlanks (x :: xs : line_rec list, k : int) = if isBlank (#text x) then skipBlanks (xs, k + 1) else (x :: xs, k)
                    | skipBlanks ([], k) = ([], k)
                  val (after', more) = skipBlanks (after, 0)
                  val back = List.tabulate (blanks, fn _ => {rawStart = #rawEnd curLr, rawEnd = #rawEnd curLr, lineNo = #lineNo curLr, text = ""}) @ after
                in
                  case after' of
                    x :: xs =>
                      (case (thematic (#text x), listStart (#text x)) of
                         (false, SOME next) =>
                           if sameKind (#marker next, #marker curStart) then
                             collectItems (x, next, xs, itemsAcc', rawAllAcc', gaps orelse blanks + more > 0)
                           else (List.rev itemsAcc', List.rev rawAllAcc', back, gaps)
                       | _ => (List.rev itemsAcc', List.rev rawAllAcc', back, gaps))
                  | [] => (List.rev itemsAcc', List.rev rawAllAcc', back, gaps)
                end

              val (itemLinesList, rawAll, after, gaps) = collectItems (firstLr, first, rest, [], [], false)
              val parsed = List.map (fn (ils, isp) => (parseBlocks (depth + 1) ils, isp)) itemLinesList
              val inner =
                List.exists (fn (bs, _) =>
                  List.exists (fn (_, b) => b) (case bs of [] => [] | _ :: more => more)) parsed
              val (ordered, startNum) =
                case #marker first of Ordered (_, num) => (true, num) | Bullet _ => (false, 1)
              val listSp = spanOfLines (rawAll, sp0)
              val itemsRaw = List.map (fn (bs, isp) => (List.map #1 bs, isp)) parsed
            in
              go (after, false,
                  (RList {ordered = ordered, start = startNum, tight = not (gaps orelse inner), items = itemsRaw, span = listSp}, blank) :: acc)
            end
        in
          go (ls, false, [])
        end

      val rawBlocks = List.map #1 (parseBlocks 0 allLines)

      (* ---- Pass 2: cook raw blocks with O(n) inline parser & GFM task items ---- *)
      val inlineCount = ref 0
      fun lookupLink label = StringMap.find (!defMap, MdUnicode.normalizeLabel label)
      fun hasFootnote label = Option.isSome (StringMap.find (!footnoteNames, label))

      fun parseInlineWithSpan (sp : MdPos.span) (txt : string) : MdAst.inline list =
        MdInlines.parse {
          cfg = cfg,
          lookupLink = lookupLink,
          hasFootnote = hasFootnote,
          inlineCount = inlineCount,
          maxInlines = #maxInlines lim,
          baseSpan = sp
        } txt

      fun extractTaskPrefix (txt : string) : (bool * string) option =
        if not (MdConfig.taskListsOf cfg) then NONE
        else if String.size txt >= 4 andalso String.sub (txt, 0) = #"[" andalso String.sub (txt, 2) = #"]"
                andalso (String.sub (txt, 3) = #" " orelse String.sub (txt, 3) = #"\t" orelse String.sub (txt, 3) = #"\n") then
          let val m = String.sub (txt, 1) in
            if m = #" " orelse m = #"\t" then SOME (false, String.extract (txt, 4, NONE))
            else if m = #"x" orelse m = #"X" then SOME (true, String.extract (txt, 4, NONE))
            else NONE
          end
        else NONE

      fun cook (r : raw) : MdAst.block option =
        case r of
          RHeading {level, style, text, span} =>
            let val (cleanText, idOpt) = stripHeadingId (MdConfig.headingIdsOf cfg, text) in
              SOME (MdAst.Heading {level = level, id = idOpt, style = style, children = parseInlineWithSpan span cleanText, span = span})
            end
        | RPara {text, span} =>
            SOME (MdAst.Paragraph {children = parseInlineWithSpan span text, span = span})
        | RCode {info, fenced, text, span} =>
            SOME (MdAst.CodeBlock {info = info, fenced = fenced, text = text, span = span})
        | RMath {tex, span} => SOME (MdAst.MathBlock {tex = tex, span = span})
        | RHtml {html, span} => SOME (MdAst.HtmlBlock {html = html, span = span})
        | RQuote {blocks, span} => SOME (MdAst.Quote {blocks = List.mapPartial cook blocks, span = span})
        | RAlert {kind, blocks, span} => SOME (MdAst.Alert {kind = kind, blocks = List.mapPartial cook blocks, span = span})
        | RList {ordered, start, tight, items, span} =>
            let
              fun cookItem (rawBs, isp) : MdAst.list_item =
                case rawBs of
                  RPara {text, span = psp} :: rest =>
                    (case extractTaskPrefix text of
                       SOME (chk, restTxt) =>
                         {checked = SOME chk,
                          blocks = MdAst.Paragraph {children = parseInlineWithSpan psp restTxt, span = psp} :: List.mapPartial cook rest,
                          span = isp}
                     | NONE =>
                         {checked = NONE, blocks = List.mapPartial cook rawBs, span = isp})
                | _ => {checked = NONE, blocks = List.mapPartial cook rawBs, span = isp}
            in
              SOME (MdAst.List {ordered = ordered, start = start, tight = tight, items = List.map cookItem items, span = span})
            end
        | RTable {align, header, rows, span} =>
            SOME (MdAst.Table {
              align = align,
              header = List.map (parseInlineWithSpan span) header,
              rows = List.map (List.map (parseInlineWithSpan span)) rows,
              span = span
            })
        | RDefList {entries, span} =>
            SOME (MdAst.DefList {
              entries = List.map (fn (t, defs, esp) => {
                term = parseInlineWithSpan esp t,
                definitions = List.map (List.mapPartial cook) defs,
                span = esp
              }) entries,
              span = span
            })
        | RRule sp => SOME (MdAst.Rule sp)
        | RNothing => NONE

      val cookedBlocks = List.mapPartial cook rawBlocks
      val cookedFootnotes =
        List.map (fn (lbl, rbs, fsp) => {label = lbl, blocks = List.mapPartial cook rbs, span = fsp}) (List.rev (!footnotesRev))
      val fullSpan = makeSpan (srcName, 0, 1, n, lastLineNo)
    in
      ({
        frontmatter = fmOpt,
        blocks = cookedBlocks,
        linkDefs = List.rev (!defListRev),
        footnotes = cookedFootnotes,
        span = fullSpan
      }, {
        defMap = !defMap,
        footnoteNames = !footnoteNames
      })
    end

  fun parseDocument (cfg : MdConfig.config) (src : string) : MdAst.document =
    #1 (parseDocumentWithDefs (cfg, emptyStreamDefs) src)
end
