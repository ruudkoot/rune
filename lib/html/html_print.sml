(* WHATWG HTML Living Standard section 13.3 serialization, Wadler-Lindig pretty printing,
   and html5lib test tree formatting. *)

structure HtmlPrint =
struct
  open HtmlDom

  type write_config = {
    escapeNbsp : bool,
    escapeNonAscii : bool,
    minimizeBooleanAttrs : bool,
    preservePreNewline : bool,
    scripting : bool
  }

  val defaultWriteConfig : write_config = {
    escapeNbsp = false,
    escapeNonAscii = false,
    minimizeBooleanAttrs = true,
    preservePreNewline = false,
    scripting = false
  }

  fun escapeText (cfg : write_config) (s : string) : string =
    let
      val n = String.size s
      fun loop (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else
          let val c = String.sub (s, i)
          in
            case c of
                #"&" => loop (i + 1, "&amp;" :: acc)
              | #"<" => loop (i + 1, "&lt;" :: acc)
              | #">" => loop (i + 1, "&gt;" :: acc)
              | _ =>
                  if #escapeNbsp cfg andalso i + 1 < n andalso ord c = 194 andalso ord (String.sub (s, i + 1)) = 160 then
                    loop (i + 2, "&nbsp;" :: acc)
                  else
                    loop (i + 1, str c :: acc)
          end
    in
      loop (0, [])
    end

  fun escapeAttrValue (cfg : write_config) (s : string) : string =
    let
      val n = String.size s
      fun loop (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else
          let val c = String.sub (s, i)
          in
            case c of
                #"&" => loop (i + 1, "&amp;" :: acc)
              | #"\"" => loop (i + 1, "&quot;" :: acc)
              | _ =>
                  if #escapeNbsp cfg andalso i + 1 < n andalso ord c = 194 andalso ord (String.sub (s, i + 1)) = 160 then
                    loop (i + 2, "&nbsp;" :: acc)
                  else
                    loop (i + 1, str c :: acc)
          end
    in
      loop (0, [])
    end

  fun attrNameStr (a : attribute) : string =
    case #prefix a of
        SOME p => p ^ ":" ^ #localName a
      | NONE => #localName a

  fun serializeAttr (cfg : write_config) (a : attribute) : string =
    let
      val name = attrNameStr a
      val v = #value a
    in
      if #minimizeBooleanAttrs cfg andalso HtmlTables.isBooleanAttr (#localName a) andalso (v = "" orelse v = #localName a) then
        " " ^ name
      else
        " " ^ name ^ "=\"" ^ escapeAttrValue cfg v ^ "\""
    end

  (* A comment serializes as `<!--s-->` after checking WHATWG section 13.1.2/13.2.5.42 breakout rules. *)
  fun serializeComment (s : string) : string =
    if String.isPrefix ">" s
       orelse String.isPrefix "->" s
       orelse String.isSubstring "<!--" s
       orelse String.isSubstring "-->" s
       orelse String.isSubstring "--!>" s
       orelse String.isSuffix "<!-" s
    then
      raise HtmlPos.HtmlError {
        category = HtmlPos.Serialization,
        code = "combinator-breakout",
        message = "HTML comment contains illegal sequence",
        span = HtmlPos.emptySpan,
        context = NONE
      }
    else
      "<!--" ^ s ^ "-->"

  (* A processing instruction serializes as `<?target data?>` (WHATWG 13.3). *)
  fun serializePi ({target, data} : processing_instruction) : string =
    "<?" ^ target ^ " " ^ data ^ "?>"

  fun serializeElement (cfg : write_config) (el : element) : string =
    let
      val tag = #tag el
      val attrsStr = String.concat (List.map (serializeAttr cfg) (#attributes el))
      val isVoid = (#ns el = HtmlNs andalso HtmlTables.isVoidElement tag)
    in
      if isVoid then
        "<" ^ tag ^ attrsStr ^ ">"
      else
        let
          val rawContent = (#ns el = HtmlNs andalso (HtmlTables.isRawTextElement tag orelse HtmlTables.isScriptElement tag orelse HtmlTables.isPlaintextElement tag))
          val childrenToSerialize =
            if #ns el = HtmlNs andalso tag = "template" then
              case #templateContent el of
                  SOME tchildren => tchildren
                | NONE => #children el
            else
              #children el
          fun serChild (Text s) = if rawContent then s else escapeText cfg s
            | serChild (Comment s) = serializeComment s
            | serChild (ProcessingInstruction pi) = serializePi pi
            | serChild (Element cel) = serializeElement cfg cel
          val body = String.concat (List.map serChild childrenToSerialize)
        in
          "<" ^ tag ^ attrsStr ^ ">" ^ body ^ "</" ^ tag ^ ">"
        end
    end

  fun serializeNode (cfg : write_config) (n : node) : string =
    case n of
        Text s => escapeText cfg s
      | Comment s => serializeComment s
      | ProcessingInstruction pi => serializePi pi
      | Element el => serializeElement cfg el

  fun serializeDoctype (dt : doctype) : string =
    let
      val name = Option.getOpt (#name dt, "html")
      val pub = #publicId dt
      val sys = #systemId dt
    in
      case (pub, sys) of
          (SOME p, SOME s) => "<!DOCTYPE " ^ name ^ " PUBLIC \"" ^ p ^ "\" \"" ^ s ^ "\">"
        | (SOME p, NONE) => "<!DOCTYPE " ^ name ^ " PUBLIC \"" ^ p ^ "\">"
        | (NONE, SOME s) => "<!DOCTYPE " ^ name ^ " SYSTEM \"" ^ s ^ "\">"
        | (NONE, NONE) => "<!DOCTYPE " ^ name ^ ">"
    end

  fun serializeDocNode (cfg : write_config) (dn : doc_node) : string =
    case dn of
        DocDoctype dt => serializeDoctype dt
      | DocComment s => serializeComment s
      | DocProcessingInstruction pi => serializePi pi
      | DocElement el => serializeElement cfg el

  fun write (cfg : write_config) (doc : document) : string =
    String.concat (List.map (serializeDocNode cfg) (#nodes doc))

  fun toString (doc : document) : string =
    write defaultWriteConfig doc

  fun writeBytes (cfg : write_config, enc : WhatwgEncoding.encoding) (doc : document) : Word8Vector.vector =
    WhatwgEncoding.encodeString (enc, WhatwgEncoding.EncodeHtmlNumeric, write cfg doc)

  fun toBytes (doc : document) : Word8Vector.vector =
    writeBytes (defaultWriteConfig, #encoding doc) doc

  fun writeFile (cfg : write_config) (path : string) (doc : document) : unit =
    FileIo.writeBytesAtomic (path, writeBytes (cfg, #encoding doc) doc)

  fun writeElement (cfg : write_config) (el : element) : string =
    serializeElement cfg el

  fun writeNode (cfg : write_config) (n : node) : string =
    serializeNode cfg n

  fun writeFragment (cfg : write_config) (nodes : node list) : string =
    String.concat (List.map (serializeNode cfg) nodes)

  fun writeTo (cfg : write_config, out : TextIO.outstream, doc : document) : unit =
    TextIO.output (out, write cfg doc)

  (* ---- Wadler-Lindig Pretty Printing ---- *)

  datatype role =
      TagRole
    | AttrNameRole
    | AttrValueRole
    | CommentRole
    | ProcessingInstructionRole
    | DoctypeRole
    | RawTextRole

  type pretty_config = {
    indent : int,
    escapeNbsp : bool,
    minimizeBooleanAttrs : bool,
    trimIgnorableWhitespace : bool
  }

  val defaultPrettyConfig : pretty_config = {
    indent = 2,
    escapeNbsp = false,
    minimizeBooleanAttrs = true,
    trimIgnorableWhitespace = true
  }

  fun toDoc (cfg : pretty_config) (doc : document) : role Pretty.doc =
    let
      val wcfg : write_config = {
        escapeNbsp = #escapeNbsp cfg,
        escapeNonAscii = false,
        minimizeBooleanAttrs = #minimizeBooleanAttrs cfg,
        preservePreNewline = false,
        scripting = false
      }

      fun isWhitespaceSensitive tag =
        case HtmlTables.lowerStr tag of
            "pre" => true
          | "textarea" => true
          | "script" => true
          | "style" => true
          | "xmp" => true
          | "plaintext" => true
          | "listing" => true
          | _ => false

      fun isRawTextTag tag =
        HtmlTables.isRawTextElement tag orelse HtmlTables.isScriptElement tag orelse HtmlTables.isPlaintextElement tag

      fun isInlineTag tag =
        case HtmlTables.lowerStr tag of
            "a" => true
          | "abbr" => true
          | "b" => true
          | "bdi" => true
          | "bdo" => true
          | "br" => true
          | "cite" => true
          | "code" => true
          | "data" => true
          | "dfn" => true
          | "em" => true
          | "i" => true
          | "kbd" => true
          | "mark" => true
          | "q" => true
          | "rp" => true
          | "rt" => true
          | "ruby" => true
          | "s" => true
          | "samp" => true
          | "small" => true
          | "span" => true
          | "strong" => true
          | "sub" => true
          | "sup" => true
          | "time" => true
          | "u" => true
          | "var" => true
          | "wbr" => true
          | "img" => true
          | "input" => true
          | "label" => true
          | "button" => true
          | _ => false

      fun isBlockContainer tag =
        case HtmlTables.lowerStr tag of
            "html" => true
          | "head" => true
          | "body" => true
          | "div" => true
          | "section" => true
          | "article" => true
          | "aside" => true
          | "nav" => true
          | "header" => true
          | "footer" => true
          | "main" => true
          | "ul" => true
          | "ol" => true
          | "dl" => true
          | "table" => true
          | "thead" => true
          | "tbody" => true
          | "tfoot" => true
          | "tr" => true
          | "template" => true
          | "form" => true
          | "fieldset" => true
          | "blockquote" => true
          | "figure" => true
          | _ => false

      fun isAllSpace s =
        let
          val n = String.size s
          fun loop i =
            if i >= n then true
            else
              let val c = String.sub (s, i)
              in
                if c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\012" then
                  loop (i + 1)
                else false
              end
        in
          loop 0
        end

      fun docAttr (a : attribute) : role Pretty.doc =
        let
          val name = attrNameStr a
          val v = #value a
        in
          if #minimizeBooleanAttrs cfg andalso HtmlTables.isBooleanAttr (#localName a) andalso (v = "" orelse v = #localName a) then
            Pretty.concat [Pretty.text " ", Pretty.annotate (AttrNameRole, Pretty.text name)]
          else
            Pretty.concat [
              Pretty.text " ",
              Pretty.annotate (AttrNameRole, Pretty.text name),
              Pretty.text "=\"",
              Pretty.annotate (AttrValueRole, Pretty.text (escapeAttrValue wcfg v)),
              Pretty.text "\""
            ]
        end

      fun docElement (preserveIn : bool, el : element) : role Pretty.doc =
        let
          val tag = #tag el
          val attrsDocs = List.map docAttr (#attributes el)
          val openTag = Pretty.concat [
            Pretty.annotate (TagRole, Pretty.text ("<" ^ tag)),
            Pretty.concat attrsDocs,
            Pretty.annotate (TagRole, Pretty.text ">")
          ]
          val isVoid = (#ns el = HtmlNs andalso HtmlTables.isVoidElement tag)
        in
          if isVoid then openTag
          else
            let
              val closeTag = Pretty.annotate (TagRole, Pretty.text ("</" ^ tag ^ ">"))
              val isRaw = (#ns el = HtmlNs andalso isRawTextTag tag)
              val preserve = preserveIn orelse isWhitespaceSensitive tag
              val children =
                if #ns el = HtmlNs andalso tag = "template" then
                  case #templateContent el of
                      SOME tchildren => tchildren
                    | NONE => #children el
                else #children el
            in
              if List.null children then
                Pretty.concat [openTag, closeTag]
              else if preserve then
                Pretty.concat [
                  openTag,
                  Pretty.concat (List.map (docNode (true, isRaw)) children),
                  closeTag
                ]
              else
                let
                  val hasNonWsText =
                    List.exists (fn Text s => not (isAllSpace s) | _ => false) children
                  val hasInlineChild =
                    List.exists (fn Element cel => isInlineTag (#tag cel) | _ => false) children
                  val canIndent =
                    isBlockContainer tag andalso not hasNonWsText andalso not hasInlineChild
                in
                  if canIndent then
                    let
                      val kept =
                        if #trimIgnorableWhitespace cfg then
                          List.filter (fn Text s => not (isAllSpace s) | _ => true) children
                        else children
                    in
                      if List.null kept then
                        Pretty.concat [openTag, closeTag]
                      else
                        let
                          val childDocs = List.map (fn c => Pretty.concat [Pretty.hardline, docNode (false, false) c]) kept
                        in
                          Pretty.concat [
                            openTag,
                            Pretty.nest (#indent cfg) (Pretty.concat childDocs),
                            Pretty.hardline,
                            closeTag
                          ]
                        end
                    end
                  else
                    Pretty.concat [
                      openTag,
                      Pretty.concat (List.map (docNode (false, false)) children),
                      closeTag
                    ]
                end
            end
        end

      and docNode (preserve : bool, inRaw : bool) (n : node) : role Pretty.doc =
        case n of
            Text s =>
              if inRaw then
                Pretty.annotate (RawTextRole, Pretty.text s)
              else
                Pretty.text (escapeText wcfg s)
          | Comment s =>
              Pretty.annotate (CommentRole, Pretty.text (serializeComment s))
          | ProcessingInstruction pi =>
              Pretty.annotate (ProcessingInstructionRole, Pretty.text (serializePi pi))
          | Element el =>
              docElement (preserve, el)

      fun docTopNode (dn : doc_node) : role Pretty.doc =
        case dn of
            DocDoctype dt =>
              Pretty.annotate (DoctypeRole, Pretty.text (serializeDoctype dt))
          | DocComment s =>
              Pretty.annotate (CommentRole, Pretty.text (serializeComment s))
          | DocProcessingInstruction pi =>
              Pretty.annotate (ProcessingInstructionRole, Pretty.text (serializePi pi))
          | DocElement el =>
              docElement (false, el)

      val topDocs = List.map docTopNode (#nodes doc)
      fun joinDocs [] = Pretty.empty
        | joinDocs [d] = d
        | joinDocs (d :: ds) = Pretty.concat [d, Pretty.hardline, joinDocs ds]
    in
      joinDocs topDocs
    end

  fun prettyWith (cfg : pretty_config) (width : int) (doc : document) : string =
    Pretty.render width (toDoc cfg doc)

  fun pretty (width : int) (doc : document) : string =
    prettyWith defaultPrettyConfig width doc

  (* ---- Conformance Dump (html5lib-tests format) ---- *)

  fun indentPrefix (depth : int) : string =
    "| " ^ CharVector.tabulate (depth * 2, fn _ => #" ")

  fun sortStrings [] : string list = []
    | sortStrings [x] = [x]
    | sortStrings xs =
        let
          fun split ([], l1, l2) = (l1, l2)
            | split ([x], l1, l2) = (x :: l1, l2)
            | split (x :: y :: rest, l1, l2) = split (rest, x :: l1, y :: l2)
          val (left, right) = split (xs, [], [])
          fun merge ([], ys) = ys
            | merge (xs, []) = xs
            | merge (x :: xs, y :: ys) =
                if String.<= (x, y) then x :: merge (xs, y :: ys)
                else y :: merge (x :: xs, ys)
        in
          merge (sortStrings left, sortStrings right)
        end

  fun dumpNode (depth : int) (n : node) : string list =
    case n of
        Text s =>
          [indentPrefix depth ^ "\"" ^ s ^ "\"\n"]
      | Comment s =>
          [indentPrefix depth ^ "<!-- " ^ s ^ " -->\n"]
      | ProcessingInstruction {target, data} =>
          [indentPrefix depth ^ "<?" ^ target ^ " " ^ data ^ ">\n"]
      | Element el =>
          dumpElement depth el

  and dumpElement (depth : int) (el : element) : string list =
    let
      val prefix = indentPrefix depth
      val tagLine =
        case #ns el of
            HtmlNs => prefix ^ "<" ^ #tag el ^ ">\n"
          | SvgNs => prefix ^ "<svg " ^ #tag el ^ ">\n"
          | MathMlNs => prefix ^ "<math " ^ #tag el ^ ">\n"

      val attrIndent = indentPrefix (depth + 1)
      fun formatAttr (a : attribute) =
        let
          val name =
            case #ns a of
                XlinkNs => "xlink " ^ #localName a
              | XmlNs => "xml " ^ #localName a
              | XmlnsNs =>
                  (case #prefix a of
                       SOME _ => "xmlns " ^ #localName a
                     | NONE => "xmlns")
              | NoNs => #localName a
        in
          attrIndent ^ name ^ "=\"" ^ #value a ^ "\"\n"
        end

      (* Sort attributes lexicographically by formatted string *)
      val sortedAttrs = sortStrings (List.map formatAttr (#attributes el))

      val childrenLines =
        case #templateContent el of
            SOME tcontent =>
              let
                val contentLine = [indentPrefix (depth + 1) ^ "content\n"]
                val contentChildren = List.concat (List.map (dumpNode (depth + 2)) tcontent)
              in
                contentLine @ contentChildren
              end
          | NONE =>
              List.concat (List.map (dumpNode (depth + 1)) (#children el))
    in
      tagLine :: sortedAttrs @ childrenLines
    end

  fun dumpDocNode (depth : int) (dn : doc_node) : string list =
    case dn of
        DocDoctype dt =>
          let
            val name = Option.getOpt (#name dt, "")
            val pub = #publicId dt
            val sys = #systemId dt
            val s =
              case (pub, sys) of
                  (NONE, NONE) => "<!DOCTYPE " ^ name ^ ">"
                | (SOME p, SOME sy) => "<!DOCTYPE " ^ name ^ " \"" ^ p ^ "\" \"" ^ sy ^ "\">"
                | (SOME p, NONE) => "<!DOCTYPE " ^ name ^ " \"" ^ p ^ "\" \"\">"
                | (NONE, SOME sy) => "<!DOCTYPE " ^ name ^ " \"\" \"" ^ sy ^ "\">"
          in
            [indentPrefix depth ^ s ^ "\n"]
          end
      | DocComment s =>
          [indentPrefix depth ^ "<!-- " ^ s ^ " -->\n"]
      | DocProcessingInstruction {target, data} =>
          [indentPrefix depth ^ "<?" ^ target ^ " " ^ data ^ ">\n"]
      | DocElement el =>
          dumpElement depth el

  fun html5libTreeFormat (doc : document) : string =
    String.concat (List.concat (List.map (dumpDocNode 0) (#nodes doc)))

  fun html5libFragmentFormat (nodes : node list) : string =
    String.concat (List.concat (List.map (dumpNode 0) nodes))
end
