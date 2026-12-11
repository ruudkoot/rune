(* Tree construction conforming to WHATWG HTML Living Standard §13.2.6 & §13.4.
   Uses an indexed node arena during parsing, frozen to immutable HtmlDom.document. *)

structure HtmlTree =
struct
  open HtmlDom

  type node_id = int

  datatype arena_entry =
      AE_Doc of {
        quirks : quirks_mode ref,
        children : node_id list ref
      }
    | AE_Element of {
        ns : namespace,
        tag : string,
        attributes : attribute list ref,
        children : node_id list ref,
        templateContent : node_id list ref option
      }
    | AE_Text of string ref
    | AE_Comment of string
    | AE_Doctype of doctype

  datatype insertion_mode =
      Initial
    | BeforeHtml
    | BeforeHead
    | InHead
    | InHeadNoscript
    | AfterHead
    | InBody
    | TextMode
    | InTable
    | InTableText
    | InCaption
    | InColumnGroup
    | InTableBody
    | InRow
    | InCell
    | InSelect
    | InSelectInTable
    | InTemplate
    | AfterBody
    | InFrameset
    | AfterFrameset
    | AfterAfterBody
    | AfterAfterFrameset

  datatype format_entry =
      Entry of node_id * HtmlStream.raw_attr list
    | Marker

  type tree_builder = {
    cfg : HtmlConfig.config,
    arena : arena_entry array ref,
    arenaCount : int ref,
    docId : node_id,
    mode : insertion_mode ref,
    origMode : insertion_mode ref,
    openStack : node_id list ref,
    activeFormatting : format_entry list ref,
    templateModes : insertion_mode list ref,
    headId : node_id option ref,
    formId : node_id option ref,
    fosterParenting : bool ref,
    framesetOk : bool ref,
    pendingTableText : string list ref,
    errors : HtmlPos.error list ref
  }

  val dummySpan : HtmlPos.span = {
    source = NONE,
    startPos = HtmlPos.start,
    endPos = HtmlPos.start
  }

  fun newArena () =
    let
      val initSize = 64
      val dummy = AE_Comment ""
      val arr = Array.array (initSize, dummy)
    in
      (ref arr, ref 0)
    end

  fun allocNode (tb : tree_builder, entry : arena_entry) : node_id =
    let
      val arrRef = #arena tb
      val countRef = #arenaCount tb
      val id = !countRef
      val len = Array.length (!arrRef)
    in
      if id >= len then
        let
          val newLen = len * 2
          val newArr = Array.array (newLen, entry)
          val () = Array.copy {src = !arrRef, dst = newArr, di = 0}
        in
          arrRef := newArr;
          Array.update (!arrRef, id, entry);
          countRef := id + 1;
          id
        end
      else
        (Array.update (!arrRef, id, entry);
         countRef := id + 1;
         id)
    end

  fun getNode (tb : tree_builder, id : node_id) : arena_entry =
    Array.sub (!(#arena tb), id)

  fun currentElement (tb : tree_builder) : node_id =
    case !(#openStack tb) of
        x :: _ => x
      | [] => #docId tb

  fun addError (tb : tree_builder, code : string, msg : string) =
    let
      val err : HtmlPos.error = {
        category = HtmlPos.TreeBuild,
        code = code,
        message = msg,
        span = dummySpan
      }
    in
      #errors tb := err :: !(#errors tb)
    end

  fun rawAttrToAttribute (raw : HtmlStream.raw_attr) : attribute =
    let
      val name = #name raw
      val v = #value raw
    in
      if String.isPrefix "xml:" name then
        {ns = XmlNs, prefix = SOME "xml", localName = String.extract (name, 4, NONE), value = v}
      else if name = "xmlns" then
        {ns = XmlnsNs, prefix = NONE, localName = "xmlns", value = v}
      else if String.isPrefix "xmlns:" name then
        {ns = XmlnsNs, prefix = SOME "xmlns", localName = String.extract (name, 6, NONE), value = v}
      else if String.isPrefix "xlink:" name then
        {ns = XlinkNs, prefix = SOME "xlink", localName = String.extract (name, 6, NONE), value = v}
      else
        {ns = NoNs, prefix = NONE, localName = name, value = v}
    end

  fun getChildrenRef (tb : tree_builder, id : node_id) : node_id list ref =
    case getNode (tb, id) of
        AE_Doc {children, ...} => children
      | AE_Element {children, templateContent, ...} =>
          (case templateContent of
               SOME tref => tref
             | NONE => children)
      | _ => ref []

  fun appendChild (tb : tree_builder, parentId : node_id, childId : node_id) =
    let
      val chRef = getChildrenRef (tb, parentId)
    in
      chRef := !chRef @ [childId]
    end

  fun insertBefore (tb : tree_builder, parentId : node_id, childId : node_id, siblingId : node_id) =
    let
      val chRef = getChildrenRef (tb, parentId)
      fun splice [] = [childId]
        | splice (x :: xs) =
            if x = siblingId then childId :: x :: xs
            else x :: splice xs
    in
      chRef := splice (!chRef)
    end

  fun removeChild (tb : tree_builder, parentId : node_id, childId : node_id) =
    let
      val chRef = getChildrenRef (tb, parentId)
    in
      chRef := List.filter (fn x => x <> childId) (!chRef)
    end

  fun findParent (tb : tree_builder, childId : node_id) : node_id option =
    let
      val count = !(#arenaCount tb)
      fun loop i =
        if i >= count then NONE
        else
          let
            val chRef = getChildrenRef (tb, i)
          in
            if List.exists (fn x => x = childId) (!chRef) then SOME i
            else loop (i + 1)
          end
    in
      loop 0
    end

  fun elementTag (tb : tree_builder, id : node_id) : string =
    case getNode (tb, id) of
        AE_Element {tag, ...} => tag
      | _ => ""

  fun elementNs (tb : tree_builder, id : node_id) : namespace =
    case getNode (tb, id) of
        AE_Element {ns, ...} => ns
      | _ => HtmlNs

  fun currentNamespace (tb : tree_builder) : namespace =
    let
      val cur = currentElement tb
      val pns = elementNs (tb, cur)
      val ptag = elementTag (tb, cur)
    in
      if pns = SvgNs then
        if ptag = "foreignObject" orelse ptag = "desc" orelse ptag = "title" then
          HtmlNs
        else
          SvgNs
      else if pns = MathMlNs then
        if ptag = "annotation-xml" then
          HtmlNs
        else
          MathMlNs
      else
        HtmlNs
    end

  fun fosterInsertNode (tb : tree_builder, childId : node_id) =
    let
      fun findTable [] = NONE
        | findTable (id :: rest) =
            if elementTag (tb, id) = "table" andalso elementNs (tb, id) = HtmlNs then SOME id
            else findTable rest
    in
      case findTable (!(#openStack tb)) of
          SOME tblId =>
            (case findParent (tb, tblId) of
                 SOME parentId => insertBefore (tb, parentId, childId, tblId)
               | NONE => appendChild (tb, currentElement tb, childId))
        | NONE => appendChild (tb, currentElement tb, childId)
    end

  fun insertComment (tb : tree_builder, s : string) =
    let
      val cid = allocNode (tb, AE_Comment s)
    in
      if !(#fosterParenting tb) then
        fosterInsertNode (tb, cid)
      else
        appendChild (tb, currentElement tb, cid)
    end

  fun insertCommentToDoc (tb : tree_builder, s : string) =
    let
      val cid = allocNode (tb, AE_Comment s)
    in
      appendChild (tb, #docId tb, cid)
    end

  fun insertText (tb : tree_builder, s : string) =
    if s = "" then ()
    else if !(#fosterParenting tb) then
      let
        val tid = allocNode (tb, AE_Text (ref s))
      in
        fosterInsertNode (tb, tid)
      end
    else
      let
        val cur = currentElement tb
        val chRef = getChildrenRef (tb, cur)
      in
        case List.rev (!chRef) of
            lastId :: _ =>
              (case getNode (tb, lastId) of
                   AE_Text strRef => strRef := !strRef ^ s
                 | _ =>
                     let
                       val tid = allocNode (tb, AE_Text (ref s))
                     in
                       chRef := !chRef @ [tid]
                     end)
          | [] =>
              let
                val tid = allocNode (tb, AE_Text (ref s))
              in
                chRef := [tid]
              end
      end

  fun createElement (tb : tree_builder, ns : namespace, tag : string, rawAttrs : HtmlStream.raw_attr list) : node_id =
    let
      val attrs = List.map rawAttrToAttribute rawAttrs
      val isTemplate = (ns = HtmlNs andalso tag = "template")
      val templateContent = if isTemplate then SOME (ref []) else NONE
      val entry = AE_Element {
        ns = ns,
        tag = tag,
        attributes = ref attrs,
        children = ref [],
        templateContent = templateContent
      }
    in
      allocNode (tb, entry)
    end

  fun insertElement (tb : tree_builder, ns : namespace, tag : string, rawAttrs : HtmlStream.raw_attr list) : node_id =
    let
      val eid = createElement (tb, ns, tag, rawAttrs)
    in
      if !(#fosterParenting tb) then
        fosterInsertNode (tb, eid)
      else
        appendChild (tb, currentElement tb, eid);
      #openStack tb := eid :: !(#openStack tb);
      eid
    end

  fun popElement (tb : tree_builder) : node_id option =
    case !(#openStack tb) of
        x :: xs => (#openStack tb := xs; SOME x)
      | [] => NONE

  fun hasElementInScope (tb : tree_builder, targetTag : string, targetNs : namespace) : bool =
    let
      val scopeTags = ["applet", "caption", "html", "table", "td", "th", "marquee", "object", "template"]
      fun check [] = false
        | check (id :: rest) =
            let
              val t = elementTag (tb, id)
              val ns = elementNs (tb, id)
            in
              if t = targetTag andalso ns = targetNs then true
              else if ns = HtmlNs andalso List.exists (fn s => s = t) scopeTags then false
              else check rest
            end
    in
      check (!(#openStack tb))
    end

  fun hasElementInButtonScope (tb : tree_builder, targetTag : string) : bool =
    let
      fun check [] = false
        | check (id :: rest) =
            let
              val t = elementTag (tb, id)
              val ns = elementNs (tb, id)
            in
              if t = targetTag andalso ns = HtmlNs then true
              else if ns = HtmlNs andalso (t = "button" orelse t = "applet" orelse t = "caption" orelse t = "html" orelse t = "table" orelse t = "td" orelse t = "th" orelse t = "marquee" orelse t = "object" orelse t = "template") then false
              else check rest
            end
    in
      check (!(#openStack tb))
    end

  fun hasElementInTableScope (tb : tree_builder, targetTag : string) : bool =
    let
      fun check [] = false
        | check (id :: rest) =
            let
              val t = elementTag (tb, id)
              val ns = elementNs (tb, id)
            in
              if t = targetTag andalso ns = HtmlNs then true
              else if ns = HtmlNs andalso (t = "html" orelse t = "table" orelse t = "template") then false
              else check rest
            end
    in
      check (!(#openStack tb))
    end

  fun hasElementInSelectScope (tb : tree_builder, targetTag : string) : bool =
    let
      fun check [] = false
        | check (id :: rest) =
            let
              val t = elementTag (tb, id)
              val ns = elementNs (tb, id)
            in
              if t = targetTag andalso ns = HtmlNs then true
              else if ns = HtmlNs andalso (t <> "optgroup" andalso t <> "option") then false
              else check rest
            end
    in
      check (!(#openStack tb))
    end

  fun closePElement (tb : tree_builder) =
    let
      fun loop () =
        case !(#openStack tb) of
            [] => ()
          | id :: _ =>
              if elementTag (tb, id) = "p" andalso elementNs (tb, id) = HtmlNs then
                ignore (popElement tb)
              else
                (ignore (popElement tb); loop ())
    in
      if hasElementInButtonScope (tb, "p") then loop () else ()
    end

  fun popUntil (tb : tree_builder, tag : string, ns : namespace) =
    let
      fun loop () =
        case !(#openStack tb) of
            [] => ()
          | id :: _ =>
              if elementTag (tb, id) = tag andalso elementNs (tb, id) = ns then
                ignore (popElement tb)
              else
                (ignore (popElement tb); loop ())
    in
      loop ()
    end

  fun popUntilTableBody (tb : tree_builder) =
    let
      fun loop () =
        case !(#openStack tb) of
            [] => ()
          | id :: _ =>
              let val t = elementTag (tb, id)
              in
                ignore (popElement tb);
                if t = "tbody" orelse t = "thead" orelse t = "tfoot" orelse t = "table" then ()
                else loop ()
              end
    in
      loop ()
    end

  fun popUntilTableRow (tb : tree_builder) =
    let
      fun loop () =
        case !(#openStack tb) of
            [] => ()
          | id :: _ =>
              let val t = elementTag (tb, id)
              in
                ignore (popElement tb);
                if t = "tr" orelse t = "tbody" orelse t = "thead" orelse t = "tfoot" orelse t = "table" then ()
                else loop ()
              end
    in
      loop ()
    end

  fun isSpecialElement (tag : string, ns : namespace) : bool =
    if ns = HtmlNs then
      case tag of
          "address" => true | "applet" => true | "area" => true | "article" => true
        | "aside" => true | "base" => true | "basefont" => true | "bgsound" => true
        | "blockquote" => true | "body" => true | "br" => true | "button" => true
        | "caption" => true | "center" => true | "col" => true | "colgroup" => true
        | "dd" => true | "details" => true | "dir" => true | "div" => true
        | "dl" => true | "dt" => true | "embed" => true | "fieldset" => true
        | "figcaption" => true | "figure" => true | "footer" => true | "form" => true
        | "frame" => true | "frameset" => true | "h1" => true | "h2" => true
        | "h3" => true | "h4" => true | "h5" => true | "h6" => true
        | "head" => true | "header" => true | "hgroup" => true | "hr" => true
        | "html" => true | "iframe" => true | "img" => true | "input" => true
        | "keygen" => true | "li" => true | "link" => true | "listing" => true
        | "main" => true | "marquee" => true | "menu" => true | "meta" => true
        | "nav" => true | "noembed" => true | "noframes" => true | "noscript" => true
        | "object" => true | "ol" => true | "p" => true | "param" => true
        | "plaintext" => true | "pre" => true | "script" => true | "section" => true
        | "select" => true | "source" => true | "style" => true | "summary" => true
        | "table" => true | "tbody" => true | "td" => true | "template" => true
        | "textarea" => true | "tfoot" => true | "th" => true | "thead" => true
        | "title" => true | "tr" => true | "track" => true | "ul" => true
        | "wbr" => true | "xmp" => true
        | _ => false
    else if ns = MathMlNs then
      case tag of
          "mi" => true | "mo" => true | "mn" => true | "ms" => true
        | "mtext" => true | "annotation-xml" => true
        | _ => false
    else if ns = SvgNs then
      case tag of
          "foreignObject" => true | "desc" => true | "title" => true
        | _ => false
    else false

  fun isFormattingTag (tag : string) : bool =
    case tag of
        "a" => true | "b" => true | "big" => true | "code" => true
      | "em" => true | "font" => true | "i" => true | "nobr" => true
      | "s" => true | "small" => true | "strike" => true | "strong" => true
      | "tt" => true | "u" => true
      | _ => false

  fun pushActiveFormatting (tb : tree_builder, eid : node_id, attrs : HtmlStream.raw_attr list) =
    #activeFormatting tb := Entry (eid, attrs) :: !(#activeFormatting tb)

  fun pushMarker (tb : tree_builder) =
    #activeFormatting tb := Marker :: !(#activeFormatting tb)

  fun clearActiveFormattingToMarker (tb : tree_builder) =
    let
      fun loop [] = []
        | loop (Marker :: rest) = rest
        | loop (_ :: rest) = loop rest
    in
      #activeFormatting tb := loop (!(#activeFormatting tb))
    end

  fun resetInsertionMode (tb : tree_builder) =
    let
      fun walk [] = #mode tb := InBody
        | walk (id :: rest) =
            let
              val tag = elementTag (tb, id)
              val isLast = List.null rest
            in
              case tag of
                  "select" => #mode tb := InSelect
                | "td" => if not isLast then #mode tb := InCell else walk rest
                | "th" => if not isLast then #mode tb := InCell else walk rest
                | "tr" => #mode tb := InRow
                | "tbody" => #mode tb := InTableBody
                | "thead" => #mode tb := InTableBody
                | "tfoot" => #mode tb := InTableBody
                | "caption" => #mode tb := InCaption
                | "colgroup" => #mode tb := InColumnGroup
                | "table" => #mode tb := InTable
                | "template" =>
                    (case !(#templateModes tb) of
                         m :: _ => #mode tb := m
                       | [] => #mode tb := InTemplate)
                | "head" => if not isLast then #mode tb := InHead else #mode tb := InBody
                | "body" => #mode tb := InBody
                | "frameset" => #mode tb := InFrameset
                | "html" =>
                    (case !(#headId tb) of
                         NONE => #mode tb := BeforeHead
                       | SOME _ => #mode tb := AfterHead)
                | _ => if isLast then #mode tb := InBody else walk rest
            end
    in
      walk (!(#openStack tb))
    end

  fun isAllWhitespace (s : string) : bool =
    let
      val n = String.size s
      fun check i =
        if i >= n then true
        else
          let val c = String.sub (s, i)
          in (c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\012") andalso check (i + 1) end
    in
      check 0
    end

  fun processToken (tb : tree_builder, tok : HtmlStream.token) : unit =
    case !(#mode tb) of
        Initial =>
          (case tok of
               HtmlStream.Doctype {name, publicId, systemId, forceQuirks} =>
                 let
                   val dt : doctype = {name = name, publicId = publicId, systemId = systemId}
                   val q =
                     if forceQuirks orelse name <> SOME "html" then Quirks
                     else
                       (case publicId of
                            SOME p =>
                              let val pl = HtmlTables.lowerStr p
                              in
                                if String.isPrefix "+//silmaril" pl
                                   orelse String.isPrefix "-//as" pl
                                   orelse String.isPrefix "-//ietf" pl
                                   orelse String.isPrefix "-//w3c//dtd html 3" pl
                                   orelse String.isPrefix "-//w3c//dtd html 4.0 transitional" pl
                                   orelse String.isPrefix "-//w3c//dtd html 4.0 frameset" pl then Quirks
                                else if String.isPrefix "-//w3c//dtd xhtml 1.0" pl then LimitedQuirks
                                else NoQuirks
                              end
                          | NONE =>
                              (case systemId of
                                   SOME sys =>
                                     if HtmlTables.lowerStr sys = "http://www.ibm.com/data/dtd/v11/ibmxhtml.dtd" then Quirks
                                     else NoQuirks
                                 | NONE => NoQuirks))
                   val did = allocNode (tb, AE_Doctype dt)
                 in
                   appendChild (tb, #docId tb, did);
                   (case getNode (tb, #docId tb) of
                        AE_Doc {quirks, ...} => quirks := q
                      | _ => ());
                   #mode tb := BeforeHtml
                 end
             | HtmlStream.Comment s => insertCommentToDoc (tb, s)
             | HtmlStream.Characters s =>
                 if isAllWhitespace s then ()
                 else
                   ((case getNode (tb, #docId tb) of
                         AE_Doc {quirks, ...} => quirks := Quirks
                       | _ => ());
                    addError (tb, "expected-doctype-but-got-chars", "missing doctype");
                    #mode tb := BeforeHtml;
                    processToken (tb, tok))
             | _ =>
                 ((case getNode (tb, #docId tb) of
                       AE_Doc {quirks, ...} => quirks := Quirks
                     | _ => ());
                  addError (tb, "expected-doctype-but-got-other", "missing doctype");
                  #mode tb := BeforeHtml;
                  processToken (tb, tok)))

      | BeforeHtml =>
          (case tok of
               HtmlStream.Comment s => insertCommentToDoc (tb, s)
             | HtmlStream.Characters s =>
                 if isAllWhitespace s then ()
                 else (#mode tb := BeforeHead; processToken (tb, tok))
             | HtmlStream.StartTag {name = "html", attributes, ...} =>
                 let
                   val hid = insertElement (tb, HtmlNs, "html", attributes)
                 in
                   #mode tb := BeforeHead
                 end
             | HtmlStream.EndTag {name, ...} =>
                 if name = "head" orelse name = "body" orelse name = "html" orelse name = "br" then
                   let val hid = insertElement (tb, HtmlNs, "html", [])
                   in #mode tb := BeforeHead; processToken (tb, tok) end
                 else
                   addError (tb, "unexpected-end-tag-before-html", "unexpected end tag")
             | _ =>
                 let val hid = insertElement (tb, HtmlNs, "html", [])
                 in #mode tb := BeforeHead; processToken (tb, tok) end)

      | BeforeHead =>
          (case tok of
               HtmlStream.Comment s => insertComment (tb, s)
             | HtmlStream.Characters s =>
                 if isAllWhitespace s then ()
                 else (#mode tb := InHead; processToken (tb, tok))
             | HtmlStream.StartTag {name = "head", attributes, ...} =>
                 let
                   val hid = insertElement (tb, HtmlNs, "head", attributes)
                 in
                   #headId tb := SOME hid;
                   #mode tb := InHead
                 end
             | HtmlStream.EndTag {name, ...} =>
                 if name = "head" orelse name = "body" orelse name = "html" orelse name = "br" then
                   let val hid = insertElement (tb, HtmlNs, "head", [])
                   in #headId tb := SOME hid; #mode tb := InHead; processToken (tb, tok) end
                 else
                   addError (tb, "unexpected-end-tag-before-head", "unexpected end tag")
             | _ =>
                 let val hid = insertElement (tb, HtmlNs, "head", [])
                 in #headId tb := SOME hid; #mode tb := InHead; processToken (tb, tok) end)

      | InHead =>
          (case tok of
               HtmlStream.Comment s => insertComment (tb, s)
             | HtmlStream.Characters s =>
                 if isAllWhitespace s then insertText (tb, s)
                 else (ignore (popElement tb); #mode tb := AfterHead; processToken (tb, tok))
             | HtmlStream.StartTag {name = "base", attributes, ...} =>
                 let val eid = insertElement (tb, HtmlNs, "base", attributes)
                 in ignore (popElement tb) end
             | HtmlStream.StartTag {name = "link", attributes, ...} =>
                 let val eid = insertElement (tb, HtmlNs, "link", attributes)
                 in ignore (popElement tb) end
             | HtmlStream.StartTag {name = "meta", attributes, ...} =>
                 let val eid = insertElement (tb, HtmlNs, "meta", attributes)
                 in ignore (popElement tb) end
             | HtmlStream.StartTag {name = "title", attributes, ...} =>
                 let val eid = insertElement (tb, HtmlNs, "title", attributes)
                 in #origMode tb := InHead; #mode tb := TextMode end
             | HtmlStream.StartTag {name = "style", attributes, ...} =>
                 let val eid = insertElement (tb, HtmlNs, "style", attributes)
                 in #origMode tb := InHead; #mode tb := TextMode end
             | HtmlStream.StartTag {name = "script", attributes, ...} =>
                 let val eid = insertElement (tb, HtmlNs, "script", attributes)
                 in #origMode tb := InHead; #mode tb := TextMode end
             | HtmlStream.StartTag {name = "template", attributes, ...} =>
                 let val eid = insertElement (tb, HtmlNs, "template", attributes)
                 in pushMarker tb; #templateModes tb := InTemplate :: !(#templateModes tb); #mode tb := InTemplate end
             | HtmlStream.EndTag {name = "head", ...} =>
                 (ignore (popElement tb); #mode tb := AfterHead)
             | HtmlStream.EndTag {name = "template", ...} =>
                 if hasElementInScope (tb, "template", HtmlNs) then
                   (popUntil (tb, "template", HtmlNs);
                    clearActiveFormattingToMarker tb;
                    (case !(#templateModes tb) of _ :: rest => #templateModes tb := rest | [] => ());
                    resetInsertionMode tb)
                 else addError (tb, "unexpected-end-tag-in-head", "unexpected template end tag")
             | _ => (ignore (popElement tb); #mode tb := AfterHead; processToken (tb, tok)))

      | InHeadNoscript =>
          (case tok of
               HtmlStream.EndTag {name = "noscript", ...} =>
                 (ignore (popElement tb); #mode tb := InHead)
             | _ =>
                 (addError (tb, "unexpected-token-in-head-noscript", "unexpected token in noscript");
                  ignore (popElement tb);
                  #mode tb := InHead;
                  processToken (tb, tok)))

      | AfterHead =>
          (case tok of
               HtmlStream.Comment s => insertComment (tb, s)
             | HtmlStream.Characters s =>
                 if isAllWhitespace s then insertText (tb, s)
                 else (#mode tb := InBody; processToken (tb, tok))
             | HtmlStream.StartTag {name = "body", attributes, ...} =>
                 let val bid = insertElement (tb, HtmlNs, "body", attributes)
                 in #mode tb := InBody end
             | HtmlStream.StartTag {name = "frameset", attributes, ...} =>
                 let val fid = insertElement (tb, HtmlNs, "frameset", attributes)
                 in #mode tb := InFrameset end
             | _ =>
                 let val bid = insertElement (tb, HtmlNs, "body", [])
                 in #mode tb := InBody; processToken (tb, tok) end)

      | InBody =>
          (case tok of
               HtmlStream.Comment s => insertComment (tb, s)
             | HtmlStream.Characters s => insertText (tb, s)
             | HtmlStream.StartTag {name = "p", attributes, ...} =>
                 (if hasElementInButtonScope (tb, "p") then closePElement tb else ();
                  ignore (insertElement (tb, HtmlNs, "p", attributes)))
             | HtmlStream.StartTag {name = "div", attributes, ...} =>
                 (if hasElementInButtonScope (tb, "p") then closePElement tb else ();
                  ignore (insertElement (tb, HtmlNs, "div", attributes)))
             | HtmlStream.StartTag {name = "span", attributes, ...} =>
                 ignore (insertElement (tb, HtmlNs, "span", attributes))
             | HtmlStream.StartTag {name = "a", attributes, ...} =>
                 let val eid = insertElement (tb, HtmlNs, "a", attributes)
                 in pushActiveFormatting (tb, eid, attributes) end
             | HtmlStream.StartTag {name, attributes, selfClosing} =>
                 if HtmlTables.isVoidElement name andalso currentNamespace tb = HtmlNs then
                   let val eid = insertElement (tb, HtmlNs, name, attributes)
                   in ignore (popElement tb) end
                 else if isFormattingTag name andalso currentNamespace tb = HtmlNs then
                   let val eid = insertElement (tb, HtmlNs, name, attributes)
                   in pushActiveFormatting (tb, eid, attributes) end
                 else if name = "table" andalso currentNamespace tb = HtmlNs then
                   (if hasElementInButtonScope (tb, "p") then closePElement tb else ();
                    ignore (insertElement (tb, HtmlNs, "table", attributes));
                    #mode tb := InTable)
                 else if name = "select" andalso currentNamespace tb = HtmlNs then
                   (if hasElementInButtonScope (tb, "p") then closePElement tb else ();
                    ignore (insertElement (tb, HtmlNs, "select", attributes));
                    #mode tb := InSelect)
                 else if name = "template" andalso currentNamespace tb = HtmlNs then
                   (ignore (insertElement (tb, HtmlNs, "template", attributes));
                    pushMarker tb;
                    #templateModes tb := InTemplate :: !(#templateModes tb);
                    #mode tb := InTemplate)
                 else if name = "svg" then
                   let val eid = insertElement (tb, SvgNs, "svg", attributes)
                   in if selfClosing then ignore (popElement tb) else () end
                 else if name = "math" then
                   let val eid = insertElement (tb, MathMlNs, "math", attributes)
                   in if selfClosing then ignore (popElement tb) else () end
                 else
                   let
                     val ns = currentNamespace tb
                     val eid = insertElement (tb, ns, name, attributes)
                   in
                     if (ns = SvgNs orelse ns = MathMlNs) andalso selfClosing then
                       ignore (popElement tb)
                     else ()
                   end
             | HtmlStream.EndTag {name = "body", ...} =>
                 if hasElementInScope (tb, "body", HtmlNs) then
                   #mode tb := AfterBody
                 else addError (tb, "unexpected-end-tag-in-body", "unexpected </body>")
             | HtmlStream.EndTag {name = "html", ...} =>
                 if hasElementInScope (tb, "body", HtmlNs) then
                   (#mode tb := AfterBody; processToken (tb, tok))
                 else addError (tb, "unexpected-end-tag-in-body", "unexpected </html>")
             | HtmlStream.EndTag {name = "p", ...} =>
                 if hasElementInButtonScope (tb, "p") then
                   closePElement tb
                 else
                   (ignore (insertElement (tb, HtmlNs, "p", [])); closePElement tb)
             | HtmlStream.EndTag {name, ...} =>
                 let val ns = currentNamespace tb
                 in
                   if hasElementInScope (tb, name, ns) then
                     popUntil (tb, name, ns)
                   else if hasElementInScope (tb, name, HtmlNs) then
                     popUntil (tb, name, HtmlNs)
                   else ()
                 end
             | _ => ())

      | TextMode =>
          (case tok of
               HtmlStream.Characters s => insertText (tb, s)
             | HtmlStream.EndTag _ =>
                 (ignore (popElement tb); #mode tb := !(#origMode tb))
             | _ =>
                 (ignore (popElement tb); #mode tb := !(#origMode tb); processToken (tb, tok)))

      | InTable =>
          (case tok of
               HtmlStream.Characters s =>
                 if isAllWhitespace s then insertText (tb, s)
                 else
                   (#pendingTableText tb := [s];
                    #origMode tb := InTable;
                    #mode tb := InTableText)
             | HtmlStream.Comment s => insertComment (tb, s)
             | HtmlStream.StartTag {name = "caption", attributes, ...} =>
                 (ignore (insertElement (tb, HtmlNs, "caption", attributes));
                  #mode tb := InCaption)
             | HtmlStream.StartTag {name = "colgroup", attributes, ...} =>
                 (ignore (insertElement (tb, HtmlNs, "colgroup", attributes));
                  #mode tb := InColumnGroup)
             | HtmlStream.StartTag {name, attributes, ...} =>
                 if name = "tbody" orelse name = "thead" orelse name = "tfoot" then
                   (ignore (insertElement (tb, HtmlNs, name, attributes));
                    #mode tb := InTableBody)
                 else if name = "tr" then
                   (ignore (insertElement (tb, HtmlNs, "tbody", []));
                    #mode tb := InTableBody;
                    processToken (tb, tok))
                 else if name = "td" orelse name = "th" then
                   (ignore (insertElement (tb, HtmlNs, "tbody", []));
                    #mode tb := InTableBody;
                    processToken (tb, tok))
                 else
                   (* Foster parenting *)
                   (#fosterParenting tb := true;
                    #mode tb := InBody;
                    processToken (tb, tok);
                    #fosterParenting tb := false;
                    #mode tb := InTable)
             | HtmlStream.EndTag {name = "table", ...} =>
                 if hasElementInTableScope (tb, "table") then
                   (popUntil (tb, "table", HtmlNs); resetInsertionMode tb)
                 else addError (tb, "unexpected-end-tag-in-table", "unexpected </table>")
             | _ =>
                 (#fosterParenting tb := true;
                  #mode tb := InBody;
                  processToken (tb, tok);
                  #fosterParenting tb := false;
                  #mode tb := InTable))

      | InTableText =>
          (case tok of
               HtmlStream.Characters s => #pendingTableText tb := s :: !(#pendingTableText tb)
             | _ =>
                 let
                   val text = String.concat (List.rev (!(#pendingTableText tb)))
                   val () = #pendingTableText tb := []
                 in
                   #mode tb := !(#origMode tb);
                   if isAllWhitespace text then insertText (tb, text)
                   else
                     (#fosterParenting tb := true;
                      insertText (tb, text);
                      #fosterParenting tb := false);
                   processToken (tb, tok)
                 end)

      | InCaption =>
          (case tok of
               HtmlStream.EndTag {name = "caption", ...} =>
                 if hasElementInTableScope (tb, "caption") then
                   (popUntil (tb, "caption", HtmlNs); clearActiveFormattingToMarker tb; #mode tb := InTable)
                 else addError (tb, "unexpected-end-tag-in-caption", "unexpected </caption")
             | _ =>
                 if hasElementInTableScope (tb, "caption") then
                   (popUntil (tb, "caption", HtmlNs);
                    clearActiveFormattingToMarker tb;
                    #mode tb := InTable;
                    processToken (tb, tok))
                 else
                   (addError (tb, "unexpected-token-in-caption", "unexpected token in caption");
                    #mode tb := InTable;
                    processToken (tb, tok)))

      | InColumnGroup =>
          (case tok of
               HtmlStream.StartTag {name = "col", attributes, ...} =>
                 let val eid = insertElement (tb, HtmlNs, "col", attributes)
                 in ignore (popElement tb) end
             | HtmlStream.EndTag {name = "colgroup", ...} =>
                 (ignore (popElement tb); #mode tb := InTable)
             | _ => (ignore (popElement tb); #mode tb := InTable; processToken (tb, tok)))

      | InTableBody =>
          (case tok of
               HtmlStream.StartTag {name = "tr", attributes, ...} =>
                 (ignore (insertElement (tb, HtmlNs, "tr", attributes));
                  #mode tb := InRow)
             | HtmlStream.StartTag {name, ...} =>
                 if name = "th" orelse name = "td" then
                   (ignore (insertElement (tb, HtmlNs, "tr", []));
                    #mode tb := InRow;
                    processToken (tb, tok))
                 else
                   (popUntilTableBody tb;
                    #mode tb := InTable;
                    processToken (tb, tok))
             | HtmlStream.EndTag {name, ...} =>
                 if name = "tbody" orelse name = "thead" orelse name = "tfoot" then
                   if hasElementInTableScope (tb, name) then
                     (popUntil (tb, name, HtmlNs); #mode tb := InTable)
                   else addError (tb, "unexpected-end-tag-in-table-body", "unexpected end tag")
                 else if name = "table" then
                   (popUntilTableBody tb;
                    #mode tb := InTable;
                    processToken (tb, tok))
                 else
                   (popUntilTableBody tb;
                    #mode tb := InTable;
                    processToken (tb, tok))
             | _ =>
                 (popUntilTableBody tb;
                  #mode tb := InTable;
                  processToken (tb, tok)))

      | InRow =>
          (case tok of
               HtmlStream.StartTag {name, attributes, ...} =>
                 if name = "th" orelse name = "td" then
                   (ignore (insertElement (tb, HtmlNs, name, attributes));
                    #mode tb := InCell;
                    pushMarker tb)
                 else
                   (popUntilTableRow tb;
                    #mode tb := InTableBody;
                    processToken (tb, tok))
             | HtmlStream.EndTag {name = "tr", ...} =>
                 if hasElementInTableScope (tb, "tr") then
                   (popUntil (tb, "tr", HtmlNs); #mode tb := InTableBody)
                 else addError (tb, "unexpected-end-tag-in-row", "unexpected </tr>")
             | _ =>
                 (popUntilTableRow tb;
                  #mode tb := InTableBody;
                  processToken (tb, tok)))

      | InCell =>
          (case tok of
               HtmlStream.EndTag {name, ...} =>
                 if name = "td" orelse name = "th" then
                   if hasElementInTableScope (tb, name) then
                     (popUntil (tb, name, HtmlNs); clearActiveFormattingToMarker tb; #mode tb := InRow)
                   else addError (tb, "unexpected-end-tag-in-cell", "unexpected end tag")
                 else if name = "tr" orelse name = "tbody" orelse name = "thead" orelse name = "tfoot" orelse name = "table" then
                   if hasElementInTableScope (tb, name) then
                     (if hasElementInTableScope (tb, "td") then popUntil (tb, "td", HtmlNs)
                      else if hasElementInTableScope (tb, "th") then popUntil (tb, "th", HtmlNs)
                      else ();
                      clearActiveFormattingToMarker tb;
                      #mode tb := InRow;
                      processToken (tb, tok))
                   else addError (tb, "unexpected-end-tag-in-cell", "unexpected end tag")
                 else if name = "body" orelse name = "caption" orelse name = "col" orelse name = "colgroup" orelse name = "html" then
                   addError (tb, "unexpected-end-tag-in-cell", "unexpected end tag")
                 else
                   let val saved = !(#mode tb)
                   in #mode tb := InBody; processToken (tb, tok); #mode tb := saved end
             | _ =>
                 let val saved = !(#mode tb)
                 in #mode tb := InBody; processToken (tb, tok); #mode tb := saved end)

      | InSelect =>
          (case tok of
               HtmlStream.Characters s => insertText (tb, s)
             | HtmlStream.Comment s => insertComment (tb, s)
             | HtmlStream.StartTag {name = "option", attributes, ...} =>
                 (if elementTag (tb, currentElement tb) = "option" then ignore (popElement tb) else ();
                  ignore (insertElement (tb, HtmlNs, "option", attributes)))
             | HtmlStream.StartTag {name = "optgroup", attributes, ...} =>
                 (if elementTag (tb, currentElement tb) = "option" then ignore (popElement tb) else ();
                  if elementTag (tb, currentElement tb) = "optgroup" then ignore (popElement tb) else ();
                  ignore (insertElement (tb, HtmlNs, "optgroup", attributes)))
             | HtmlStream.EndTag {name = "select", ...} =>
                 if hasElementInSelectScope (tb, "select") then
                   (popUntil (tb, "select", HtmlNs); resetInsertionMode tb)
                 else addError (tb, "unexpected-end-tag-in-select", "unexpected </select>")
             | HtmlStream.EndTag {name = "option", ...} =>
                 if elementTag (tb, currentElement tb) = "option" then ignore (popElement tb) else ()
             | HtmlStream.EndTag {name = "optgroup", ...} =>
                 (if elementTag (tb, currentElement tb) = "option" then ignore (popElement tb) else ();
                  if elementTag (tb, currentElement tb) = "optgroup" then ignore (popElement tb) else ())
             | _ => addError (tb, "unexpected-token-in-select", "unexpected token"))

      | InSelectInTable =>
          (case tok of
               HtmlStream.StartTag {name, ...} =>
                 if name = "caption" orelse name = "table" orelse name = "tbody" orelse name = "tfoot" orelse name = "thead" orelse name = "tr" orelse name = "td" orelse name = "th" then
                   (popUntil (tb, "select", HtmlNs); resetInsertionMode tb; processToken (tb, tok))
                 else
                   let val saved = !(#mode tb)
                   in #mode tb := InSelect; processToken (tb, tok); #mode tb := saved end
             | HtmlStream.EndTag {name, ...} =>
                 if name = "caption" orelse name = "table" orelse name = "tbody" orelse name = "tfoot" orelse name = "thead" orelse name = "tr" orelse name = "td" orelse name = "th" then
                   (popUntil (tb, "select", HtmlNs); resetInsertionMode tb; processToken (tb, tok))
                 else
                   let val saved = !(#mode tb)
                   in #mode tb := InSelect; processToken (tb, tok); #mode tb := saved end
             | _ =>
                 let val saved = !(#mode tb)
                 in #mode tb := InSelect; processToken (tb, tok); #mode tb := saved end)

      | InTemplate =>
          (case tok of
               HtmlStream.StartTag {name = "template", attributes, ...} =>
                 (ignore (insertElement (tb, HtmlNs, "template", attributes));
                  pushMarker tb;
                  #templateModes tb := InTemplate :: !(#templateModes tb))
             | HtmlStream.EndTag {name = "template", ...} =>
                 if hasElementInScope (tb, "template", HtmlNs) then
                   (popUntil (tb, "template", HtmlNs);
                    clearActiveFormattingToMarker tb;
                    (case !(#templateModes tb) of _ :: rest => #templateModes tb := rest | [] => ());
                    resetInsertionMode tb)
                 else addError (tb, "unexpected-end-tag-in-template", "unexpected </template>")
             | _ =>
                 let val saved = !(#mode tb)
                 in #mode tb := InBody; processToken (tb, tok); #mode tb := saved end)

      | AfterBody =>
          (case tok of
               HtmlStream.Comment s => insertComment (tb, s)
             | HtmlStream.Characters s =>
                 if isAllWhitespace s then insertText (tb, s)
                 else (#mode tb := InBody; processToken (tb, tok))
             | HtmlStream.EndTag {name = "html", ...} =>
                 #mode tb := AfterAfterBody
             | HtmlStream.Eof => ()
             | _ => (#mode tb := InBody; processToken (tb, tok)))

      | InFrameset =>
          (case tok of
               HtmlStream.StartTag {name = "frame", attributes, ...} =>
                 let val eid = insertElement (tb, HtmlNs, "frame", attributes)
                 in ignore (popElement tb) end
             | HtmlStream.StartTag {name = "frameset", attributes, ...} =>
                 ignore (insertElement (tb, HtmlNs, "frameset", attributes))
             | HtmlStream.EndTag {name = "frameset", ...} =>
                 (ignore (popElement tb);
                  if elementTag (tb, currentElement tb) <> "frameset" then #mode tb := AfterFrameset else ())
             | _ => ())

      | AfterFrameset =>
          (case tok of
               HtmlStream.EndTag {name = "html", ...} => #mode tb := AfterAfterFrameset
             | HtmlStream.Eof => ()
             | _ => ())

      | AfterAfterBody =>
          (case tok of
               HtmlStream.Comment s => insertCommentToDoc (tb, s)
             | HtmlStream.Characters s =>
                 if isAllWhitespace s then insertText (tb, s)
                 else (#mode tb := InBody; processToken (tb, tok))
             | HtmlStream.Eof => ()
             | _ => (#mode tb := InBody; processToken (tb, tok)))

      | AfterAfterFrameset =>
          (case tok of
               HtmlStream.Comment s => insertCommentToDoc (tb, s)
             | HtmlStream.Eof => ()
             | _ => ())

  fun freezeNode (tb : tree_builder, id : node_id) : node option =
    case getNode (tb, id) of
        AE_Doc _ => NONE
      | AE_Doctype _ => NONE
      | AE_Comment s => SOME (Comment s)
      | AE_Text strRef => SOME (Text (!strRef))
      | AE_Element {ns, tag, attributes, children, templateContent} =>
          let
            val frozenChildren = List.mapPartial (fn cid => freezeNode (tb, cid)) (!children)
            val frozenTemplate =
              case templateContent of
                  SOME tref => SOME (List.mapPartial (fn cid => freezeNode (tb, cid)) (!tref))
                | NONE => NONE
            val el : element = {
              ns = ns,
              tag = tag,
              attributes = !attributes,
              children = frozenChildren,
              templateContent = frozenTemplate
            }
          in
            SOME (Element el)
          end

  fun freezeDocNode (tb : tree_builder, id : node_id) : doc_node option =
    case getNode (tb, id) of
        AE_Doctype dt => SOME (DocDoctype dt)
      | AE_Comment s => SOME (DocComment s)
      | AE_Element {ns, tag, attributes, children, templateContent} =>
          let
            val frozenChildren = List.mapPartial (fn cid => freezeNode (tb, cid)) (!children)
            val frozenTemplate =
              case templateContent of
                  SOME tref => SOME (List.mapPartial (fn cid => freezeNode (tb, cid)) (!tref))
                | NONE => NONE
            val el : element = {
              ns = ns,
              tag = tag,
              attributes = !attributes,
              children = frozenChildren,
              templateContent = frozenTemplate
            }
          in
            SOME (DocElement el)
          end
      | _ => NONE

  fun freezeDocument (tb : tree_builder, encoding : WhatwgEncoding.encoding) : document =
    let
      val (q, ch) =
        case getNode (tb, #docId tb) of
            AE_Doc {quirks, children} => (!quirks, !children)
          | _ => (NoQuirks, [])
      val docNodes = List.mapPartial (fn id => freezeDocNode (tb, id)) ch
    in
      {
        quirks = q,
        encoding = encoding,
        baseUri = NONE,
        nodes = docNodes
      }
    end

  fun createBuilder (cfg : HtmlConfig.config) : tree_builder =
    let
      val (arenaArr, arenaCnt) = newArena ()
      val dummyEntry = AE_Comment ""
      val tb : tree_builder = {
        cfg = cfg,
        arena = arenaArr,
        arenaCount = arenaCnt,
        docId = 0,
        mode = ref Initial,
        origMode = ref Initial,
        openStack = ref [],
        activeFormatting = ref [],
        templateModes = ref [],
        headId = ref NONE,
        formId = ref NONE,
        fosterParenting = ref false,
        framesetOk = ref true,
        pendingTableText = ref [],
        errors = ref []
      }
      val docEntry = AE_Doc {quirks = ref NoQuirks, children = ref []}
      val did = allocNode (tb, docEntry)
    in
      tb
    end

  fun parseWithReader (cfg : HtmlConfig.config, reader : HtmlStream.reader, enc : WhatwgEncoding.encoding) : parse_result =
    let
      val tb = createBuilder cfg
      fun loop () =
        case HtmlStream.next reader of
            NONE => ()
          | SOME (HtmlStream.Eof, _) => processToken (tb, HtmlStream.Eof)
          | SOME (tok, _) => (processToken (tb, tok); loop ())
      val () = loop ()
      val doc = freezeDocument (tb, enc)
      val allErrors = List.revAppend (!(#errors tb), HtmlStream.errors reader)
    in
      {
        document = doc,
        errors = allErrors
      }
    end

  fun parseWithErrors (cfg : HtmlConfig.config) (s : string) : parse_result =
    let
      val bv = Byte.stringToBytes s
      val sniffRes = HtmlEncoding.sniff (cfg, bv)
      val enc = #encoding sniffRes
      val r = HtmlStream.fromString cfg s
    in
      parseWithReader (cfg, r, enc)
    end

  fun parseBytesWithErrors (cfg : HtmlConfig.config) (bytes : Word8Vector.vector) : parse_result =
    let
      val sniffRes = HtmlEncoding.sniff (cfg, bytes)
      val enc = #encoding sniffRes
      val r = HtmlStream.fromBytes cfg bytes
    in
      parseWithReader (cfg, r, enc)
    end

  fun parseBinStreamWithErrors (cfg : HtmlConfig.config) (strm : BinIO.instream) : parse_result =
    let
      val bytes = BinIO.inputAll strm
    in
      parseBytesWithErrors cfg bytes
    end

  fun parseFileWithErrors (cfg : HtmlConfig.config) (path : string) : parse_result =
    let
      val ins = BinIO.openIn path
      val res = parseBinStreamWithErrors cfg ins handle e => (BinIO.closeIn ins; raise e)
      val () = BinIO.closeIn ins
    in
      res
    end

  fun parseFragmentWithErrors (cfg : HtmlConfig.config) ({contextNs, contextTag} : {contextNs : namespace, contextTag : string}) (s : string) : fragment_result =
    let
      val tb = createBuilder cfg
      val rootId = insertElement (tb, HtmlNs, "html", [])
      val contextId = insertElement (tb, contextNs, contextTag, [])
      val () =
        case contextTag of
            "title" => (#origMode tb := InBody; #mode tb := TextMode)
          | "textarea" => (#origMode tb := InBody; #mode tb := TextMode)
          | "style" => (#origMode tb := InBody; #mode tb := TextMode)
          | "xmp" => (#origMode tb := InBody; #mode tb := TextMode)
          | "iframe" => (#origMode tb := InBody; #mode tb := TextMode)
          | "noembed" => (#origMode tb := InBody; #mode tb := TextMode)
          | "noframes" => (#origMode tb := InBody; #mode tb := TextMode)
          | "script" => (#origMode tb := InBody; #mode tb := TextMode)
          | "select" => #mode tb := InSelect
          | "td" => #mode tb := InCell
          | "th" => #mode tb := InCell
          | "tr" => #mode tb := InRow
          | "tbody" => #mode tb := InTableBody
          | "thead" => #mode tb := InTableBody
          | "tfoot" => #mode tb := InTableBody
          | "caption" => #mode tb := InCaption
          | "colgroup" => #mode tb := InColumnGroup
          | "table" => #mode tb := InTable
          | "head" => #mode tb := InHead
          | "template" => (#mode tb := InTemplate; #templateModes tb := [InTemplate])
          | _ => #mode tb := InBody

      val r = HtmlStream.fromString cfg s
      fun loop () =
        case HtmlStream.next r of
            NONE => ()
          | SOME (HtmlStream.Eof, _) => processToken (tb, HtmlStream.Eof)
          | SOME (tok, _) => (processToken (tb, tok); loop ())
      val () = loop ()

      val chRef = getChildrenRef (tb, contextId)
      val fragmentNodes = List.mapPartial (fn id => freezeNode (tb, id)) (!chRef)
      val allErrors = List.revAppend (!(#errors tb), HtmlStream.errors r)
    in
      {
        nodes = fragmentNodes,
        errors = allErrors
      }
    end
end
