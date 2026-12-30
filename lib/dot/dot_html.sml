(* Graphviz HTML-like label AST and iterative depth-capped parser.

   Implements: DOT_HTML *)
structure DotHtml :> DOT_HTML =
struct
  datatype align = AlignLeft | AlignCenter | AlignRight | AlignText
  datatype valign = VAlignTop | VAlignMiddle | VAlignBottom
  datatype scale_mode = ScaleFalse | ScaleTrue | ScaleWidth | ScaleHeight | ScaleBoth

  type font_spec = {
    color : string option,
    face : string option,
    pointSize : real option,
    rawAttrs : (string * string) list
  }

  type table_attrs = {
    align : align option,
    balign : align option,
    bgcolor : string option,
    border : int option,
    cellborder : int option,
    cellpadding : int option,
    cellspacing : int option,
    color : string option,
    columns : string option,
    fixedsize : bool option,
    gradientangle : int option,
    height : int option,
    href : string option,
    id : string option,
    port : string option,
    rows : string option,
    sides : string option,
    style : string option,
    target : string option,
    title : string option,
    tooltip : string option,
    valign : valign option,
    width : int option,
    rawAttrs : (string * string) list
  }

  type td_attrs = {
    align : align option,
    balign : align option,
    bgcolor : string option,
    border : int option,
    cellpadding : int option,
    cellspacing : int option,
    color : string option,
    colspan : int,
    fixedsize : bool option,
    gradientangle : int option,
    height : int option,
    href : string option,
    id : string option,
    port : string option,
    rowspan : int,
    sides : string option,
    style : string option,
    target : string option,
    title : string option,
    tooltip : string option,
    valign : valign option,
    width : int option,
    rawAttrs : (string * string) list
  }

  datatype inline =
      Text of string
    | Br of align option
    | Bold of inline list
    | Italic of inline list
    | Underline of inline list
    | Overline of inline list
    | Strike of inline list
    | Sub of inline list
    | Sup of inline list
    | Font of font_spec * inline list
    | Img of {src : string, scale : scale_mode option, rawAttrs : (string * string) list}

  datatype html_label =
      Inline of inline list
    | Table of table

  and cell_content =
      CellEmpty
    | CellInline of inline list
    | CellTable of table

  and td = Td of {
    attrs : td_attrs,
    content : cell_content
  }

  and tr_item =
      TdCell of td
    | Vr

  and table_row =
      Tr of {attrs : (string * string) list, cells : tr_item list}
    | Hr

  and table = TableNode of {
    attrs : table_attrs,
    rows : table_row list
  }

  (* ---- Entity decoding ---- *)

  fun parseDecDigits (s : string, start : int, stop : int) : int option =
    if start >= stop then NONE
    else
      let
        fun loop (i, acc) =
          if i >= stop then SOME acc
          else
            let val c = String.sub (s, i)
            in
              if Ascii.isDigit c then
                let val d = Char.ord c - Char.ord #"0"
                in
                  if acc > 0x10FFFF then NONE
                  else loop (i + 1, acc * 10 + d)
                end
              else NONE
            end
      in
        loop (start, 0)
      end

  fun parseHexDigits (s : string, start : int, stop : int) : int option =
    if start >= stop then NONE
    else
      let
        fun loop (i, acc) =
          if i >= stop then SOME acc
          else
            case Ascii.hexVal (String.sub (s, i)) of
              SOME d =>
                if acc > 0x10FFFF then NONE
                else loop (i + 1, acc * 16 + d)
            | NONE => NONE
      in
        loop (start, 0)
      end

  fun decodeEntities (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new n

      fun loop i =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (s, i)
          in
            if c = #"&" then
              let
                fun scanSemi (j, count) =
                  if j >= n orelse count > 64 then NONE
                  else if String.sub (s, j) = #";" then SOME j
                  else scanSemi (j + 1, count + 1)
              in
                case scanSemi (i + 1, 0) of
                  NONE =>
                    DotError.fail (DotError.HtmlError, "unterminated HTML character reference")
                | SOME semi =>
                    if semi = i + 1 then
                      DotError.fail (DotError.HtmlError, "empty HTML character reference")
                    else if String.sub (s, i + 1) = #"#" then
                      let
                        val cpOpt =
                          if i + 2 < semi andalso (String.sub (s, i + 2) = #"x" orelse String.sub (s, i + 2) = #"X") then
                            parseHexDigits (s, i + 3, semi)
                          else
                            parseDecDigits (s, i + 2, semi)
                      in
                        case cpOpt of
                          SOME cp =>
                            if cp > 0 andalso Utf8.isScalar cp then
                              (CharBuf.pushString (buf, Utf8.encode cp); loop (semi + 1))
                            else
                              DotError.fail (DotError.HtmlError, "invalid numeric character reference")
                        | NONE =>
                            DotError.fail (DotError.HtmlError, "malformed numeric character reference")
                      end
                    else
                      let
                        val name = String.substring (s, i + 1, semi - (i + 1))
                      in
                        case Entities.lookup name of
                          SOME rep => (CharBuf.pushString (buf, rep); loop (semi + 1))
                        | NONE =>
                            DotError.fail (DotError.HtmlError, "unknown HTML entity '&" ^ name ^ ";'")
                      end
              end
            else
              (CharBuf.pushChar (buf, c); loop (i + 1))
          end
    in
      loop 0
    end

  (* ---- Attribute parsing ---- *)

  fun parseStrictInt (s : string) : int option =
    let
      val t = Ascii.trim s
      val len = String.size t
      fun allDigits i =
        i < len andalso
        let fun go j = j >= len orelse (Ascii.isDigit (String.sub (t, j)) andalso go (j + 1))
        in go i end
      val valid =
        if len = 0 then false
        else
          let val c0 = String.sub (t, 0)
          in if c0 = #"-" orelse c0 = #"+" then allDigits 1 else allDigits 0 end
    in
      if not valid then NONE
      else (Int.fromString t handle Overflow => NONE)
    end

  fun parseStrictReal (s : string) : real option =
    let
      val t = Ascii.trim s
      val len = String.size t
      fun scanDigits i =
        if i < len andalso Ascii.isDigit (String.sub (t, i)) then scanDigits (i + 1) else i
      val valid =
        if len = 0 then false
        else
          let
            val i0 = if String.sub (t, 0) = #"-" orelse String.sub (t, 0) = #"+" then 1 else 0
            val i1 = scanDigits i0
            val hasInt = i1 > i0
            val (i2, hasFrac) =
              if i1 < len andalso String.sub (t, i1) = #"." then
                let val j = scanDigits (i1 + 1) in (j, j > i1 + 1) end
              else (i1, false)
          in
            if not (hasInt orelse hasFrac) then false
            else if i2 = len then true
            else if String.sub (t, i2) = #"e" orelse String.sub (t, i2) = #"E" then
              let
                val i3 =
                  if i2 + 1 < len andalso (String.sub (t, i2 + 1) = #"-" orelse String.sub (t, i2 + 1) = #"+")
                  then i2 + 2 else i2 + 1
                val i4 = scanDigits i3
              in i4 > i3 andalso i4 = len end
            else false
          end
    in
      if not valid then NONE
      else
        case (Real.fromString t handle Overflow => NONE) of
          SOME v => if Real.isFinite v then SOME v else NONE
        | NONE => NONE
    end

  fun fmtInt (n : int) : string =
    String.translate (fn #"~" => "-" | c => String.str c) (Int.toString n)

  fun fmtReal (x : real) : string =
    String.translate (fn #"~" => "-" | c => String.str c) (Real.toString x)

  fun parseAlign s =
    case Ascii.toLower (Ascii.trim s) of
      "left" => SOME AlignLeft
    | "center" => SOME AlignCenter
    | "right" => SOME AlignRight
    | "text" => SOME AlignText
    | _ => DotError.fail (DotError.HtmlError, "invalid ALIGN attribute '" ^ s ^ "'")

  fun parseBalign s =
    case Ascii.toLower (Ascii.trim s) of
      "left" => SOME AlignLeft
    | "center" => SOME AlignCenter
    | "right" => SOME AlignRight
    | _ => DotError.fail (DotError.HtmlError, "invalid BALIGN attribute '" ^ s ^ "'")

  fun parseValign s =
    case Ascii.toLower (Ascii.trim s) of
      "top" => SOME VAlignTop
    | "middle" => SOME VAlignMiddle
    | "bottom" => SOME VAlignBottom
    | _ => DotError.fail (DotError.HtmlError, "invalid VALIGN attribute '" ^ s ^ "'")

  fun parseScale s =
    case Ascii.toLower (Ascii.trim s) of
      "false" => SOME ScaleFalse
    | "true" => SOME ScaleTrue
    | "width" => SOME ScaleWidth
    | "height" => SOME ScaleHeight
    | "both" => SOME ScaleBoth
    | _ => DotError.fail (DotError.HtmlError, "invalid SCALE attribute '" ^ s ^ "'")

  fun parseBool s =
    case Ascii.toLower (Ascii.trim s) of
      "true" => SOME true
    | "false" => SOME false
    | _ => DotError.fail (DotError.HtmlError, "invalid boolean attribute '" ^ s ^ "'")

  fun parseIntAttr (name, s) =
    case parseStrictInt s of
      SOME v => v
    | NONE => DotError.fail (DotError.HtmlError, "invalid integer for " ^ name ^ ": '" ^ s ^ "'")

  fun parseRealAttr (name, s) =
    case parseStrictReal s of
      SOME v => v
    | NONE => DotError.fail (DotError.HtmlError, "invalid number for " ^ name ^ ": '" ^ s ^ "'")

  fun findAttr (key : string, attrs : (string * string) list) : string option =
    let
      val kLower = Ascii.toLower key
      fun go [] = NONE
        | go ((k, v) :: rest) = if Ascii.toLower k = kLower then SOME v else go rest
    in
      go attrs
    end

  val emptyTableAttrs : table_attrs = {
    align = NONE, balign = NONE, bgcolor = NONE, border = NONE,
    cellborder = NONE, cellpadding = NONE, cellspacing = NONE,
    color = NONE, columns = NONE, fixedsize = NONE, gradientangle = NONE,
    height = NONE, href = NONE, id = NONE, port = NONE, rows = NONE,
    sides = NONE, style = NONE, target = NONE, title = NONE, tooltip = NONE,
    valign = NONE, width = NONE, rawAttrs = []
  }

  fun buildTableAttrs ([] : (string * string) list) : table_attrs = emptyTableAttrs
    | buildTableAttrs attrs =
    {
      align = Option.mapPartial parseAlign (findAttr ("align", attrs)),
      balign = Option.mapPartial parseBalign (findAttr ("balign", attrs)),
      bgcolor = findAttr ("bgcolor", attrs),
      border = Option.map (fn v => parseIntAttr ("BORDER", v)) (findAttr ("border", attrs)),
      cellborder = Option.map (fn v => parseIntAttr ("CELLBORDER", v)) (findAttr ("cellborder", attrs)),
      cellpadding = Option.map (fn v => parseIntAttr ("CELLPADDING", v)) (findAttr ("cellpadding", attrs)),
      cellspacing = Option.map (fn v => parseIntAttr ("CELLSPACING", v)) (findAttr ("cellspacing", attrs)),
      color = findAttr ("color", attrs),
      columns = findAttr ("columns", attrs),
      fixedsize = Option.mapPartial parseBool (findAttr ("fixedsize", attrs)),
      gradientangle = Option.map (fn v => parseIntAttr ("GRADIENTANGLE", v)) (findAttr ("gradientangle", attrs)),
      height = Option.map (fn v => parseIntAttr ("HEIGHT", v)) (findAttr ("height", attrs)),
      href = findAttr ("href", attrs),
      id = findAttr ("id", attrs),
      port = findAttr ("port", attrs),
      rows = findAttr ("rows", attrs),
      sides = findAttr ("sides", attrs),
      style = findAttr ("style", attrs),
      target = findAttr ("target", attrs),
      title = findAttr ("title", attrs),
      tooltip = findAttr ("tooltip", attrs),
      valign = Option.mapPartial parseValign (findAttr ("valign", attrs)),
      width = Option.map (fn v => parseIntAttr ("WIDTH", v)) (findAttr ("width", attrs)),
      rawAttrs = attrs
    }

  val emptyTdAttrs : td_attrs = {
    align = NONE, balign = NONE, bgcolor = NONE, border = NONE,
    cellpadding = NONE, cellspacing = NONE, color = NONE, colspan = 1,
    fixedsize = NONE, gradientangle = NONE, height = NONE, href = NONE,
    id = NONE, port = NONE, rowspan = 1, sides = NONE, style = NONE,
    target = NONE, title = NONE, tooltip = NONE, valign = NONE,
    width = NONE, rawAttrs = []
  }

  fun buildTdAttrs ([] : (string * string) list) : td_attrs = emptyTdAttrs
    | buildTdAttrs attrs =
    let
      val colspan =
        case findAttr ("colspan", attrs) of
          NONE => 1
        | SOME v =>
            let val c = parseIntAttr ("COLSPAN", v)
            in if c < 1 then DotError.fail (DotError.HtmlError, "COLSPAN must be >= 1") else c end
      val rowspan =
        case findAttr ("rowspan", attrs) of
          NONE => 1
        | SOME v =>
            let val r = parseIntAttr ("ROWSPAN", v)
            in if r < 1 then DotError.fail (DotError.HtmlError, "ROWSPAN must be >= 1") else r end
    in
      {
        align = Option.mapPartial parseAlign (findAttr ("align", attrs)),
        balign = Option.mapPartial parseBalign (findAttr ("balign", attrs)),
        bgcolor = findAttr ("bgcolor", attrs),
        border = Option.map (fn v => parseIntAttr ("BORDER", v)) (findAttr ("border", attrs)),
        cellpadding = Option.map (fn v => parseIntAttr ("CELLPADDING", v)) (findAttr ("cellpadding", attrs)),
        cellspacing = Option.map (fn v => parseIntAttr ("CELLSPACING", v)) (findAttr ("cellspacing", attrs)),
        color = findAttr ("color", attrs),
        colspan = colspan,
        fixedsize = Option.mapPartial parseBool (findAttr ("fixedsize", attrs)),
        gradientangle = Option.map (fn v => parseIntAttr ("GRADIENTANGLE", v)) (findAttr ("gradientangle", attrs)),
        height = Option.map (fn v => parseIntAttr ("HEIGHT", v)) (findAttr ("height", attrs)),
        href = findAttr ("href", attrs),
        id = findAttr ("id", attrs),
        port = findAttr ("port", attrs),
        rowspan = rowspan,
        sides = findAttr ("sides", attrs),
        style = findAttr ("style", attrs),
        target = findAttr ("target", attrs),
        title = findAttr ("title", attrs),
        tooltip = findAttr ("tooltip", attrs),
        valign = Option.mapPartial parseValign (findAttr ("valign", attrs)),
        width = Option.map (fn v => parseIntAttr ("WIDTH", v)) (findAttr ("width", attrs)),
        rawAttrs = attrs
      }
    end

  fun buildFontSpec (attrs : (string * string) list) : font_spec =
    {
      color = findAttr ("color", attrs),
      face = findAttr ("face", attrs),
      pointSize = Option.map (fn v => parseRealAttr ("POINT-SIZE", v)) (findAttr ("point-size", attrs)),
      rawAttrs = attrs
    }

  (* ---- Streaming tag scanner & iterative explicit-stack parser ---- *)

  datatype xml_tok =
      TokText of string
    | TokStart of string * (string * string) list * bool (* name, attrs, selfClosing *)
    | TokEnd of string

  datatype inline_kind =
      KBold | KItalic | KUnderline | KOverline | KStrike | KSub | KSup | KFont of font_spec

  datatype frame =
      FTable of table_attrs * table_row list
    | FTr of (string * string) list * tr_item list
    | FTd of td_attrs * cell_content option * inline list
    | FInline of inline_kind * inline list

  fun wrapInline (k : inline_kind, children : inline list) : inline =
    case k of
      KBold => Bold children
    | KItalic => Italic children
    | KUnderline => Underline children
    | KOverline => Overline children
    | KStrike => Strike children
    | KSub => Sub children
    | KSup => Sup children
    | KFont spec => Font (spec, children)

  fun inlineKindName k =
    case k of
      KBold => "B"
    | KItalic => "I"
    | KUnderline => "U"
    | KOverline => "O"
    | KStrike => "S"
    | KSub => "SUB"
    | KSup => "SUP"
    | KFont _ => "FONT"

  fun isAllWhitespace s =
    let
      val n = String.size s
      fun go i = i >= n orelse (Ascii.isSpace (String.sub (s, i)) andalso go (i + 1))
    in go 0 end

  datatype root_state =
      RootNone
    | RootInline of inline list
    | RootTable of table

  fun parseWithLimits (lim : DotLimits.limits) (src : string) : html_label =
    let
      val () = DotLimits.validate lim
      val n = String.size src
      val () = DotLimits.checkAttrBytes (lim, n)
      fun sub i = String.sub (src, i)

      fun skipWs i =
        if i < n andalso Ascii.isSpace (sub i) then skipWs (i + 1) else i

      fun isNameChar c =
        Ascii.isAlphaNum c orelse c = #"_" orelse c = #"-" orelse c = #":"

      fun scanName i =
        let
          fun go j = if j < n andalso isNameChar (sub j) then go (j + 1) else j
          val j = go i
        in
          if j = i then DotError.fail (DotError.HtmlError, "expected tag or attribute name")
          else (String.substring (src, i, j - i), j)
        end

      fun scanAttrVal i =
        if i >= n then DotError.fail (DotError.HtmlError, "expected attribute value")
        else
          let val q = sub i
          in
            if q = #"\"" orelse q = #"'" then
              let
                fun go j =
                  if j >= n then DotError.fail (DotError.HtmlError, "unterminated HTML attribute value")
                  else if sub j = q then
                    (decodeEntities (String.substring (src, i + 1, j - (i + 1))), j + 1)
                  else go (j + 1)
              in
                go (i + 1)
              end
            else
              DotError.fail (DotError.HtmlError, "HTML attribute value must be quoted")
          end

      fun scanAttrs (i, acc) =
        let val i1 = skipWs i
        in
          if i1 >= n then
            DotError.fail (DotError.HtmlError, "unterminated HTML tag")
          else if sub i1 = #">" then
            (List.rev acc, false, i1 + 1)
          else if sub i1 = #"/" andalso i1 + 1 < n andalso sub (i1 + 1) = #">" then
            (List.rev acc, true, i1 + 2)
          else
            let
              val (k, i2) = scanName i1
              val i3 = skipWs i2
              val () =
                if i3 >= n orelse sub i3 <> #"=" then
                  DotError.fail (DotError.HtmlError, "expected '=' after attribute '" ^ k ^ "'")
                else ()
              val i4 = skipWs (i3 + 1)
              val (v, i5) = scanAttrVal i4
            in
              scanAttrs (i5, (k, v) :: acc)
            end
        end

      fun skipComment i =
        if i + 2 < n andalso sub i = #"-" andalso sub (i + 1) = #"-" andalso sub (i + 2) = #">" then
          i + 3
        else if i >= n then
          DotError.fail (DotError.HtmlError, "unterminated HTML comment")
        else skipComment (i + 1)

      fun scanText (i, j) =
        if j >= n orelse sub j = #"<" then
          (decodeEntities (String.substring (src, i, j - i)), j)
        else scanText (i, j + 1)

      fun nextTok i =
        if i >= n then NONE
        else if sub i = #"<" then
          if i + 3 < n andalso sub (i + 1) = #"!" andalso sub (i + 2) = #"-" andalso sub (i + 3) = #"-" then
            nextTok (skipComment (i + 4))
          else if i + 1 < n andalso sub (i + 1) = #"/" then
            let
              val (nm, i1) = scanName (skipWs (i + 2))
              val i2 = skipWs i1
            in
              if i2 < n andalso sub i2 = #">" then
                SOME (TokEnd (Ascii.toUpper nm), i2 + 1)
              else
                DotError.fail (DotError.HtmlError, "expected '>' after closing tag </" ^ nm)
            end
          else
            let
              val (nm, i1) = scanName (i + 1)
              val (attrs, selfClose, i2) = scanAttrs (i1, [])
            in
              SOME (TokStart (Ascii.toUpper nm, attrs, selfClose), i2)
            end
        else
          let val (txt, i1) = scanText (i, i)
          in SOME (TokText txt, i1) end

      val cellCount = ref 0

      fun checkDepth stack =
        DotLimits.checkHtmlDepth (lim, List.length stack)

      fun pushCell () =
        (cellCount := !cellCount + 1;
         DotLimits.checkTableCells (lim, !cellCount))

      fun isVoidTag "BR" = true
        | isVoidTag "HR" = true
        | isVoidTag "VR" = true
        | isVoidTag "IMG" = true
        | isVoidTag _ = false

      fun asInlineKind (name, attrs) =
        case name of
          "B" => SOME KBold
        | "I" => SOME KItalic
        | "U" => SOME KUnderline
        | "O" => SOME KOverline
        | "S" => SOME KStrike
        | "SUB" => SOME KSub
        | "SUP" => SOME KSup
        | "FONT" => SOME (KFont (buildFontSpec attrs))
        | _ => NONE

      fun consumeOptionalVoidEnd (name, selfClose, pos) =
        if selfClose then pos
        else
          case nextTok pos of
            SOME (TokEnd endNm, pos') => if endNm = name then pos' else pos
          | _ => pos

      (* Top-level streaming parser *)
      fun step (pos, stack, rootRes : root_state) =
        case nextTok pos of
          NONE =>
            (case stack of
               [] =>
                 (case rootRes of
                    RootNone => Inline []
                  | RootInline revXs => Inline (List.rev revXs)
                  | RootTable tb => Table tb)
             | _ => DotError.fail (DotError.HtmlError, "unclosed HTML element"))
        | SOME (tok, rest) =>
            case tok of
              TokText txt =>
                (case stack of
                   [] =>
                     (case rootRes of
                        RootNone =>
                          if isAllWhitespace txt then step (rest, [], RootNone)
                          else step (rest, [], RootInline [Text txt])
                      | RootInline revXs =>
                          step (rest, [], RootInline (Text txt :: revXs))
                      | RootTable _ =>
                          if isAllWhitespace txt then step (rest, [], rootRes)
                          else DotError.fail (DotError.HtmlError, "unexpected text after <TABLE>"))
                 | FInline (k, revAcc) :: up =>
                     step (rest, FInline (k, Text txt :: revAcc) :: up, rootRes)
                 | FTd (tda, NONE, revAcc) :: up =>
                     step (rest, FTd (tda, NONE, Text txt :: revAcc) :: up, rootRes)
                 | FTd (tda, SOME (CellTable tb), []) :: up =>
                     if isAllWhitespace txt then step (rest, stack, rootRes)
                     else DotError.fail (DotError.HtmlError, "unexpected text after <TABLE> in <TD>")
                 | FTd _ :: _ =>
                     DotError.fail (DotError.HtmlError, "unexpected text in <TD>")
                 | FTable _ :: _ =>
                     if isAllWhitespace txt then step (rest, stack, rootRes)
                     else DotError.fail (DotError.HtmlError, "unexpected text inside <TABLE>")
                 | FTr _ :: _ =>
                     if isAllWhitespace txt then step (rest, stack, rootRes)
                     else DotError.fail (DotError.HtmlError, "unexpected text inside <TR>"))
            | TokStart (name, attrs, selfClose) =>
                if isVoidTag name then
                  let val rest' = consumeOptionalVoidEnd (name, selfClose, rest)
                  in
                    case name of
                      "HR" =>
                        (case stack of
                           FTable (ta, revRows) :: up =>
                             step (rest', FTable (ta, Hr :: revRows) :: up, rootRes)
                         | _ => DotError.fail (DotError.HtmlError, "<HR/> only allowed inside <TABLE>"))
                    | "VR" =>
                        (case stack of
                           FTr (tra, revCells) :: up =>
                             step (rest', FTr (tra, Vr :: revCells) :: up, rootRes)
                         | _ => DotError.fail (DotError.HtmlError, "<VR/> only allowed inside <TR>"))
                    | "BR" =>
                        let
                          val al = Option.mapPartial parseBalign (findAttr ("align", attrs))
                          val node = Br al
                        in
                          case stack of
                            [] =>
                              (case rootRes of
                                 RootNone => step (rest', [], RootInline [node])
                               | RootInline revXs => step (rest', [], RootInline (node :: revXs))
                               | RootTable _ => DotError.fail (DotError.HtmlError, "<BR/> after <TABLE>"))
                          | FInline (k, revAcc) :: up =>
                              step (rest', FInline (k, node :: revAcc) :: up, rootRes)
                          | FTd (tda, NONE, revAcc) :: up =>
                              step (rest', FTd (tda, NONE, node :: revAcc) :: up, rootRes)
                          | _ => DotError.fail (DotError.HtmlError, "<BR/> not allowed here")
                        end
                    | "IMG" =>
                        let
                          val srcVal =
                            case findAttr ("src", attrs) of
                              SOME s => s
                            | NONE => DotError.fail (DotError.HtmlError, "<IMG/> requires SRC attribute")
                          val sc = Option.mapPartial parseScale (findAttr ("scale", attrs))
                          val node = Img {src = srcVal, scale = sc, rawAttrs = attrs}
                        in
                          case stack of
                            FTd (tda, NONE, revAcc) :: up =>
                              step (rest', FTd (tda, NONE, node :: revAcc) :: up, rootRes)
                          | FInline (k, revAcc) :: up =>
                              step (rest', FInline (k, node :: revAcc) :: up, rootRes)
                          | [] =>
                              (case rootRes of
                                 RootNone => step (rest', [], RootInline [node])
                               | RootInline revXs => step (rest', [], RootInline (node :: revXs))
                               | RootTable _ => DotError.fail (DotError.HtmlError, "<IMG/> after <TABLE>"))
                          | _ => DotError.fail (DotError.HtmlError, "<IMG/> not allowed here")
                        end
                    | _ => DotError.fail (DotError.HtmlError, "unknown void tag <" ^ name ^ ">")
                  end
                else if selfClose then
                  DotError.fail (DotError.HtmlError, "non-void tag <" ^ name ^ "/> cannot be self-closing")
                else if name = "TABLE" then
                  let
                    val ta = buildTableAttrs attrs
                    val newStack = FTable (ta, []) :: stack
                    val () = checkDepth newStack
                  in
                    case stack of
                      [] =>
                        (case rootRes of
                           RootNone => step (rest, newStack, rootRes)
                         | _ => DotError.fail (DotError.HtmlError, "unexpected <TABLE> after content"))
                    | FTd (_, NONE, revAcc) :: _ =>
                        if List.all (fn Text t => isAllWhitespace t | _ => false) revAcc then
                          step (rest, newStack, rootRes)
                        else
                          DotError.fail (DotError.HtmlError, "cannot mix inline text and <TABLE> inside <TD>")
                    | _ => DotError.fail (DotError.HtmlError, "<TABLE> only allowed at top level or inside <TD>")
                  end
                else if name = "TR" then
                  let
                    val newStack = FTr (attrs, []) :: stack
                    val () = checkDepth newStack
                  in
                    case stack of
                      FTable _ :: _ => step (rest, newStack, rootRes)
                    | _ => DotError.fail (DotError.HtmlError, "<TR> only allowed inside <TABLE>")
                  end
                else if name = "TD" then
                  let
                    val () = pushCell ()
                    val tda = buildTdAttrs attrs
                    val newStack = FTd (tda, NONE, []) :: stack
                    val () = checkDepth newStack
                  in
                    case stack of
                      FTr _ :: _ => step (rest, newStack, rootRes)
                    | _ => DotError.fail (DotError.HtmlError, "<TD> only allowed inside <TR>")
                  end
                else
                  (case asInlineKind (name, attrs) of
                     SOME k =>
                       let
                         val newStack = FInline (k, []) :: stack
                         val () = checkDepth newStack
                       in
                         case stack of
                           [] =>
                             (case rootRes of
                                RootTable _ => DotError.fail (DotError.HtmlError, "inline tag after <TABLE>")
                              | _ => step (rest, newStack, rootRes))
                         | FInline _ :: _ => step (rest, newStack, rootRes)
                         | FTd (_, NONE, _) :: _ => step (rest, newStack, rootRes)
                         | _ => DotError.fail (DotError.HtmlError, "inline tag <" ^ name ^ "> not allowed here")
                       end
                   | NONE =>
                       DotError.fail (DotError.HtmlError, "unsupported HTML tag <" ^ name ^ ">"))
            | TokEnd name =>
                (case stack of
                   [] => DotError.fail (DotError.HtmlError, "unexpected closing tag </" ^ name ^ ">")
                 | FTable (ta, revRows) :: up =>
                     if name <> "TABLE" then
                       DotError.fail (DotError.HtmlError, "expected </TABLE> but saw </" ^ name ^ ">")
                     else
                       let val tbl = TableNode {attrs = ta, rows = List.rev revRows}
                       in
                         case up of
                           [] => step (rest, [], RootTable tbl)
                         | FTd (tda, NONE, _) :: up2 =>
                             step (rest, FTd (tda, SOME (CellTable tbl), []) :: up2, rootRes)
                         | _ => DotError.fail (DotError.HtmlError, "internal stack error closing </TABLE>")
                       end
                 | FTr (tra, revCells) :: up =>
                     if name <> "TR" then
                       DotError.fail (DotError.HtmlError, "expected </TR> but saw </" ^ name ^ ">")
                     else
                       let val trNode = Tr {attrs = tra, cells = List.rev revCells}
                       in
                         case up of
                           FTable (ta, revRows) :: up2 =>
                             step (rest, FTable (ta, trNode :: revRows) :: up2, rootRes)
                         | _ => DotError.fail (DotError.HtmlError, "internal stack error closing </TR>")
                       end
                 | FTd (tda, subTblOpt, revInlines) :: up =>
                     if name <> "TD" then
                       DotError.fail (DotError.HtmlError, "expected </TD> but saw </" ^ name ^ ">")
                     else
                       let
                         val content =
                           case subTblOpt of
                             SOME c => c
                           | NONE =>
                               if List.null revInlines then CellEmpty
                               else CellInline (List.rev revInlines)
                         val tdNode = Td {attrs = tda, content = content}
                       in
                         case up of
                           FTr (tra, revCells) :: up2 =>
                             step (rest, FTr (tra, TdCell tdNode :: revCells) :: up2, rootRes)
                         | _ => DotError.fail (DotError.HtmlError, "internal stack error closing </TD>")
                       end
                 | FInline (k, revInlines) :: up =>
                     if name <> inlineKindName k then
                       DotError.fail (DotError.HtmlError,
                         "expected </" ^ inlineKindName k ^ "> but saw </" ^ name ^ ">")
                     else
                       let val node = wrapInline (k, List.rev revInlines)
                       in
                         case up of
                           [] =>
                             (case rootRes of
                                RootNone => step (rest, [], RootInline [node])
                              | RootInline revXs => step (rest, [], RootInline (node :: revXs))
                              | RootTable _ => DotError.fail (DotError.HtmlError, "unexpected inline end"))
                         | FInline (k2, acc2) :: up2 =>
                             step (rest, FInline (k2, node :: acc2) :: up2, rootRes)
                         | FTd (tda, NONE, acc2) :: up2 =>
                             step (rest, FTd (tda, NONE, node :: acc2) :: up2, rootRes)
                         | _ => DotError.fail (DotError.HtmlError, "internal stack error closing inline tag")
                       end)
    in
      step (0, [], RootNone)
    end

  fun parse s = parseWithLimits DotLimits.defaultLimits s

  (* ---- Iterative serialization ---- *)

  fun escapeXmlText (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new n
      fun go i =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (s, i)
          in
            case c of
              #"&" => CharBuf.pushString (buf, "&amp;")
            | #"<" => CharBuf.pushString (buf, "&lt;")
            | #">" => CharBuf.pushString (buf, "&gt;")
            | #"\"" => CharBuf.pushString (buf, "&quot;")
            | _ => CharBuf.pushChar (buf, c);
            go (i + 1)
          end
    in
      go 0
    end

  fun alignToStr AlignLeft = "LEFT"
    | alignToStr AlignCenter = "CENTER"
    | alignToStr AlignRight = "RIGHT"
    | alignToStr AlignText = "TEXT"

  fun valignToStr VAlignTop = "TOP"
    | valignToStr VAlignMiddle = "MIDDLE"
    | valignToStr VAlignBottom = "BOTTOM"

  fun scaleToStr ScaleFalse = "FALSE"
    | scaleToStr ScaleTrue = "TRUE"
    | scaleToStr ScaleWidth = "WIDTH"
    | scaleToStr ScaleHeight = "HEIGHT"
    | scaleToStr ScaleBoth = "BOTH"

  fun addRawAttrs (buf, raw : (string * string) list) =
    List.app (fn (k, v) =>
      (CharBuf.pushChar (buf, #" ");
       CharBuf.pushString (buf, Ascii.toUpper k);
       CharBuf.pushString (buf, "=\"");
       CharBuf.pushString (buf, escapeXmlText v);
       CharBuf.pushChar (buf, #"\""))) raw

  fun formatTableAttrs (buf, ta : table_attrs) =
    if not (List.null (#rawAttrs ta)) then addRawAttrs (buf, #rawAttrs ta)
    else
      let
        fun opt (k, SOME v) =
              (CharBuf.pushChar (buf, #" "); CharBuf.pushString (buf, k);
               CharBuf.pushString (buf, "=\""); CharBuf.pushString (buf, escapeXmlText v);
               CharBuf.pushChar (buf, #"\""))
          | opt (_, NONE) = ()
        fun optInt (k, SOME v) = opt (k, SOME (fmtInt v))
          | optInt (_, NONE) = ()
        fun optBool (k, SOME b) = opt (k, SOME (if b then "TRUE" else "FALSE"))
          | optBool (_, NONE) = ()
      in
        opt ("ALIGN", Option.map alignToStr (#align ta));
        opt ("BALIGN", Option.map alignToStr (#balign ta));
        opt ("BGCOLOR", #bgcolor ta);
        optInt ("BORDER", #border ta);
        optInt ("CELLBORDER", #cellborder ta);
        optInt ("CELLPADDING", #cellpadding ta);
        optInt ("CELLSPACING", #cellspacing ta);
        opt ("COLOR", #color ta);
        opt ("COLUMNS", #columns ta);
        optBool ("FIXEDSIZE", #fixedsize ta);
        optInt ("GRADIENTANGLE", #gradientangle ta);
        optInt ("HEIGHT", #height ta);
        opt ("HREF", #href ta);
        opt ("ID", #id ta);
        opt ("PORT", #port ta);
        opt ("ROWS", #rows ta);
        opt ("SIDES", #sides ta);
        opt ("STYLE", #style ta);
        opt ("TARGET", #target ta);
        opt ("TITLE", #title ta);
        opt ("TOOLTIP", #tooltip ta);
        opt ("VALIGN", Option.map valignToStr (#valign ta));
        optInt ("WIDTH", #width ta)
      end

  fun formatTdAttrs (buf, tda : td_attrs) =
    if not (List.null (#rawAttrs tda)) then addRawAttrs (buf, #rawAttrs tda)
    else
      let
        fun opt (k, SOME v) =
              (CharBuf.pushChar (buf, #" "); CharBuf.pushString (buf, k);
               CharBuf.pushString (buf, "=\""); CharBuf.pushString (buf, escapeXmlText v);
               CharBuf.pushChar (buf, #"\""))
          | opt (_, NONE) = ()
        fun optInt (k, SOME v) = opt (k, SOME (fmtInt v))
          | optInt (_, NONE) = ()
        fun optBool (k, SOME b) = opt (k, SOME (if b then "TRUE" else "FALSE"))
          | optBool (_, NONE) = ()
      in
        opt ("ALIGN", Option.map alignToStr (#align tda));
        opt ("BALIGN", Option.map alignToStr (#balign tda));
        opt ("BGCOLOR", #bgcolor tda);
        optInt ("BORDER", #border tda);
        optInt ("CELLPADDING", #cellpadding tda);
        optInt ("CELLSPACING", #cellspacing tda);
        opt ("COLOR", #color tda);
        if #colspan tda > 1 then optInt ("COLSPAN", SOME (#colspan tda)) else ();
        optBool ("FIXEDSIZE", #fixedsize tda);
        optInt ("GRADIENTANGLE", #gradientangle tda);
        optInt ("HEIGHT", #height tda);
        opt ("HREF", #href tda);
        opt ("ID", #id tda);
        opt ("PORT", #port tda);
        if #rowspan tda > 1 then optInt ("ROWSPAN", SOME (#rowspan tda)) else ();
        opt ("SIDES", #sides tda);
        opt ("STYLE", #style tda);
        opt ("TARGET", #target tda);
        opt ("TITLE", #title tda);
        opt ("TOOLTIP", #tooltip tda);
        opt ("VALIGN", Option.map valignToStr (#valign tda));
        optInt ("WIDTH", #width tda)
      end

  fun formatFontAttrs (buf, fs : font_spec) =
    if not (List.null (#rawAttrs fs)) then addRawAttrs (buf, #rawAttrs fs)
    else
      (case #color fs of
         SOME c => (CharBuf.pushString (buf, " COLOR=\""); CharBuf.pushString (buf, escapeXmlText c); CharBuf.pushChar (buf, #"\""))
       | NONE => ();
       case #face fs of
         SOME f => (CharBuf.pushString (buf, " FACE=\""); CharBuf.pushString (buf, escapeXmlText f); CharBuf.pushChar (buf, #"\""))
       | NONE => ();
       case #pointSize fs of
         SOME p => (CharBuf.pushString (buf, " POINT-SIZE=\""); CharBuf.pushString (buf, fmtReal p); CharBuf.pushChar (buf, #"\""))
       | NONE => ())

  datatype emit_work =
      WStr of string
    | WInlines of inline list
    | WTable of table
    | WRow of table_row
    | WTrItem of tr_item

  fun toString (lbl : html_label) : string =
    let
      val buf = CharBuf.new 128
      val init =
        case lbl of
          Inline xs => [WInlines xs]
        | Table tb => [WTable tb]

      fun loop [] = CharBuf.toString buf
        | loop (w :: rest) =
            case w of
              WStr s => (CharBuf.pushString (buf, s); loop rest)
            | WInlines [] => loop rest
            | WInlines (x :: xs) =>
                (case x of
                   Text s => (CharBuf.pushString (buf, escapeXmlText s); loop (WInlines xs :: rest))
                 | Br NONE => (CharBuf.pushString (buf, "<BR/>"); loop (WInlines xs :: rest))
                 | Br (SOME al) =>
                     (CharBuf.pushString (buf, "<BR ALIGN=\"");
                      CharBuf.pushString (buf, alignToStr al);
                      CharBuf.pushString (buf, "\"/>");
                      loop (WInlines xs :: rest))
                 | Bold ys => loop (WStr "<B>" :: WInlines ys :: WStr "</B>" :: WInlines xs :: rest)
                 | Italic ys => loop (WStr "<I>" :: WInlines ys :: WStr "</I>" :: WInlines xs :: rest)
                 | Underline ys => loop (WStr "<U>" :: WInlines ys :: WStr "</U>" :: WInlines xs :: rest)
                 | Overline ys => loop (WStr "<O>" :: WInlines ys :: WStr "</O>" :: WInlines xs :: rest)
                 | Strike ys => loop (WStr "<S>" :: WInlines ys :: WStr "</S>" :: WInlines xs :: rest)
                 | Sub ys => loop (WStr "<SUB>" :: WInlines ys :: WStr "</SUB>" :: WInlines xs :: rest)
                 | Sup ys => loop (WStr "<SUP>" :: WInlines ys :: WStr "</SUP>" :: WInlines xs :: rest)
                 | Font (fs, ys) =>
                     (CharBuf.pushString (buf, "<FONT");
                      formatFontAttrs (buf, fs);
                      CharBuf.pushChar (buf, #">");
                      loop (WInlines ys :: WStr "</FONT>" :: WInlines xs :: rest))
                 | Img {src, scale, rawAttrs} =>
                     (CharBuf.pushString (buf, "<IMG");
                      if not (List.null rawAttrs) then addRawAttrs (buf, rawAttrs)
                      else
                        (CharBuf.pushString (buf, " SRC=\"");
                         CharBuf.pushString (buf, escapeXmlText src);
                         CharBuf.pushChar (buf, #"\"");
                         case scale of
                           SOME sc => (CharBuf.pushString (buf, " SCALE=\""); CharBuf.pushString (buf, scaleToStr sc); CharBuf.pushChar (buf, #"\""))
                         | NONE => ());
                      CharBuf.pushString (buf, "/>");
                      loop (WInlines xs :: rest)))
            | WTable (TableNode {attrs, rows}) =>
                (CharBuf.pushString (buf, "<TABLE");
                 formatTableAttrs (buf, attrs);
                 CharBuf.pushChar (buf, #">");
                 loop (List.map WRow rows @ (WStr "</TABLE>" :: rest)))
            | WRow Hr => (CharBuf.pushString (buf, "<HR/>"); loop rest)
            | WRow (Tr {attrs, cells}) =>
                (CharBuf.pushString (buf, "<TR");
                 addRawAttrs (buf, attrs);
                 CharBuf.pushChar (buf, #">");
                 loop (List.map WTrItem cells @ (WStr "</TR>" :: rest)))
            | WTrItem Vr => (CharBuf.pushString (buf, "<VR/>"); loop rest)
            | WTrItem (TdCell (Td {attrs, content})) =>
                (CharBuf.pushString (buf, "<TD");
                 formatTdAttrs (buf, attrs);
                 CharBuf.pushChar (buf, #">");
                 let
                   val inner =
                     case content of
                       CellEmpty => []
                     | CellInline xs => [WInlines xs]
                     | CellTable tb => [WTable tb]
                 in
                   loop (inner @ (WStr "</TD>" :: rest))
                 end)
    in
      loop init
    end

  fun toPlainText (lbl : html_label) : string =
    let
      val buf = CharBuf.new 64
      val init =
        case lbl of
          Inline xs => [WInlines xs]
        | Table tb => [WTable tb]

      fun loop [] = CharBuf.toString buf
        | loop (w :: rest) =
            case w of
              WStr s => (CharBuf.pushString (buf, s); loop rest)
            | WInlines [] => loop rest
            | WInlines (x :: xs) =>
                (case x of
                   Text s => (CharBuf.pushString (buf, s); loop (WInlines xs :: rest))
                 | Br _ => (CharBuf.pushChar (buf, #"\n"); loop (WInlines xs :: rest))
                 | Bold ys => loop (WInlines ys :: WInlines xs :: rest)
                 | Italic ys => loop (WInlines ys :: WInlines xs :: rest)
                 | Underline ys => loop (WInlines ys :: WInlines xs :: rest)
                 | Overline ys => loop (WInlines ys :: WInlines xs :: rest)
                 | Strike ys => loop (WInlines ys :: WInlines xs :: rest)
                 | Sub ys => loop (WInlines ys :: WInlines xs :: rest)
                 | Sup ys => loop (WInlines ys :: WInlines xs :: rest)
                 | Font (_, ys) => loop (WInlines ys :: WInlines xs :: rest)
                 | Img _ => loop (WInlines xs :: rest))
            | WTable (TableNode {rows, ...}) =>
                let
                  val trRows = List.filter (fn Hr => false | Tr _ => true) rows
                  fun interRows [] = []
                    | interRows [r] = [WRow r]
                    | interRows (r :: rs) = WRow r :: WStr "\n" :: interRows rs
                in
                  loop (interRows trRows @ rest)
                end
            | WRow Hr => loop rest
            | WRow (Tr {cells, ...}) =>
                let
                  val tdCells = List.filter (fn Vr => false | TdCell _ => true) cells
                  fun interCells [] = []
                    | interCells [c] = [WTrItem c]
                    | interCells (c :: cs) = WTrItem c :: WStr " " :: interCells cs
                in
                  loop (interCells tdCells @ rest)
                end
            | WTrItem Vr => loop rest
            | WTrItem (TdCell (Td {content, ...})) =>
                (case content of
                   CellEmpty => loop rest
                 | CellInline xs => loop (WInlines xs :: rest)
                 | CellTable tb => loop (WTable tb :: rest))
    in
      loop init
    end

  fun collectPorts (lbl : html_label) : string list =
    let
      fun loop ([], acc) = List.rev acc
        | loop (w :: rest, acc) =
            case w of
              WTable (TableNode {attrs, rows}) =>
                let
                  val acc' = case #port attrs of SOME p => p :: acc | NONE => acc
                in
                  loop (List.map WRow rows @ rest, acc')
                end
            | WRow (Tr {cells, ...}) => loop (List.map WTrItem cells @ rest, acc)
            | WTrItem (TdCell (Td {attrs, content})) =>
                let
                  val acc' = case #port attrs of SOME p => p :: acc | NONE => acc
                  val next =
                    case content of
                      CellTable tb => WTable tb :: rest
                    | _ => rest
                in
                  loop (next, acc')
                end
            | _ => loop (rest, acc)
    in
      case lbl of
        Inline _ => []
      | Table tb => loop ([WTable tb], [])
    end
end
