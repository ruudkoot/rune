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
    HtmlTables.escapeTextWith {escapeNbsp = #escapeNbsp cfg, escapeNonAscii = #escapeNonAscii cfg} s

  fun escapeAttrValue (cfg : write_config) (s : string) : string =
    HtmlTables.escapeAttrWith {escapeNbsp = #escapeNbsp cfg, escapeNonAscii = #escapeNonAscii cfg} s

  fun attrNameStr (a : attribute) : string =
    case #prefix a of
        SOME p => p ^ ":" ^ #localName a
      | NONE => #localName a

  fun pushAttr (cfg : write_config, buf : CharBuf.t, a : attribute) : unit =
    let
      val name = attrNameStr a
      val v = #value a
    in
      if #minimizeBooleanAttrs cfg
         andalso #ns a = NoNs
         andalso HtmlTables.isBooleanAttr (#localName a)
         andalso (v = "" orelse HtmlTables.lowerStr v = HtmlTables.lowerStr (#localName a)) then
        (CharBuf.pushChar (buf, #" "); CharBuf.pushString (buf, name))
      else
        (CharBuf.pushChar (buf, #" ");
         CharBuf.pushString (buf, name);
         CharBuf.pushString (buf, "=\"");
         CharBuf.pushString (buf, escapeAttrValue cfg v);
         CharBuf.pushChar (buf, #"\""))
    end

  (* A comment serializes as `<!--s-->` after checking WHATWG section 13.1.2/13.2.5.42 breakout rules. *)
  fun serializeComment (s : string) : string =
    if not (HtmlTables.isSafeCommentText s) then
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

  fun isPreNewlineTag (tag : string) : bool =
    case HtmlTables.lowerStr tag of
        "pre" => true
      | "textarea" => true
      | "listing" => true
      | _ => false

  fun isRawSerialTag (cfg : write_config, ns : namespace, tag : string) : bool =
    ns = HtmlNs andalso
    (HtmlTables.isRawTextElement tag
     orelse HtmlTables.isScriptElement tag
     orelse HtmlTables.isPlaintextElement tag
     orelse (#scripting cfg andalso HtmlTables.lowerStr tag = "noscript"))

  datatype ser_task =
      SerNodes of bool * node list
    | SerEndTag of string

  fun serializeInto (cfg : write_config, buf : CharBuf.t, initTasks : ser_task list) : unit =
    let
      fun loop [] = ()
        | loop (SerEndTag tag :: rest) =
            (CharBuf.pushString (buf, "</");
             CharBuf.pushString (buf, tag);
             CharBuf.pushChar (buf, #">");
             loop rest)
        | loop (SerNodes (_, []) :: rest) = loop rest
        | loop (SerNodes (rawContent, n :: more) :: rest) =
            let
              val rest' = if List.null more then rest else SerNodes (rawContent, more) :: rest
            in
              case n of
                  Text s =>
                    (CharBuf.pushString (buf, if rawContent then s else escapeText cfg s);
                     loop rest')
                | Comment s =>
                    (CharBuf.pushString (buf, serializeComment s);
                     loop rest')
                | ProcessingInstruction pi =>
                    (CharBuf.pushString (buf, serializePi pi);
                     loop rest')
                | Element el =>
                    let
                      val tag = #tag el
                      val isVoid = (#ns el = HtmlNs andalso HtmlTables.isSerialVoidElement tag)
                    in
                      CharBuf.pushChar (buf, #"<");
                      CharBuf.pushString (buf, tag);
                      List.app (fn a => pushAttr (cfg, buf, a)) (#attributes el);
                      CharBuf.pushChar (buf, #">");
                      if isVoid then
                        loop rest'
                      else
                        let
                          val childRaw = isRawSerialTag (cfg, #ns el, tag)
                          val childrenToSerialize =
                            if #ns el = HtmlNs andalso tag = "template" then
                              case #templateContent el of
                                  SOME tchildren => tchildren
                                | NONE => #children el
                            else
                              #children el
                          val () =
                            if #preservePreNewline cfg andalso #ns el = HtmlNs andalso isPreNewlineTag tag then
                              case childrenToSerialize of
                                  Text s :: _ =>
                                    if String.isPrefix "\n" s then CharBuf.pushChar (buf, #"\n") else ()
                                | _ => ()
                            else ()
                        in
                          loop (SerNodes (childRaw, childrenToSerialize) :: SerEndTag tag :: rest')
                        end
                    end
            end
    in
      loop initTasks
    end

  fun serializeElement (cfg : write_config) (el : element) : string =
    let
      val buf = CharBuf.new 128
    in
      serializeInto (cfg, buf, [SerNodes (false, [Element el])]);
      CharBuf.toString buf
    end

  fun serializeNode (cfg : write_config) (n : node) : string =
    let
      val buf = CharBuf.new 64
    in
      serializeInto (cfg, buf, [SerNodes (false, [n])]);
      CharBuf.toString buf
    end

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

  fun write (cfg : write_config) (doc : document) : string =
    let
      val buf = CharBuf.new 256
      fun pushDocNode dn =
        case dn of
            DocDoctype dt => CharBuf.pushString (buf, serializeDoctype dt)
          | DocComment s => CharBuf.pushString (buf, serializeComment s)
          | DocProcessingInstruction pi => CharBuf.pushString (buf, serializePi pi)
          | DocElement el => serializeInto (cfg, buf, [SerNodes (false, [Element el])])
    in
      List.app pushDocNode (#nodes doc);
      CharBuf.toString buf
    end

  fun toString (doc : document) : string =
    write defaultWriteConfig doc

  fun writeBytes (cfg : write_config, enc : Encoding.scheme) (doc : document) : Word8Vector.vector =
    Encoding.encodeStringWith (enc, Encoding.EncodeHtmlNumeric, write cfg doc)

  fun toBytes (doc : document) : Word8Vector.vector =
    writeBytes (defaultWriteConfig, #encoding doc) doc

  fun writeFile (cfg : write_config) (path : string) (doc : document) : unit =
    FileIo.writeBytesAtomic (path, writeBytes (cfg, #encoding doc) doc)

  fun writeElement (cfg : write_config) (el : element) : string =
    serializeElement cfg el

  fun writeNode (cfg : write_config) (n : node) : string =
    serializeNode cfg n

  fun writeFragment (cfg : write_config) (nodes : node list) : string =
    let
      val buf = CharBuf.new 128
    in
      serializeInto (cfg, buf, [SerNodes (false, nodes)]);
      CharBuf.toString buf
    end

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
          if #minimizeBooleanAttrs cfg
             andalso #ns a = NoNs
             andalso HtmlTables.isBooleanAttr (#localName a)
             andalso (v = "" orelse HtmlTables.lowerStr v = HtmlTables.lowerStr (#localName a)) then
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

      datatype doc_frame =
          DocFrame of {
            openTag : role Pretty.doc,
            closeTag : role Pretty.doc,
            indented : bool,
            preserve : bool,
            inRaw : bool,
            pending : node list,
            doneRev : role Pretty.doc list
          }

      fun docElement (initPreserve : bool, rootEl : element) : role Pretty.doc =
        let
          fun attach (d : role Pretty.doc, []) = d
            | attach (d, DocFrame f :: rest) =
                step (DocFrame {
                  openTag = #openTag f, closeTag = #closeTag f,
                  indented = #indented f, preserve = #preserve f, inRaw = #inRaw f,
                  pending = #pending f, doneRev = d :: #doneRev f
                } :: rest)

          and enterElem (preserveIn : bool, el : element, frames : doc_frame list) : role Pretty.doc =
            let
              val tag = #tag el
              val attrsDocs = List.map docAttr (#attributes el)
              val openTag = Pretty.concat [
                Pretty.annotate (TagRole, Pretty.text ("<" ^ tag)),
                Pretty.concat attrsDocs,
                Pretty.annotate (TagRole, Pretty.text ">")
              ]
              val isVoid = (#ns el = HtmlNs andalso HtmlTables.isSerialVoidElement tag)
            in
              if isVoid then attach (openTag, frames)
              else
                let
                  val closeTag = Pretty.annotate (TagRole, Pretty.text ("</" ^ tag ^ ">"))
                  val isRaw = (#ns el = HtmlNs andalso isRawTextTag tag)
                  val preserve = preserveIn orelse isWhitespaceSensitive tag orelse isRaw
                  val children =
                    if #ns el = HtmlNs andalso tag = "template" then
                      case #templateContent el of
                          SOME tchildren => tchildren
                        | NONE => #children el
                    else #children el
                in
                  if List.null children then
                    attach (Pretty.concat [openTag, closeTag], frames)
                  else if preserve then
                    step (DocFrame {
                      openTag = openTag, closeTag = closeTag,
                      indented = false, preserve = true, inRaw = isRaw,
                      pending = children, doneRev = []
                    } :: frames)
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
                            attach (Pretty.concat [openTag, closeTag], frames)
                          else
                            step (DocFrame {
                              openTag = openTag, closeTag = closeTag,
                              indented = true, preserve = false, inRaw = false,
                              pending = kept, doneRev = []
                            } :: frames)
                        end
                      else
                        step (DocFrame {
                          openTag = openTag, closeTag = closeTag,
                          indented = false, preserve = false, inRaw = false,
                          pending = children, doneRev = []
                        } :: frames)
                    end
                end
            end

          and step [] = Pretty.empty
            | step (DocFrame f :: rest) =
                case #pending f of
                    [] =>
                      let
                        val docs = List.rev (#doneRev f)
                        val elemDoc =
                          if #indented f then
                            let
                              val childDocs = List.map (fn c => Pretty.concat [Pretty.hardline, c]) docs
                            in
                              Pretty.concat [
                                #openTag f,
                                Pretty.nest (#indent cfg) (Pretty.concat childDocs),
                                Pretty.hardline,
                                #closeTag f
                              ]
                            end
                          else
                            Pretty.concat [
                              #openTag f,
                              Pretty.concat docs,
                              #closeTag f
                            ]
                      in
                        attach (elemDoc, rest)
                      end
                  | n :: more =>
                      let
                        val frame' = DocFrame {
                          openTag = #openTag f, closeTag = #closeTag f,
                          indented = #indented f, preserve = #preserve f, inRaw = #inRaw f,
                          pending = more, doneRev = #doneRev f
                        }
                      in
                        case n of
                            Text s =>
                              let
                                val d =
                                  if #inRaw f then Pretty.annotate (RawTextRole, Pretty.text s)
                                  else Pretty.text (escapeText wcfg s)
                              in
                                attach (d, frame' :: rest)
                              end
                          | Comment s =>
                              attach (Pretty.annotate (CommentRole, Pretty.text (serializeComment s)), frame' :: rest)
                          | ProcessingInstruction pi =>
                              attach (Pretty.annotate (ProcessingInstructionRole, Pretty.text (serializePi pi)), frame' :: rest)
                          | Element cel =>
                              enterElem (#preserve f, cel, frame' :: rest)
                      end
        in
          enterElem (initPreserve, rootEl, [])
        end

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

  fun pushIndent (buf : CharBuf.t, depth : int) : unit =
    let
      val () = CharBuf.pushString (buf, "| ")
      fun spaces 0 = ()
        | spaces k = (CharBuf.pushString (buf, "  "); spaces (k - 1))
    in
      spaces depth
    end

  fun dumpNodesInto (buf : CharBuf.t, initStack : (int * node list) list) : unit =
    let
      fun formatAttrName (a : attribute) =
        case #ns a of
            XlinkNs => "xlink " ^ #localName a
          | XmlNs => "xml " ^ #localName a
          | XmlnsNs =>
              (case #prefix a of
                   SOME _ => "xmlns " ^ #localName a
                 | NONE => "xmlns")
          | NoNs => #localName a

      fun loop [] = ()
        | loop ((_, []) :: rest) = loop rest
        | loop ((depth, n :: more) :: rest) =
            let
              val rest' = if List.null more then rest else (depth, more) :: rest
            in
              case n of
                  Text s =>
                    (pushIndent (buf, depth);
                     CharBuf.pushChar (buf, #"\"");
                     CharBuf.pushString (buf, s);
                     CharBuf.pushString (buf, "\"\n");
                     loop rest')
                | Comment s =>
                    (pushIndent (buf, depth);
                     CharBuf.pushString (buf, "<!-- ");
                     CharBuf.pushString (buf, s);
                     CharBuf.pushString (buf, " -->\n");
                     loop rest')
                | ProcessingInstruction {target, data} =>
                    (pushIndent (buf, depth);
                     CharBuf.pushString (buf, "<?");
                     CharBuf.pushString (buf, target);
                     CharBuf.pushChar (buf, #" ");
                     CharBuf.pushString (buf, data);
                     CharBuf.pushString (buf, ">\n");
                     loop rest')
                | Element el =>
                    let
                      val () = pushIndent (buf, depth)
                      val () =
                        case #ns el of
                            HtmlNs => (CharBuf.pushChar (buf, #"<"); CharBuf.pushString (buf, #tag el); CharBuf.pushString (buf, ">\n"))
                          | SvgNs => (CharBuf.pushString (buf, "<svg "); CharBuf.pushString (buf, #tag el); CharBuf.pushString (buf, ">\n"))
                          | MathMlNs => (CharBuf.pushString (buf, "<math "); CharBuf.pushString (buf, #tag el); CharBuf.pushString (buf, ">\n"))
                      val formattedAttrs =
                        ListSort.sort String.compare
                          (List.map (fn a => formatAttrName a ^ "=\"" ^ #value a ^ "\"") (#attributes el))
                      val () =
                        List.app (fn line =>
                          (pushIndent (buf, depth + 1);
                           CharBuf.pushString (buf, line);
                           CharBuf.pushChar (buf, #"\n"))) formattedAttrs
                    in
                      case #templateContent el of
                          SOME tcontent =>
                            (pushIndent (buf, depth + 1);
                             CharBuf.pushString (buf, "content\n");
                             loop ((depth + 2, tcontent) :: rest'))
                        | NONE =>
                            loop ((depth + 1, #children el) :: rest')
                    end
            end
    in
      loop initStack
    end

  fun html5libTreeFormat (doc : document) : string =
    let
      val buf = CharBuf.new 256
      fun dumpDocNode dn =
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
                pushIndent (buf, 0);
                CharBuf.pushString (buf, s);
                CharBuf.pushChar (buf, #"\n")
              end
          | DocComment s =>
              (pushIndent (buf, 0);
               CharBuf.pushString (buf, "<!-- ");
               CharBuf.pushString (buf, s);
               CharBuf.pushString (buf, " -->\n"))
          | DocProcessingInstruction {target, data} =>
              (pushIndent (buf, 0);
               CharBuf.pushString (buf, "<?");
               CharBuf.pushString (buf, target);
               CharBuf.pushChar (buf, #" ");
               CharBuf.pushString (buf, data);
               CharBuf.pushString (buf, ">\n"))
          | DocElement el =>
              dumpNodesInto (buf, [(0, [Element el])])
    in
      List.app dumpDocNode (#nodes doc);
      CharBuf.toString buf
    end

  fun html5libFragmentFormat (nodes : node list) : string =
    let
      val buf = CharBuf.new 128
    in
      dumpNodesInto (buf, [(0, nodes)]);
      CharBuf.toString buf
    end
end
