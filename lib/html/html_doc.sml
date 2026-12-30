(* Lossless span-preserving Concrete Syntax Tree (CST) for minimal-diff
   editing of HTML documents. *)

(* Implements: HTML_DOC *)
structure HtmlDoc :> HTML_DOC =
struct
  type path = int list

  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenNodes : int,
    insertedNodes : int,
    deletedNodes : int
  }

  datatype quote_style =
      DoubleQ
    | SingleQ
    | UnquotedQ
    | BooleanQ

  datatype leaf_kind =
      LeafText
    | LeafComment
    | LeafPI
    | LeafDoctype
    | LeafFresh

  type cst_attr = {
    rawName : string,
    lowerName : string,
    value : string,
    quote : quote_style,
    fullSpan : (int * int) option
  }

  datatype cst_node =
      CstElem of cst_elem
    | CstLeaf of {
        span : (int * int) option,
        freshText : string option,
        kind : leaf_kind
      }

  withtype cst_elem = {
    origSpan : (int * int) option,
    headSpan : (int * int) option,
    tagPrefixSpan : (int * int) option,
    tailDelimSpan : (int * int) option,
    closeSpan : (int * int) option,
    rawTag : string,
    lowerTag : string,
    attrs : cst_attr list,
    selfClosing : bool,
    openDirty : bool,
    childrenDirty : bool,
    children : cst_node list,
    freshNode : Html.node option
  }

  type doc = {
    cfg : HtmlConfig.config,
    origSource : string,
    prologSpan : int * int,
    epilogSpan : int * int,
    root : cst_elem option,
    encoding : Encoding.scheme,
    origBytes : Word8Vector.vector option,
    logicalDoc : Html.document,
    dirty : bool,
    rewritten : int,
    inserted : int,
    deleted : int
  }

  fun docErr (code, msg) =
    raise HtmlPos.HtmlError {
      category = HtmlPos.Serialization,
      code = code,
      message = msg,
      span = HtmlPos.emptySpan,
      context = NONE
    }

  val asciiLower = Ascii.toLower

  fun isWs b =
    b = 0x20 orelse b = 0x09 orelse b = 0x0A orelse b = 0x0D orelse b = 0x0C

  fun skipWs (s, i, n) =
    if i < n andalso isWs (Char.ord (String.sub (s, i))) then skipWs (s, i + 1, n)
    else i

  fun isPrefixAt (s, i, pfx) =
    let
      val np = size pfx
      val ns = size s
      fun loop j =
        if j >= np then true
        else String.sub (s, i + j) = String.sub (pfx, j) andalso loop (j + 1)
    in
      i + np <= ns andalso loop 0
    end

  fun isPrefixCiAt (s, i, pfx) =
    let
      val np = size pfx
      val ns = size s
      val lowerC = Ascii.toLowerChar
      fun loop j =
        if j >= np then true
        else lowerC (String.sub (s, i + j)) = lowerC (String.sub (pfx, j)) andalso loop (j + 1)
    in
      i + np <= ns andalso loop 0
    end

  fun findSubFrom (s, i, n, needle) =
    let
      val nl = size needle
      fun lp k =
        if k + nl > n then NONE
        else if isPrefixAt (s, k, needle) then SOME k
        else lp (k + 1)
    in lp i end

  fun isTagNameStart c =
    (c >= #"a" andalso c <= #"z") orelse (c >= #"A" andalso c <= #"Z")

  fun isTagChar c =
    not (isWs (Char.ord c)) andalso c <> #">" andalso c <> #"/"

  fun isAttrNameChar c =
    not (isWs (Char.ord c)) andalso c <> #"=" andalso c <> #">" andalso c <> #"/"

  fun scanQuotedEnd (s, i, n, q) =
    if i >= n then n
    else if String.sub (s, i) = q then i + 1
    else scanQuotedEnd (s, i + 1, n, q)

  fun scanUnquotedEnd (s, i, n) =
    if i >= n then n
    else
      let val c = String.sub (s, i) in
        if isWs (Char.ord c) orelse c = #">" then i
        else scanUnquotedEnd (s, i + 1, n)
      end

  fun parseStrictNumRef (s : string, start : int, isHex : bool) : int option =
    let
      val n = size s
      fun loop (i, acc) =
        if i >= n then SOME acc
        else
          let val c = String.sub (s, i) in
            if isHex then
              case Ascii.hexVal c of
                  SOME v => loop (i + 1, if acc > 0x10FFFF then acc else acc * 16 + v)
                | NONE => NONE
            else if Ascii.isDigit c then
              loop (i + 1, if acc > 0x10FFFF then acc else acc * 10 + (Char.ord c - Char.ord #"0"))
            else NONE
          end
    in
      if start >= n then NONE else loop (start, 0)
    end

  fun decodeAttrValue (s : string) : string =
    let
      val n = size s
      val buf = CharBuf.new n
      fun loop i =
        if i >= n then CharBuf.toString buf
        else if String.sub (s, i) = #"&" then
          (case findSubFrom (s, i + 1, Int.min (n, i + 40), ";") of
               NONE => (CharBuf.pushChar (buf, #"&"); loop (i + 1))
             | SOME semi =>
                 let val raw = String.substring (s, i + 1, semi - (i + 1)) in
                   if size raw > 0 andalso String.sub (raw, 0) = #"#" then
                     let
                       val isHex = size raw > 1 andalso (String.sub (raw, 1) = #"x" orelse String.sub (raw, 1) = #"X")
                       val numOpt = parseStrictNumRef (raw, if isHex then 2 else 1, isHex)
                     in
                       case numOpt of
                           SOME cp =>
                             let
                               val finalCp =
                                 if cp = 0 orelse cp > 0x10FFFF orelse HtmlInput.isSurrogate cp then 0xFFFD
                                 else case HtmlTables.lookupWindows1252 cp of SOME r => r | NONE => cp
                             in
                               CharBuf.pushString (buf, Utf8.encode finalCp);
                               loop (semi + 1)
                             end
                         | NONE => (CharBuf.pushChar (buf, #"&"); loop (i + 1))
                     end
                   else
                     case Entities.lookup raw of
                         SOME repl => (CharBuf.pushString (buf, repl); loop (semi + 1))
                       | NONE => (CharBuf.pushChar (buf, #"&"); loop (i + 1))
                 end)
        else (CharBuf.pushChar (buf, String.sub (s, i)); loop (i + 1))
    in
      loop 0
    end

  fun scanStartTag (s : string, i : int, n : int)
      : {rawTag : string, lowerTag : string, tagPrefixSpan : int * int,
         attrs : cst_attr list, tailDelimSpan : int * int, selfClosing : bool, nextPos : int} option =
    if i + 2 > n orelse String.sub (s, i) <> #"<" orelse not (isTagNameStart (String.sub (s, i + 1))) then
      NONE
    else
      let
        fun scanTagEnd k =
          if k >= n then k
          else if isTagChar (String.sub (s, k)) then scanTagEnd (k + 1)
          else k
        val nameEnd = scanTagEnd (i + 1)
        val rawTag = String.substring (s, i + 1, nameEnd - (i + 1))
        val lowerTag = asciiLower rawTag
        fun scanAttrs (pos, accRev) =
          let
            val aStart = skipWs (s, pos, n)
          in
            if aStart >= n then
              {rawTag = rawTag, lowerTag = lowerTag, tagPrefixSpan = (i, nameEnd),
               attrs = List.rev accRev, tailDelimSpan = (n, n), selfClosing = false, nextPos = n}
            else if String.sub (s, aStart) = #">" then
              {rawTag = rawTag, lowerTag = lowerTag, tagPrefixSpan = (i, nameEnd),
               attrs = List.rev accRev, tailDelimSpan = (aStart, aStart + 1), selfClosing = false, nextPos = aStart + 1}
            else if isPrefixAt (s, aStart, "/>") then
              {rawTag = rawTag, lowerTag = lowerTag, tagPrefixSpan = (i, nameEnd),
               attrs = List.rev accRev, tailDelimSpan = (aStart, aStart + 2), selfClosing = true, nextPos = aStart + 2}
            else if String.sub (s, aStart) = #"/" then
              (* HTML allows stray `/` inside start tag before `>` or attributes *)
              scanAttrs (aStart + 1, accRev)
            else
              let
                fun scanAttrName k =
                  if k >= n then k
                  else if isAttrNameChar (String.sub (s, k)) then scanAttrName (k + 1)
                  else k
                val anEnd = scanAttrName aStart
              in
                if anEnd = aStart then
                  (* Skip unexpected char so progress is guaranteed *)
                  scanAttrs (aStart + 1, accRev)
                else
                  let
                    val rawName = String.substring (s, aStart, anEnd - aStart)
                    val lowerName = asciiLower rawName
                    val afterName = skipWs (s, anEnd, n)
                  in
                    if afterName < n andalso String.sub (s, afterName) = #"=" then
                      let
                        val vStart = skipWs (s, afterName + 1, n)
                      in
                        if vStart >= n then
                          let
                            val ca : cst_attr = {
                              rawName = rawName, lowerName = lowerName,
                              value = "", quote = UnquotedQ,
                              fullSpan = SOME (pos, n)
                            }
                          in
                            {rawTag = rawTag, lowerTag = lowerTag, tagPrefixSpan = (i, nameEnd),
                             attrs = List.rev (ca :: accRev), tailDelimSpan = (n, n), selfClosing = false, nextPos = n}
                          end
                        else
                          let val c0 = String.sub (s, vStart) in
                            if c0 = #"\"" orelse c0 = #"'" then
                              let
                                val qEnd = scanQuotedEnd (s, vStart + 1, n, c0)
                                val innerEnd = if qEnd > vStart + 1 andalso String.sub (s, qEnd - 1) = c0 then qEnd - 1 else qEnd
                                val rawVal = String.substring (s, vStart + 1, innerEnd - (vStart + 1))
                                val qs = if c0 = #"\"" then DoubleQ else SingleQ
                                val ca : cst_attr = {
                                  rawName = rawName, lowerName = lowerName,
                                  value = decodeAttrValue rawVal, quote = qs,
                                  fullSpan = SOME (pos, qEnd)
                                }
                              in
                                scanAttrs (qEnd, ca :: accRev)
                              end
                            else
                              let
                                val uEnd = scanUnquotedEnd (s, vStart, n)
                                val rawVal = String.substring (s, vStart, uEnd - vStart)
                                val ca : cst_attr = {
                                  rawName = rawName, lowerName = lowerName,
                                  value = decodeAttrValue rawVal, quote = UnquotedQ,
                                  fullSpan = SOME (pos, uEnd)
                                }
                              in
                                scanAttrs (uEnd, ca :: accRev)
                              end
                          end
                      end
                    else
                      let
                        val ca : cst_attr = {
                          rawName = rawName, lowerName = lowerName,
                          value = "", quote = BooleanQ,
                          fullSpan = SOME (pos, anEnd)
                        }
                      in
                        scanAttrs (anEnd, ca :: accRev)
                      end
                  end
              end
          end
      in
        SOME (scanAttrs (nameEnd, []))
      end

  fun scanEndTag (s : string, i : int, n : int) : {lowerTag : string, closeSpan : int * int, nextPos : int} option =
    if i + 3 > n orelse not (isPrefixAt (s, i, "</")) orelse not (isTagNameStart (String.sub (s, i + 2))) then
      NONE
    else
      let
        fun scanTagEnd k =
          if k >= n then k
          else if isTagChar (String.sub (s, k)) then scanTagEnd (k + 1)
          else k
        val nameEnd = scanTagEnd (i + 2)
        val rawTag = String.substring (s, i + 2, nameEnd - (i + 2))
        val closeEnd =
          case findSubFrom (s, nameEnd, n, ">") of
              SOME gt => gt + 1
            | NONE => n
      in
        SOME {lowerTag = asciiLower rawTag, closeSpan = (i, closeEnd), nextPos = closeEnd}
      end

  fun isRawTextTag t =
    t = "script" orelse t = "style" orelse
    t = "xmp" orelse t = "iframe" orelse t = "noembed" orelse t = "noframes"

  fun isRcdataTag t =
    t = "textarea" orelse t = "title"

  fun isScanRawOrRcdataTag t =
    isRawTextTag t orelse isRcdataTag t

  (* Scan raw source `s` into a lossless sequence of contiguous CST nodes covering [0, size s). *)
  fun scanSource (s : string) : (int * int) * cst_elem option * (int * int) =
    let
      val n = size s
      datatype frame = Frame of {
        startPos : int,
        headEnd : int,
        tagPrefixSpan : int * int,
        tailDelimSpan : int * int,
        rawTag : string,
        lowerTag : string,
        attrs : cst_attr list,
        selfClosing : bool,
        childrenRev : cst_node list
      }

      fun pushLeaf (k, a, b, stack, topRev) =
        if a >= b then (stack, topRev)
        else
          let val lf = CstLeaf {span = SOME (a, b), freshText = NONE, kind = k}
          in
            case stack of
                [] => ([], lf :: topRev)
              | Frame f :: rest =>
                  (Frame {
                    startPos = #startPos f, headEnd = #headEnd f,
                    tagPrefixSpan = #tagPrefixSpan f, tailDelimSpan = #tailDelimSpan f,
                    rawTag = #rawTag f, lowerTag = #lowerTag f,
                    attrs = #attrs f, selfClosing = #selfClosing f,
                    childrenRev = lf :: #childrenRev f
                  } :: rest, topRev)
          end

      fun attachNode (nd : cst_node, stack, topRev) =
        case stack of
            [] => ([], nd :: topRev)
          | Frame f :: rest =>
              (Frame {
                startPos = #startPos f, headEnd = #headEnd f,
                tagPrefixSpan = #tagPrefixSpan f, tailDelimSpan = #tailDelimSpan f,
                rawTag = #rawTag f, lowerTag = #lowerTag f,
                attrs = #attrs f, selfClosing = #selfClosing f,
                childrenRev = nd :: #childrenRev f
              } :: rest, topRev)

      fun popFrame (Frame f, closeSpanOpt, endOffset, stack, topRev) =
        let
          val el : cst_elem = {
            origSpan = SOME (#startPos f, endOffset),
            headSpan = SOME (#startPos f, #headEnd f),
            tagPrefixSpan = SOME (#tagPrefixSpan f),
            tailDelimSpan = SOME (#tailDelimSpan f),
            closeSpan = closeSpanOpt,
            rawTag = #rawTag f,
            lowerTag = #lowerTag f,
            attrs = #attrs f,
            selfClosing = #selfClosing f,
            openDirty = false,
            childrenDirty = false,
            children = List.rev (#childrenRev f),
            freshNode = NONE
          }
        in
          attachNode (CstElem el, stack, topRev)
        end

      fun closeMatching (tgt : string, closeSpan : int * int, endPos : int, stack, topRev) =
        let
          fun hasTarget [] = false
            | hasTarget (Frame f :: rest) = #lowerTag f = tgt orelse hasTarget rest
        in
          if not (hasTarget stack) then
            (* Stray closing tag: keep verbatim as leaf *)
            pushLeaf (LeafText, #1 closeSpan, #2 closeSpan, stack, topRev)
          else
            let
              fun unwind ([], tr) = ([], tr)
                | unwind (fr as Frame f :: rest, tr) =
                    if #lowerTag f = tgt then
                      popFrame (Frame f, SOME closeSpan, endPos, rest, tr)
                    else
                      let val (st', tr') = popFrame (Frame f, NONE, #1 closeSpan, rest, tr)
                      in unwind (st', tr') end
            in
              unwind (stack, topRev)
            end
        end

      fun scanRawUntilClose (tag : string, pos : int) : int =
        case findSubFrom (s, pos, n, "</") of
            NONE => n
          | SOME k =>
              (case scanEndTag (s, k, n) of
                   SOME et => if #lowerTag et = tag then k else scanRawUntilClose (tag, k + 2)
                 | NONE => scanRawUntilClose (tag, k + 2))

      fun scanLoop (pos : int, textStart : int, stack, topRev) =
        if pos >= n then
          let
            val (stack1, topRev1) = pushLeaf (LeafText, textStart, n, stack, topRev)
            fun closeAll ([], tr) = List.rev tr
              | closeAll (fr :: rest, tr) =
                  let val (st', tr') = popFrame (fr, NONE, n, rest, tr)
                  in closeAll (st', tr') end
          in
            closeAll (stack1, topRev1)
          end
        else if String.sub (s, pos) = #"<" then
          if isPrefixAt (s, pos, "<!--") then
            let
              val (stack1, topRev1) = pushLeaf (LeafText, textStart, pos, stack, topRev)
              val endPos =
                if pos + 4 < n andalso String.sub (s, pos + 4) = #">" then pos + 5
                else if isPrefixAt (s, pos + 4, "->") then pos + 6
                else
                  let
                    fun findCommentEnd k =
                      if k >= n then n
                      else if isPrefixAt (s, k, "-->") then k + 3
                      else if isPrefixAt (s, k, "--!>") then k + 4
                      else findCommentEnd (k + 1)
                  in
                    findCommentEnd (pos + 4)
                  end
              val (stack2, topRev2) = pushLeaf (LeafComment, pos, endPos, stack1, topRev1)
            in
              scanLoop (endPos, endPos, stack2, topRev2)
            end
          else if isPrefixCiAt (s, pos, "<!doctype") then
            let
              val (stack1, topRev1) = pushLeaf (LeafText, textStart, pos, stack, topRev)
              val endPos = case findSubFrom (s, pos + 9, n, ">") of SOME k => k + 1 | NONE => n
              val (stack2, topRev2) = pushLeaf (LeafDoctype, pos, endPos, stack1, topRev1)
            in
              scanLoop (endPos, endPos, stack2, topRev2)
            end
          else if isPrefixAt (s, pos, "<?") then
            let
              val (stack1, topRev1) = pushLeaf (LeafText, textStart, pos, stack, topRev)
              val endPos = case findSubFrom (s, pos + 2, n, ">") of SOME k => k + 1 | NONE => n
              val (stack2, topRev2) = pushLeaf (LeafPI, pos, endPos, stack1, topRev1)
            in
              scanLoop (endPos, endPos, stack2, topRev2)
            end
          else
            (case scanEndTag (s, pos, n) of
                 SOME et =>
                   let
                     val (stack1, topRev1) = pushLeaf (LeafText, textStart, pos, stack, topRev)
                     val (stack2, topRev2) = closeMatching (#lowerTag et, #closeSpan et, #nextPos et, stack1, topRev1)
                   in
                     scanLoop (#nextPos et, #nextPos et, stack2, topRev2)
                   end
               | NONE =>
                   (case scanStartTag (s, pos, n) of
                        SOME st =>
                          let
                            val (stack1, topRev1) = pushLeaf (LeafText, textStart, pos, stack, topRev)
                            val lt = #lowerTag st
                            val np = #nextPos st
                          in
                            if HtmlTables.isVoidElement lt orelse #selfClosing st then
                              let
                                val el : cst_elem = {
                                  origSpan = SOME (pos, np),
                                  headSpan = SOME (pos, np),
                                  tagPrefixSpan = SOME (#tagPrefixSpan st),
                                  tailDelimSpan = SOME (#tailDelimSpan st),
                                  closeSpan = NONE,
                                  rawTag = #rawTag st,
                                  lowerTag = lt,
                                  attrs = #attrs st,
                                  selfClosing = #selfClosing st,
                                  openDirty = false,
                                  childrenDirty = false,
                                  children = [],
                                  freshNode = NONE
                                }
                                val (stack2, topRev2) = attachNode (CstElem el, stack1, topRev1)
                              in
                                scanLoop (np, np, stack2, topRev2)
                              end
                            else if isScanRawOrRcdataTag lt then
                              let
                                val closeStart = scanRawUntilClose (lt, np)
                                val (rawEnd, closeOpt) =
                                  case scanEndTag (s, closeStart, n) of
                                      SOME et =>
                                        if closeStart < n andalso #lowerTag et = lt then (#nextPos et, SOME (#closeSpan et))
                                        else (n, NONE)
                                    | NONE => (n, NONE)
                                val kids =
                                  if closeStart > np then
                                    [CstLeaf {span = SOME (np, closeStart), freshText = NONE, kind = LeafText}]
                                  else []
                                val el : cst_elem = {
                                  origSpan = SOME (pos, rawEnd),
                                  headSpan = SOME (pos, np),
                                  tagPrefixSpan = SOME (#tagPrefixSpan st),
                                  tailDelimSpan = SOME (#tailDelimSpan st),
                                  closeSpan = closeOpt,
                                  rawTag = #rawTag st,
                                  lowerTag = lt,
                                  attrs = #attrs st,
                                  selfClosing = false,
                                  openDirty = false,
                                  childrenDirty = false,
                                  children = kids,
                                  freshNode = NONE
                                }
                                val (stack2, topRev2) = attachNode (CstElem el, stack1, topRev1)
                              in
                                scanLoop (rawEnd, rawEnd, stack2, topRev2)
                              end
                            else
                              let
                                val fr = Frame {
                                  startPos = pos, headEnd = np,
                                  tagPrefixSpan = #tagPrefixSpan st,
                                  tailDelimSpan = #tailDelimSpan st,
                                  rawTag = #rawTag st,
                                  lowerTag = lt,
                                  attrs = #attrs st,
                                  selfClosing = false,
                                  childrenRev = []
                                }
                              in
                                scanLoop (np, np, fr :: stack1, topRev1)
                              end
                          end
                      | NONE => scanLoop (pos + 1, textStart, stack, topRev)))
        else
          scanLoop (pos + 1, textStart, stack, topRev)

      val topNodes = scanLoop (0, 0, [], [])

      fun spanOfNode (CstElem e) = #origSpan e
        | spanOfNode (CstLeaf l) = #span l

      fun splitTop ([], accBefore) = (List.rev accBefore, NONE, [])
        | splitTop (CstElem e :: rest, accBefore) = (List.rev accBefore, SOME e, rest)
        | splitTop (lf :: rest, accBefore) = splitTop (rest, lf :: accBefore)

      val (beforeNodes, rootOpt, afterNodes) = splitTop (topNodes, [])
    in
      case rootOpt of
          NONE => ((0, n), NONE, (n, n))
        | SOME rootEl =>
            let
              val (rStart, rEnd) = Option.getOpt (#origSpan rootEl, (0, n))
            in
              ((0, rStart), SOME rootEl, (rEnd, n))
            end
    end

  (* ---- Rendering ---- *)

  fun sliceSpan (s : string, (a, b) : int * int) : string =
    if a >= b then "" else String.substring (s, a, b - a)

  fun formatAttrValue (q : quote_style, v : string) : string =
    let
      val buf = CharBuf.new (size v + 4)
      val n = size v
      fun loop i =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (v, i) in
            if c = #"&" then (CharBuf.pushString (buf, "&amp;"); loop (i + 1))
            else if c = #"\"" andalso q <> SingleQ then (CharBuf.pushString (buf, "&quot;"); loop (i + 1))
            else if c = #"'" andalso q = SingleQ then (CharBuf.pushString (buf, "&#39;"); loop (i + 1))
            else (CharBuf.pushChar (buf, c); loop (i + 1))
          end
    in
      case q of
          DoubleQ => "=\"" ^ loop 0 ^ "\""
        | SingleQ => "='" ^ loop 0 ^ "'"
        | UnquotedQ => "=\"" ^ loop 0 ^ "\""
        | BooleanQ => if v = "" then "" else "=\"" ^ loop 0 ^ "\""
    end

  fun renderAttr (orig : string) (a : cst_attr) : string =
    case #fullSpan a of
        SOME sp => sliceSpan (orig, sp)
      | NONE => " " ^ #rawName a ^ formatAttrValue (#quote a, #value a)

  datatype render_task =
      RNodes of cst_node list
    | RString of string

  fun renderElemInto (orig : string, buf : CharBuf.t, rootEl : cst_elem) : unit =
    let
      fun pushElem (e : cst_elem, rest : render_task list) : unit =
        case #freshNode e of
            SOME n =>
              (CharBuf.pushString (buf, Html.writeNode Html.defaultWriteConfig n);
               loop rest)
          | NONE =>
              if not (#openDirty e) andalso not (#childrenDirty e) then
                (case #origSpan e of
                     SOME sp => CharBuf.pushString (buf, sliceSpan (orig, sp))
                   | NONE => (CharBuf.pushChar (buf, #"<"); CharBuf.pushString (buf, #rawTag e); CharBuf.pushChar (buf, #">"));
                 loop rest)
              else
                let
                  val () =
                    if not (#openDirty e) then
                      (case #headSpan e of
                           SOME sp => CharBuf.pushString (buf, sliceSpan (orig, sp))
                         | NONE => (CharBuf.pushChar (buf, #"<"); CharBuf.pushString (buf, #rawTag e); CharBuf.pushChar (buf, #">")))
                    else
                      (case #tagPrefixSpan e of
                           SOME sp => CharBuf.pushString (buf, sliceSpan (orig, sp))
                         | NONE => (CharBuf.pushChar (buf, #"<"); CharBuf.pushString (buf, #rawTag e));
                       List.app (fn a => CharBuf.pushString (buf, renderAttr orig a)) (#attrs e);
                       case #tailDelimSpan e of
                           SOME sp => CharBuf.pushString (buf, sliceSpan (orig, sp))
                         | NONE => CharBuf.pushChar (buf, #">"))
                in
                  if HtmlTables.isVoidElement (#lowerTag e) orelse #selfClosing e then
                    loop rest
                  else
                    let
                      val closeStr =
                        case #closeSpan e of
                            SOME sp => sliceSpan (orig, sp)
                          | NONE => "</" ^ #rawTag e ^ ">"
                    in
                      loop (RNodes (#children e) :: RString closeStr :: rest)
                    end
                end

      and loop [] = ()
        | loop (RString s :: rest) = (CharBuf.pushString (buf, s); loop rest)
        | loop (RNodes [] :: rest) = loop rest
        | loop (RNodes (n :: more) :: rest) =
            let
              val rest' = if List.null more then rest else RNodes more :: rest
            in
              case n of
                  CstElem e => pushElem (e, rest')
                | CstLeaf {span = SOME sp, freshText = NONE, ...} =>
                    (CharBuf.pushString (buf, sliceSpan (orig, sp)); loop rest')
                | CstLeaf {freshText = SOME s, ...} =>
                    (CharBuf.pushString (buf, s); loop rest')
                | CstLeaf _ => loop rest'
            end
    in
      pushElem (rootEl, [])
    end

  fun toString (d : doc) : string =
    if not (#dirty d) then #origSource d
    else
      let
        val buf = CharBuf.new (size (#origSource d) + 32)
        val () = CharBuf.pushString (buf, sliceSpan (#origSource d, #prologSpan d))
        val () =
          case #root d of
              NONE => ()
            | SOME r => renderElemInto (#origSource d, buf, r)
        val () = CharBuf.pushString (buf, sliceSpan (#origSource d, #epilogSpan d))
      in
        CharBuf.toString buf
      end

  fun toBytes (d : doc) : Word8Vector.vector =
    case (not (#dirty d), #origBytes d) of
        (true, SOME bs) => bs
      | _ => Encoding.encodeStringWith (#encoding d, Encoding.EncodeHtmlNumeric, toString d)

  fun toDocument (d : doc) : Html.document =
    if not (#dirty d) then #logicalDoc d
    else Html.parseWith (#cfg d) (toString d)

  (* ---- Diff stats ---- *)

  fun countPreservedElem (orig : string, e : cst_elem) : int =
    case #freshNode e of
        SOME _ => 0
      | NONE =>
          if not (#openDirty e) andalso not (#childrenDirty e) then
            (case #origSpan e of SOME (a, b) => Int.max (0, b - a) | NONE => 0)
          else
            let
              val headP =
                if not (#openDirty e) then
                  (case #headSpan e of SOME (a, b) => Int.max (0, b - a) | NONE => 0)
                else
                  let
                    val pLen = case #tagPrefixSpan e of SOME (a, b) => Int.max (0, b - a) | NONE => 0
                    val dLen = case #tailDelimSpan e of SOME (a, b) => Int.max (0, b - a) | NONE => 0
                    val aLen = List.foldl (fn (a, acc) =>
                      case #fullSpan a of SOME (x, y) => acc + Int.max (0, y - x) | NONE => acc) 0 (#attrs e)
                  in
                    pLen + aLen + dLen
                  end
              val closeP =
                case #closeSpan e of SOME (a, b) => Int.max (0, b - a) | NONE => 0
              val kidsP =
                List.foldl (fn (c, acc) => acc + countPreservedNode (orig, c)) 0 (#children e)
            in
              headP + closeP + kidsP
            end

  and countPreservedNode (orig : string, n : cst_node) : int =
    case n of
        CstElem e => countPreservedElem (orig, e)
      | CstLeaf {span = SOME (a, b), freshText = NONE, ...} => Int.max (0, b - a)
      | CstLeaf _ => 0

  fun diffStats (d : doc) : diff_stats =
    let
      val rendered = toString d
      val total = size rendered
      val preserved =
        if not (#dirty d) then total
        else
          let
            val (pa, pb) = #prologSpan d
            val (ea, eb) = #epilogSpan d
            val prologP = Int.max (0, pb - pa)
            val epilogP = Int.max (0, eb - ea)
            val rootP =
              case #root d of
                  NONE => 0
                | SOME r => countPreservedElem (#origSource d, r)
          in
            Int.min (total, prologP + rootP + epilogP)
          end
    in
      {
        totalBytes = total,
        preservedBytes = preserved,
        rewrittenNodes = #rewritten d,
        insertedNodes = #inserted d,
        deletedNodes = #deleted d
      }
    end

  (* ---- Parsing ---- *)

  fun parseWith (cfg : HtmlConfig.config) (s : string) : doc =
    let
      val () =
        case #maxInputBytes (HtmlConfig.limitsOf cfg) of
            SOME maxB =>
              if IntInf.fromInt (size s) > IntInf.fromInt maxB then
                raise HtmlPos.HtmlError {
                  category = HtmlPos.Limit,
                  code = "max-input-bytes-exceeded",
                  message = "maximum input byte size exceeded (" ^ Int.toString maxB ^ ")",
                  span = HtmlPos.spanAt (HtmlConfig.sourceNameOf cfg, HtmlPos.start),
                  context = NONE
                }
              else ()
          | NONE => ()
      val logical = Html.parseWith cfg s
      val (prolog, rootOpt, epilog) = scanSource s
    in
      {
        cfg = cfg,
        origSource = s,
        prologSpan = prolog,
        epilogSpan = epilog,
        root = rootOpt,
        encoding = #encoding logical,
        origBytes = NONE,
        logicalDoc = logical,
        dirty = false,
        rewritten = 0,
        inserted = 0,
        deleted = 0
      }
    end

  fun parse s = parseWith HtmlConfig.default s

  fun parseBytes (cfg : HtmlConfig.config) (bytes : Word8Vector.vector) : doc =
    let
      val logical = Html.parseBytes cfg bytes
      val enc = #encoding logical
      val sniffRes = HtmlEncoding.sniff (cfg, bytes)
      val decSlice = Word8VectorSlice.slice (bytes, #skipBytes sniffRes, NONE)
      val (txt, byteDec) = Encoding.decodeChunk (Encoding.decoderWith (enc, Encoding.Replace), decSlice)
      val s = txt ^ Encoding.finishDecode byteDec
      val (prolog, rootOpt, epilog) = scanSource s
    in
      {
        cfg = cfg,
        origSource = s,
        prologSpan = prolog,
        epilogSpan = epilog,
        root = rootOpt,
        encoding = enc,
        origBytes = SOME bytes,
        logicalDoc = logical,
        dirty = false,
        rewritten = 0,
        inserted = 0,
        deleted = 0
      }
    end

  fun parseFile (cfg : HtmlConfig.config) (path : string) : doc =
    let
      val bytes =
        case #maxInputBytes (HtmlConfig.limitsOf cfg) of
            SOME maxB =>
              (FileIo.readBytesBounded (IntInf.fromInt maxB, path)
               handle FileIo.FileTooLarge {limit, ...} =>
                 raise HtmlPos.HtmlError {
                   category = HtmlPos.Limit,
                   code = "max-input-bytes-exceeded",
                   message = "maximum input byte size exceeded (" ^ IntInf.toString limit ^ ")",
                   span = HtmlPos.spanAt (HtmlConfig.sourceNameOf cfg, HtmlPos.start),
                   context = NONE
                 })
          | NONE => FileIo.readBytes path
    in
      parseBytes cfg bytes
    end

  fun fromDocument (wcfg : Html.write_config) (hdoc : Html.document) : doc =
    let
      val s = Html.write wcfg hdoc
      val (prolog, rootOpt, epilog) = scanSource s
    in
      {
        cfg = HtmlConfig.default,
        origSource = s,
        prologSpan = prolog,
        epilogSpan = epilog,
        root = rootOpt,
        encoding = #encoding hdoc,
        origBytes = NONE,
        logicalDoc = hdoc,
        dirty = false,
        rewritten = 0,
        inserted = 0,
        deleted = 0
      }
    end

  (* ---- Queries ---- *)

  fun elemHasId (e : cst_elem, target : string) : bool =
    List.exists (fn a => #lowerName a = "id" andalso #value a = target) (#attrs e)

  fun walkElemTree (visit : path * cst_elem -> 'a option) (rootEl : cst_elem) : 'a option =
    let
      fun go (pRev : int list, e : cst_elem) : 'a option =
        case visit (List.rev pRev, e) of
            SOME v => SOME v
          | NONE =>
              let
                fun kidsLoop ([], _) = NONE
                  | kidsLoop (CstElem ch :: rest, idx) =
                      (case go (idx :: pRev, ch) of
                           SOME v => SOME v
                         | NONE => kidsLoop (rest, idx + 1))
                  | kidsLoop (CstLeaf _ :: rest, idx) = kidsLoop (rest, idx)
              in
                kidsLoop (#children e, 0)
              end
    in
      go ([], rootEl)
    end

  fun findById (d : doc, id : string) : path option =
    case #root d of
        NONE => NONE
      | SOME r => walkElemTree (fn (p, e) => if elemHasId (e, id) then SOME p else NONE) r

  fun findElements (d : doc, tag : string) : path list =
    let
      val lt = asciiLower tag
      val acc = ref ([] : path list)
      fun collect (p, e : cst_elem) =
        (if #lowerTag e = lt then acc := p :: (!acc) else (); NONE)
    in
      (case #root d of SOME r => ignore (walkElemTree collect r) | NONE => ());
      List.rev (!acc)
    end

  (* ---- Surgical edits ---- *)

  fun updateElemAtPath (rootEl : cst_elem, p : path, f : cst_elem -> cst_elem) : cst_elem option =
    case p of
        [] => SOME (f rootEl)
      | idx :: rest =>
          if idx < 0 then NONE
          else
            let
              fun loop ([], _, _) = NONE
                | loop (CstElem ch :: ks, curIdx, accRev) =
                    if curIdx = idx then
                      (case updateElemAtPath (ch, rest, f) of
                           NONE => NONE
                         | SOME ch' => SOME (List.revAppend (accRev, CstElem ch' :: ks)))
                    else
                      loop (ks, curIdx + 1, CstElem ch :: accRev)
                | loop (CstLeaf lf :: ks, curIdx, accRev) =
                    loop (ks, curIdx, CstLeaf lf :: accRev)
            in
              case loop (#children rootEl, 0, []) of
                  NONE => NONE
                | SOME children' =>
                    SOME {
                      origSpan = #origSpan rootEl,
                      headSpan = #headSpan rootEl,
                      tagPrefixSpan = #tagPrefixSpan rootEl,
                      tailDelimSpan = #tailDelimSpan rootEl,
                      closeSpan = #closeSpan rootEl,
                      rawTag = #rawTag rootEl,
                      lowerTag = #lowerTag rootEl,
                      attrs = #attrs rootEl,
                      selfClosing = #selfClosing rootEl,
                      openDirty = #openDirty rootEl,
                      childrenDirty = true,
                      children = children',
                      freshNode = #freshNode rootEl
                    }
            end

  fun updateParentOfPath (rootEl : cst_elem, p : path, f : cst_node list * int -> cst_node list) : cst_elem option =
    case p of
        [] => NONE
      | [idx] =>
          if idx < 0 then NONE
          else
            let
              fun findChildPos ([], _) = NONE
                | findChildPos (CstElem _ :: ks, curIdx) =
                    if curIdx = idx then SOME 0
                    else Option.map (fn k => k + 1) (findChildPos (ks, curIdx + 1))
                | findChildPos (CstLeaf _ :: ks, curIdx) =
                    Option.map (fn k => k + 1) (findChildPos (ks, curIdx))
            in
              case findChildPos (#children rootEl, 0) of
                  NONE => NONE
                | SOME listIdx =>
                    let val children' = f (#children rootEl, listIdx) in
                      SOME {
                        origSpan = #origSpan rootEl,
                        headSpan = #headSpan rootEl,
                        tagPrefixSpan = #tagPrefixSpan rootEl,
                        tailDelimSpan = #tailDelimSpan rootEl,
                        closeSpan = #closeSpan rootEl,
                        rawTag = #rawTag rootEl,
                        lowerTag = #lowerTag rootEl,
                        attrs = #attrs rootEl,
                        selfClosing = #selfClosing rootEl,
                        openDirty = #openDirty rootEl,
                        childrenDirty = true,
                        children = children',
                        freshNode = #freshNode rootEl
                      }
                    end
            end
      | idx :: rest =>
          if idx < 0 then NONE
          else
            let
              fun loop ([], _, _) = NONE
                | loop (CstElem ch :: ks, curIdx, accRev) =
                    if curIdx = idx then
                      (case updateParentOfPath (ch, rest, f) of
                           NONE => NONE
                         | SOME ch' => SOME (List.revAppend (accRev, CstElem ch' :: ks)))
                    else
                      loop (ks, curIdx + 1, CstElem ch :: accRev)
                | loop (CstLeaf lf :: ks, curIdx, accRev) =
                    loop (ks, curIdx, CstLeaf lf :: accRev)
            in
              case loop (#children rootEl, 0, []) of
                  NONE => NONE
                | SOME children' =>
                    SOME {
                      origSpan = #origSpan rootEl,
                      headSpan = #headSpan rootEl,
                      tagPrefixSpan = #tagPrefixSpan rootEl,
                      tailDelimSpan = #tailDelimSpan rootEl,
                      closeSpan = #closeSpan rootEl,
                      rawTag = #rawTag rootEl,
                      lowerTag = #lowerTag rootEl,
                      attrs = #attrs rootEl,
                      selfClosing = #selfClosing rootEl,
                      openDirty = #openDirty rootEl,
                      childrenDirty = true,
                      children = children',
                      freshNode = #freshNode rootEl
                    }
            end

  fun mkFreshCstNode (n : Html.node) : cst_node =
    case n of
        Html.Element el =>
          CstElem {
            origSpan = NONE, headSpan = NONE, tagPrefixSpan = NONE,
            tailDelimSpan = NONE, closeSpan = NONE,
            rawTag = #tag el, lowerTag = asciiLower (#tag el),
            attrs = [], selfClosing = false,
            openDirty = true, childrenDirty = true, children = [],
            freshNode = SOME n
          }
      | _ =>
          CstLeaf {
            span = NONE,
            freshText = SOME (Html.writeNode Html.defaultWriteConfig n),
            kind = LeafFresh
          }

  fun withUpdatedRoot (d : doc, root' : cst_elem, dr : int, di : int, dd : int) : doc =
    {
      cfg = #cfg d,
      origSource = #origSource d,
      prologSpan = #prologSpan d,
      epilogSpan = #epilogSpan d,
      root = SOME root',
      encoding = #encoding d,
      origBytes = #origBytes d,
      logicalDoc = #logicalDoc d,
      dirty = true,
      rewritten = #rewritten d + dr,
      inserted = #inserted d + di,
      deleted = #deleted d + dd
    }

  fun requireRoot d =
    case #root d of
        SOME r => r
      | NONE => docErr ("no-root-element", "HtmlDoc has no root element")

  fun isValidAttrName (name : string) : bool =
    String.size name > 0 andalso
    CharVector.all (fn c =>
      not (isWs (Char.ord c))
      andalso c <> #"=" andalso c <> #">" andalso c <> #"<"
      andalso c <> #"/" andalso c <> #"\"" andalso c <> #"'") name

  fun setAttr (d : doc, p : path, name : string, value : string) : doc =
    let
      val () = if not (isValidAttrName name) then docErr ("invalid-attr-name", "invalid attribute name: " ^ name) else ()
      val lname = asciiLower name
      val rootEl = requireRoot d
      fun editEl (e : cst_elem) : cst_elem =
        case #freshNode e of
            SOME (Html.Element el) =>
              let
                val found = ref false
                val attrs' =
                  List.map (fn a =>
                    if asciiLower (#localName a) = lname then
                      (found := true; {ns = #ns a, prefix = #prefix a, localName = #localName a, value = value})
                    else a) (#attributes el)
                val finalAttrs =
                  if !found then attrs'
                  else attrs' @ [{ns = Html.NoNs, prefix = NONE, localName = name, value = value}]
                val el' : Html.element = {
                  ns = #ns el, tag = #tag el, attributes = finalAttrs,
                  children = #children el, templateContent = #templateContent el
                }
              in
                {
                  origSpan = #origSpan e, headSpan = #headSpan e,
                  tagPrefixSpan = #tagPrefixSpan e, tailDelimSpan = #tailDelimSpan e,
                  closeSpan = #closeSpan e, rawTag = #rawTag e, lowerTag = #lowerTag e,
                  attrs = #attrs e, selfClosing = #selfClosing e,
                  openDirty = true, childrenDirty = #childrenDirty e,
                  children = #children e, freshNode = SOME (Html.Element el')
                }
              end
          | _ =>
              let
                val found = ref false
                val attrs' =
                  List.map (fn a =>
                    if #lowerName a = lname then
                      (found := true; {rawName = #rawName a, lowerName = lname, value = value, quote = #quote a, fullSpan = NONE})
                    else a) (#attrs e)
                val finalAttrs =
                  if !found then attrs'
                  else attrs' @ [{rawName = name, lowerName = lname, value = value, quote = DoubleQ, fullSpan = NONE}]
              in
                {
                  origSpan = #origSpan e, headSpan = #headSpan e,
                  tagPrefixSpan = #tagPrefixSpan e, tailDelimSpan = #tailDelimSpan e,
                  closeSpan = #closeSpan e, rawTag = #rawTag e, lowerTag = #lowerTag e,
                  attrs = finalAttrs, selfClosing = #selfClosing e,
                  openDirty = true, childrenDirty = #childrenDirty e,
                  children = #children e, freshNode = #freshNode e
                }
              end
    in
      case updateElemAtPath (rootEl, p, editEl) of
          NONE => docErr ("invalid-path", "Invalid HtmlDoc path")
        | SOME r' => withUpdatedRoot (d, r', 1, 0, 0)
    end

  fun removeAttr (d : doc, p : path, name : string) : doc =
    let
      val lname = asciiLower name
      val rootEl = requireRoot d
      fun editEl (e : cst_elem) : cst_elem =
        case #freshNode e of
            SOME (Html.Element el) =>
              let
                val attrs' = List.filter (fn a => asciiLower (#localName a) <> lname) (#attributes el)
                val el' : Html.element = {
                  ns = #ns el, tag = #tag el, attributes = attrs',
                  children = #children el, templateContent = #templateContent el
                }
              in
                {
                  origSpan = #origSpan e, headSpan = #headSpan e,
                  tagPrefixSpan = #tagPrefixSpan e, tailDelimSpan = #tailDelimSpan e,
                  closeSpan = #closeSpan e, rawTag = #rawTag e, lowerTag = #lowerTag e,
                  attrs = #attrs e, selfClosing = #selfClosing e,
                  openDirty = true, childrenDirty = #childrenDirty e,
                  children = #children e, freshNode = SOME (Html.Element el')
                }
              end
          | _ =>
              {
                origSpan = #origSpan e, headSpan = #headSpan e,
                tagPrefixSpan = #tagPrefixSpan e, tailDelimSpan = #tailDelimSpan e,
                closeSpan = #closeSpan e, rawTag = #rawTag e, lowerTag = #lowerTag e,
                attrs = List.filter (fn a => #lowerName a <> lname) (#attrs e),
                selfClosing = #selfClosing e,
                openDirty = true, childrenDirty = #childrenDirty e,
                children = #children e, freshNode = #freshNode e
              }
    in
      case updateElemAtPath (rootEl, p, editEl) of
          NONE => docErr ("invalid-path", "Invalid HtmlDoc path")
        | SOME r' => withUpdatedRoot (d, r', 1, 0, 0)
    end

  fun checkNotVoid (e : cst_elem) =
    if HtmlTables.isVoidElement (#lowerTag e) then
      docErr ("void-element-children", "Cannot modify children of void element <" ^ #rawTag e ^ ">")
    else ()

  fun escapeHtmlText (s : string) : string =
    Html.writeNode Html.defaultWriteConfig (Html.Text s)

  fun setText (d : doc, p : path, text : string) : doc =
    let
      val rootEl = requireRoot d
      fun editEl (e : cst_elem) : cst_elem =
        (checkNotVoid e;
         if isRawTextTag (#lowerTag e) andalso String.isSubstring ("</" ^ #lowerTag e) (asciiLower text) then
           docErr ("combinator-breakout", "Raw text content cannot contain '</" ^ #lowerTag e ^ "'")
         else ();
         case #freshNode e of
             SOME (Html.Element el) =>
               let
                 val el' : Html.element = {
                   ns = #ns el, tag = #tag el, attributes = #attributes el,
                   children = [Html.Text text], templateContent = #templateContent el
                 }
               in
                 {
                   origSpan = #origSpan e, headSpan = #headSpan e,
                   tagPrefixSpan = #tagPrefixSpan e, tailDelimSpan = #tailDelimSpan e,
                   closeSpan = #closeSpan e, rawTag = #rawTag e, lowerTag = #lowerTag e,
                   attrs = #attrs e, selfClosing = false,
                   openDirty = #openDirty e, childrenDirty = true,
                   children = #children e, freshNode = SOME (Html.Element el')
                 }
               end
           | _ =>
               let
                 val bodyText = if isRawTextTag (#lowerTag e) then text else escapeHtmlText text
                 val wasSelfClosing = #selfClosing e
               in
                 {
                   origSpan = #origSpan e, headSpan = #headSpan e,
                   tagPrefixSpan = #tagPrefixSpan e,
                   tailDelimSpan = if wasSelfClosing then NONE else #tailDelimSpan e,
                   closeSpan = #closeSpan e, rawTag = #rawTag e, lowerTag = #lowerTag e,
                   attrs = #attrs e, selfClosing = false,
                   openDirty = #openDirty e orelse wasSelfClosing, childrenDirty = true,
                   children = [CstLeaf {span = NONE, freshText = SOME bodyText, kind = LeafFresh}],
                   freshNode = NONE
                 }
               end)
    in
      case updateElemAtPath (rootEl, p, editEl) of
          NONE => docErr ("invalid-path", "Invalid HtmlDoc path")
        | SOME r' => withUpdatedRoot (d, r', 1, 0, 0)
    end

  fun appendChild (d : doc, p : path, node : Html.node) : doc =
    let
      val rootEl = requireRoot d
      fun editEl (e : cst_elem) : cst_elem =
        (checkNotVoid e;
         case #freshNode e of
             SOME (Html.Element el) =>
               let
                 val el' : Html.element =
                   case #templateContent el of
                       SOME tc => {ns = #ns el, tag = #tag el, attributes = #attributes el,
                                   children = #children el, templateContent = SOME (tc @ [node])}
                     | NONE => {ns = #ns el, tag = #tag el, attributes = #attributes el,
                                children = #children el @ [node], templateContent = NONE}
               in
                 {
                   origSpan = #origSpan e, headSpan = #headSpan e,
                   tagPrefixSpan = #tagPrefixSpan e, tailDelimSpan = #tailDelimSpan e,
                   closeSpan = #closeSpan e, rawTag = #rawTag e, lowerTag = #lowerTag e,
                   attrs = #attrs e, selfClosing = false,
                   openDirty = #openDirty e, childrenDirty = true,
                   children = #children e @ [mkFreshCstNode node],
                   freshNode = SOME (Html.Element el')
                 }
               end
           | _ =>
               let val wasSelfClosing = #selfClosing e in
                 {
                   origSpan = #origSpan e, headSpan = #headSpan e,
                   tagPrefixSpan = #tagPrefixSpan e,
                   tailDelimSpan = if wasSelfClosing then NONE else #tailDelimSpan e,
                   closeSpan = #closeSpan e, rawTag = #rawTag e, lowerTag = #lowerTag e,
                   attrs = #attrs e, selfClosing = false,
                   openDirty = #openDirty e orelse wasSelfClosing, childrenDirty = true,
                   children = #children e @ [mkFreshCstNode node],
                   freshNode = #freshNode e
                 }
               end)
    in
      case updateElemAtPath (rootEl, p, editEl) of
          NONE => docErr ("invalid-path", "Invalid HtmlDoc path")
        | SOME r' => withUpdatedRoot (d, r', 0, 1, 0)
    end

  fun prependChild (d : doc, p : path, node : Html.node) : doc =
    let
      val rootEl = requireRoot d
      fun editEl (e : cst_elem) : cst_elem =
        (checkNotVoid e;
         case #freshNode e of
             SOME (Html.Element el) =>
               let
                 val el' : Html.element =
                   case #templateContent el of
                       SOME tc => {ns = #ns el, tag = #tag el, attributes = #attributes el,
                                   children = #children el, templateContent = SOME (node :: tc)}
                     | NONE => {ns = #ns el, tag = #tag el, attributes = #attributes el,
                                children = node :: #children el, templateContent = NONE}
               in
                 {
                   origSpan = #origSpan e, headSpan = #headSpan e,
                   tagPrefixSpan = #tagPrefixSpan e, tailDelimSpan = #tailDelimSpan e,
                   closeSpan = #closeSpan e, rawTag = #rawTag e, lowerTag = #lowerTag e,
                   attrs = #attrs e, selfClosing = false,
                   openDirty = #openDirty e, childrenDirty = true,
                   children = mkFreshCstNode node :: #children e,
                   freshNode = SOME (Html.Element el')
                 }
               end
           | _ =>
               let val wasSelfClosing = #selfClosing e in
                 {
                   origSpan = #origSpan e, headSpan = #headSpan e,
                   tagPrefixSpan = #tagPrefixSpan e,
                   tailDelimSpan = if wasSelfClosing then NONE else #tailDelimSpan e,
                   closeSpan = #closeSpan e, rawTag = #rawTag e, lowerTag = #lowerTag e,
                   attrs = #attrs e, selfClosing = false,
                   openDirty = #openDirty e orelse wasSelfClosing, childrenDirty = true,
                   children = mkFreshCstNode node :: #children e,
                   freshNode = #freshNode e
                 }
               end)
    in
      case updateElemAtPath (rootEl, p, editEl) of
          NONE => docErr ("invalid-path", "Invalid HtmlDoc path")
        | SOME r' => withUpdatedRoot (d, r', 0, 1, 0)
    end

  fun insertAt (xs : 'a list, idx : int, v : 'a) : 'a list =
    if idx <= 0 then v :: xs
    else
      case xs of
          [] => [v]
        | x :: rest => x :: insertAt (rest, idx - 1, v)

  fun replaceAt (xs : 'a list, idx : int, v : 'a) : 'a list =
    case xs of
        [] => []
      | x :: rest => if idx = 0 then v :: rest else x :: replaceAt (rest, idx - 1, v)

  fun removeAt (xs : 'a list, idx : int) : 'a list =
    case xs of
        [] => []
      | x :: rest => if idx = 0 then rest else x :: removeAt (rest, idx - 1)

  fun insertBefore (d : doc, p : path, node : Html.node) : doc =
    if null p then docErr ("root-edit", "Cannot insertBefore the root element")
    else
      case updateParentOfPath (requireRoot d, p, fn (ks, i) => insertAt (ks, i, mkFreshCstNode node)) of
          NONE => docErr ("invalid-path", "Invalid HtmlDoc path")
        | SOME r' => withUpdatedRoot (d, r', 0, 1, 0)

  fun insertAfter (d : doc, p : path, node : Html.node) : doc =
    if null p then docErr ("root-edit", "Cannot insertAfter the root element")
    else
      case updateParentOfPath (requireRoot d, p, fn (ks, i) => insertAt (ks, i + 1, mkFreshCstNode node)) of
          NONE => docErr ("invalid-path", "Invalid HtmlDoc path")
        | SOME r' => withUpdatedRoot (d, r', 0, 1, 0)

  fun replaceNode (d : doc, p : path, node : Html.node) : doc =
    if null p then
      case node of
          Html.Element el =>
            let
              val r' : cst_elem = {
                origSpan = NONE, headSpan = NONE, tagPrefixSpan = NONE,
                tailDelimSpan = NONE, closeSpan = NONE,
                rawTag = #tag el, lowerTag = asciiLower (#tag el),
                attrs = [], selfClosing = false, openDirty = true,
                childrenDirty = true, children = [], freshNode = SOME node
              }
            in
              withUpdatedRoot (d, r', 1, 0, 0)
            end
        | _ => docErr ("root-edit", "Root element can only be replaced by an Html.Element")
    else
      case updateParentOfPath (requireRoot d, p, fn (ks, i) => replaceAt (ks, i, mkFreshCstNode node)) of
          NONE => docErr ("invalid-path", "Invalid HtmlDoc path")
        | SOME r' => withUpdatedRoot (d, r', 1, 0, 0)

  fun deleteNode (d : doc, p : path) : doc =
    if null p then docErr ("root-edit", "Cannot delete the root element")
    else
      case updateParentOfPath (requireRoot d, p, fn (ks, i) => removeAt (ks, i)) of
          NONE => docErr ("invalid-path", "Invalid HtmlDoc path")
        | SOME r' => withUpdatedRoot (d, r', 0, 0, 1)

  (* ---- Atomic file persistence ---- *)

  fun writeFile (path : string) (d : doc) : unit =
    FileIo.writeBytesAtomic (path, toBytes d)

  fun updateFile (cfg : HtmlConfig.config) (path : string) (f : doc -> doc) : diff_stats =
    let
      val d0 = parseFile cfg path
      val b0 = toBytes d0
      val d1 = f d0
      val b1 = toBytes d1
      val () = if b0 <> b1 then FileIo.writeBytesAtomic (path, b1) else ()
    in
      diffStats d1
    end
end
