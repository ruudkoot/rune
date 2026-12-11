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
    skipNextNewline : bool ref,
    fragmentRoot : (node_id * node_id) option ref,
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
      val effectiveParent =
        case !(#fragmentRoot tb) of
            SOME (rid, cid) => if parentId = cid then rid else parentId
          | NONE => parentId
      val chRef = getChildrenRef (tb, effectiveParent)
    in
      chRef := !chRef @ [childId]
    end

  fun insertBefore (tb : tree_builder, parentId : node_id, childId : node_id, siblingId : node_id) =
    let
      val effectiveParent =
        case !(#fragmentRoot tb) of
            SOME (rid, cid) => if parentId = cid then rid else parentId
          | NONE => parentId
      val chRef = getChildrenRef (tb, effectiveParent)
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

  fun isFragment (tb : tree_builder) : bool =
    case !(#fragmentRoot tb) of SOME _ => true | NONE => false

  (* The fragment context element sits on the stack above the synthetic root
     so it can serve as the adjusted current node, but per WHATWG §13.4 it is
     not on the stack of open elements: scope checks stop at it. *)
  fun isContextNode (tb : tree_builder, id : node_id) : bool =
    case !(#fragmentRoot tb) of SOME (_, cid) => id = cid | NONE => false

  fun isTableElement (tag : string) : bool =
    tag = "table" orelse tag = "tbody" orelse tag = "thead" orelse tag = "tfoot"
    orelse tag = "tr" orelse tag = "td" orelse tag = "th" orelse tag = "colgroup"
    orelse tag = "caption"

  fun isDescendant (tb : tree_builder, ancestor : node_id, node : node_id) : bool =
    case findParent (tb, node) of
        NONE => false
      | SOME p => if p = ancestor then true else isDescendant (tb, ancestor, p)

  fun isBreakoutTag (name : string) : bool =
    case name of
        "b" => true | "big" => true | "blockquote" => true | "body" => true | "br" => true
      | "center" => true | "code" => true | "dd" => true | "div" => true | "dl" => true
      | "dt" => true | "em" => true | "embed" => true | "h1" => true | "h2" => true
      | "h3" => true | "h4" => true | "h5" => true | "h6" => true | "head" => true
      | "hr" => true | "i" => true | "img" => true | "li" => true | "listing" => true
      | "main" => true | "meta" => true | "nobr" => true | "ol" => true | "p" => true
      | "pre" => true | "ruby" => true | "s" => true | "small" => true | "span" => true
      | "strong" => true | "strike" => true | "sub" => true | "sup" => true | "table" => true
      | "tt" => true | "u" => true | "ul" => true | "var" => true
      | _ => false

  (* Foster-parent `childId` relative to the last table on the stack. *)
  fun fosterPlace (tb : tree_builder, childId : node_id) =
    let
      val cur = currentElement tb
      (* WHATWG §13.2.6.1 appropriate place for inserting a node, with
         foster parenting: the fragment context is not on the stack. *)
      val stack = List.filter (fn id => not (isContextNode (tb, id))) (!(#openStack tb))
      fun findIdx (_, [], _) = NONE
        | findIdx (tag, x :: xs, i) =
            if elementTag (tb, x) = tag andalso elementNs (tb, x) = HtmlNs then SOME (x, i, xs)
            else findIdx (tag, xs, i + 1)
      val tableOpt = findIdx ("table", stack, 0)
      val templateOpt = findIdx ("template", stack, 0)
      fun viaTable (tbl, below) =
        case findParent (tb, tbl) of
            SOME parentId => insertBefore (tb, parentId, childId, tbl)
          | NONE =>
              (case below of
                   b :: _ => appendChild (tb, b, childId)
                 | [] => appendChild (tb, cur, childId))
    in
      case (templateOpt, tableOpt) of
          (SOME (tpl, ti, _), SOME (tbl, tbi, below)) =>
            if ti < tbi then appendChild (tb, tpl, childId) else viaTable (tbl, below)
        | (SOME (tpl, _, _), NONE) => appendChild (tb, tpl, childId)
        | (NONE, SOME (tbl, _, below)) => viaTable (tbl, below)
        | (NONE, NONE) =>
            (case stack of
                 [] => appendChild (tb, cur, childId)
               | _ => appendChild (tb, List.last stack, childId))
    end

  fun isFosterTarget (tb : tree_builder, id : node_id) : bool =
    not (isContextNode (tb, id)) andalso elementNs (tb, id) = HtmlNs andalso
    (case elementTag (tb, id) of
         "table" => true | "tbody" => true | "tfoot" => true | "thead" => true | "tr" => true
       | _ => false)

  fun fosterInsertNode (tb : tree_builder, childId : node_id) =
    let
      val cur = currentElement tb
    in
      if isFosterTarget (tb, cur) then fosterPlace (tb, childId)
      else appendChild (tb, cur, childId)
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
        val rawCur = currentElement tb
        val cur =
          case !(#fragmentRoot tb) of
              SOME (rid, cid) => if rawCur = cid then rid else rawCur
            | NONE => rawCur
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

  fun adjustSvgAttr (a : attribute) : attribute =
    case #localName a of
        "viewbox" => {ns = #ns a, prefix = #prefix a, localName = "viewBox", value = #value a}
      | _ => a

  fun adjustMathMlAttr (a : attribute) : attribute =
    case #localName a of
        "definitionurl" => {ns = #ns a, prefix = #prefix a, localName = "definitionURL", value = #value a}
      | _ => a

  fun adjustSvgTag (tag : string) : string =
    case tag of
        "foreignobject" => "foreignObject"
      | _ => tag

  fun createElement (tb : tree_builder, ns : namespace, tag : string, rawAttrs : HtmlStream.raw_attr list) : node_id =
    let
      val actualTag = if ns = SvgNs then adjustSvgTag tag else tag
      val baseAttrs = List.map rawAttrToAttribute rawAttrs
      val attrs =
        if ns = SvgNs then List.map adjustSvgAttr baseAttrs
        else if ns = MathMlNs then List.map adjustMathMlAttr baseAttrs
        else baseAttrs
      val isTemplate = (ns = HtmlNs andalso actualTag = "template")
      val templateContent = if isTemplate then SOME (ref []) else NONE
      val entry = AE_Element {
        ns = ns,
        tag = actualTag,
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
        [_] => NONE
      | x :: xs => (#openStack tb := xs; SOME x)
      | [] => NONE

  fun popUntilHtmlContext (tb : tree_builder) =
    let
      fun loop () =
        case !(#openStack tb) of
            [] => ()
          | [_] => ()
          | id :: _ =>
              if elementNs (tb, id) = SvgNs orelse elementNs (tb, id) = MathMlNs then
                (ignore (popElement tb); loop ())
              else ()
    in
      loop ()
    end

  fun mergeBodyAttrs (tb : tree_builder, rawAttrs : HtmlStream.raw_attr list) : unit =
    let
      fun findBody [] = NONE
        | findBody (id :: rest) =
            case getNode (tb, id) of
                AE_Element {ns = HtmlNs, tag = "body", attributes, ...} => SOME attributes
              | _ => findBody rest
    in
      case findBody (! (#openStack tb)) of
          NONE => ()
        | SOME attrRef =>
            let
              val curAttrs = !attrRef
              fun isPresent (name, []) = false
                | isPresent (name, a :: rest) =
                    #localName a = name orelse isPresent (name, rest)
              val newAttrs = List.foldr (fn (ra, acc) =>
                if isPresent (#name ra, curAttrs) then acc
                else rawAttrToAttribute ra :: acc) [] rawAttrs
            in
              attrRef := curAttrs @ newAttrs
            end
    end

  fun mergeHtmlAttrs (tb : tree_builder, rawAttrs : HtmlStream.raw_attr list) : unit =
    let
      val stack = ! (#openStack tb)
      val rootId = case List.rev stack of root :: _ => SOME root | [] => NONE
    in
      case rootId of
          NONE => ()
        | SOME rid =>
            case getNode (tb, rid) of
                AE_Element {ns = HtmlNs, tag = "html", attributes, ...} =>
                  let
                    val curAttrs = !attributes
                    fun isPresent (name, []) = false
                      | isPresent (name, a :: rest) =
                          #localName a = name orelse isPresent (name, rest)
                    val newAttrs = List.foldr (fn (ra, acc) =>
                      if isPresent (#name ra, curAttrs) then acc
                      else rawAttrToAttribute ra :: acc) [] rawAttrs
                  in
                    attributes := curAttrs @ newAttrs
                  end
              | _ => ()
    end

  fun hasElementInScope (tb : tree_builder, targetTag : string, targetNs : namespace) : bool =
    let
      val scopeTags = ["applet", "caption", "html", "table", "td", "th", "marquee", "object", "template"]
      fun check [] = false
        | check (id :: rest) =
            let
              val t = elementTag (tb, id)
              val ns = elementNs (tb, id)
            in
              if isContextNode (tb, id) then false
              else if t = targetTag andalso ns = targetNs then true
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
              if isContextNode (tb, id) then false
              else if t = targetTag andalso ns = HtmlNs then true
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
              if isContextNode (tb, id) then false
              else if t = targetTag andalso ns = HtmlNs then true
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
              if isContextNode (tb, id) then false
              else if t = targetTag andalso ns = HtmlNs then true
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

  fun clearStackToTableContext (tb : tree_builder) =
    let
      fun loop () =
        case !(#openStack tb) of
            [] => ()
          | [_] => ()
          | id :: _ =>
              if isContextNode (tb, id) then () else
              let val t = elementTag (tb, id)
              in
                if t = "table" orelse t = "template" orelse t = "html" then ()
                else (ignore (popElement tb); loop ())
              end
    in
      loop ()
    end

  fun clearStackToTableBodyContext (tb : tree_builder) =
    let
      fun loop () =
        case !(#openStack tb) of
            [] => ()
          | [_] => ()
          | id :: _ =>
              if isContextNode (tb, id) then () else
              let val t = elementTag (tb, id)
              in
                if t = "tbody" orelse t = "thead" orelse t = "tfoot" orelse t = "template" orelse t = "html" then ()
                else (ignore (popElement tb); loop ())
              end
    in
      loop ()
    end

  fun popUntilTableBody (tb : tree_builder) =
    let
      fun loop () =
        case !(#openStack tb) of
            [] => ()
          | [_] => ()
          | id :: _ =>
              if isContextNode (tb, id) then () else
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
          | [_] => ()
          | id :: _ =>
              if isContextNode (tb, id) then () else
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

  fun closeLiElement (tb : tree_builder) =
    let
      fun loop [] = ()
        | loop (id :: rest) =
            let
              val tag = elementTag (tb, id)
              val ns = elementNs (tb, id)
            in
              if tag = "li" andalso ns = HtmlNs then
                popUntil (tb, "li", HtmlNs)
              else if isSpecialElement (tag, ns) andalso tag <> "address" andalso tag <> "div" andalso tag <> "p" then
                ()
              else
                loop rest
            end
    in
      loop (!(#openStack tb))
    end

  fun closeDdOrDtElement (tb : tree_builder) =
    let
      fun loop [] = ()
        | loop (id :: rest) =
            let
              val tag = elementTag (tb, id)
              val ns = elementNs (tb, id)
            in
              if (tag = "dd" orelse tag = "dt") andalso ns = HtmlNs then
                popUntil (tb, tag, HtmlNs)
              else if isSpecialElement (tag, ns) andalso tag <> "address" andalso tag <> "div" andalso tag <> "p" then
                ()
              else
                loop rest
            end
    in
      loop (!(#openStack tb))
    end

  (* ---- WHATWG §13.2.6 stack helpers used by the "in body" rules ---- *)

  fun docQuirks (tb : tree_builder) : quirks_mode =
    case getNode (tb, #docId tb) of
        AE_Doc {quirks, ...} => !quirks
      | _ => NoQuirks

  fun hasTemplateOnStack (tb : tree_builder) : bool =
    List.exists (fn id => not (isContextNode (tb, id)) andalso
                          elementTag (tb, id) = "template" andalso elementNs (tb, id) = HtmlNs)
                (!(#openStack tb))

  (* Pops elements up to and including `target`; never pops the fragment
     context or the root. *)
  fun popUntilId (tb : tree_builder, target : node_id) =
    let
      fun loop () =
        case !(#openStack tb) of
            id :: _ =>
              if isContextNode (tb, id) then ()
              else
                (case popElement tb of
                     NONE => ()
                   | SOME popped => if popped = target then () else loop ())
          | [] => ()
    in
      loop ()
    end

  fun removeFromStack (tb : tree_builder, target : node_id) =
    #openStack tb := List.filter (fn id => id <> target) (!(#openStack tb))

  fun hasNodeInScope (tb : tree_builder, target : node_id) : bool =
    let
      val scopeTags = ["applet", "caption", "html", "table", "td", "th", "marquee", "object", "template"]
      fun check [] = false
        | check (id :: rest) =
            if isContextNode (tb, id) then false
            else if id = target then true
            else if elementNs (tb, id) = HtmlNs andalso List.exists (fn s => s = elementTag (tb, id)) scopeTags then false
            else check rest
    in
      check (!(#openStack tb))
    end

  fun hasElementInListItemScope (tb : tree_builder, targetTag : string) : bool =
    let
      val scopeTags = ["applet", "caption", "html", "table", "td", "th", "marquee", "object", "template", "ol", "ul"]
      fun check [] = false
        | check (id :: rest) =
            let
              val t = elementTag (tb, id)
              val ns = elementNs (tb, id)
            in
              if isContextNode (tb, id) then false
              else if t = targetTag andalso ns = HtmlNs then true
              else if ns = HtmlNs andalso List.exists (fn s => s = t) scopeTags then false
              else check rest
            end
    in
      check (!(#openStack tb))
    end

  fun isHeadingTag (t : string) : bool =
    t = "h1" orelse t = "h2" orelse t = "h3" orelse t = "h4" orelse t = "h5" orelse t = "h6"

  fun hasHeadingInScope (tb : tree_builder) : bool =
    List.exists (fn h => hasElementInScope (tb, h, HtmlNs)) ["h1", "h2", "h3", "h4", "h5", "h6"]

  (* §13.2.6.3 generate implied end tags, optionally excepting one tag name. *)
  fun generateImpliedEndTags (tb : tree_builder, except : string option) =
    let
      fun implied t =
        t = "dd" orelse t = "dt" orelse t = "li" orelse t = "optgroup" orelse t = "option"
        orelse t = "p" orelse t = "rb" orelse t = "rp" orelse t = "rt" orelse t = "rtc"
      fun loop () =
        case !(#openStack tb) of
            id :: _ =>
              let val t = elementTag (tb, id)
              in
                if not (isContextNode (tb, id)) andalso elementNs (tb, id) = HtmlNs
                   andalso implied t andalso SOME t <> except then
                  (case popElement tb of NONE => () | SOME _ => loop ())
                else ()
              end
          | [] => ()
    in
      loop ()
    end

  (* §13.2.6.4.7 "any other end tag" in body. *)
  fun anyOtherEndTag (tb : tree_builder, name : string) =
    let
      fun loop [] = ()
        | loop (id :: rest) =
            if isContextNode (tb, id) then
              addError (tb, "unexpected-end-tag-in-body", "unexpected end tag: </" ^ name ^ ">")
            else if elementTag (tb, id) = name andalso elementNs (tb, id) = HtmlNs then
              (generateImpliedEndTags (tb, SOME name);
               if currentElement tb <> id then
                 addError (tb, "end-tag-too-early", "end tag </" ^ name ^ "> closes open elements")
               else ();
               popUntilId (tb, id))
            else if isSpecialElement (elementTag (tb, id), elementNs (tb, id)) then
              addError (tb, "unexpected-end-tag-in-body", "unexpected end tag: </" ^ name ^ ">")
            else loop rest
    in
      loop (!(#openStack tb))
    end

  (* The select insertion mode, approximating "in select in table" by whether a
     table is in table scope above the select. *)
  fun selectMode (tb : tree_builder) : insertion_mode =
    if hasElementInTableScope (tb, "table") then InSelectInTable else InSelect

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

  fun removeChild (tb : tree_builder, parentId : node_id, childId : node_id) =
    let
      val chRef = getChildrenRef (tb, parentId)
      fun filter [] = []
        | filter (x :: xs) = if x = childId then xs else x :: filter xs
    in
      chRef := filter (!chRef)
    end

  fun reparentChildren (tb : tree_builder, fromId : node_id, toId : node_id) =
    let
      val fromRef = getChildrenRef (tb, fromId)
      val toRef = getChildrenRef (tb, toId)
    in
      toRef := !toRef @ !fromRef;
      fromRef := []
    end

  fun cloneFormattingElement (tb : tree_builder, origId : node_id, rawAttrs : HtmlStream.raw_attr list) : node_id =
    createElement (tb, elementNs (tb, origId), elementTag (tb, origId), rawAttrs)

  fun findFormattingElement (tb : tree_builder, targetTag : string) : (node_id * HtmlStream.raw_attr list) option =
    let
      fun search [] = NONE
        | search (Marker :: _) = NONE
        | search (Entry (id, attrs) :: rest) =
            if elementTag (tb, id) = targetTag andalso elementNs (tb, id) = HtmlNs then
              SOME (id, attrs)
            else search rest
    in
      search (!(#activeFormatting tb))
    end

  fun removeFormattingElement (tb : tree_builder, targetId : node_id) =
    let
      fun filter [] = []
        | filter (Entry (id, attrs) :: rest) =
            if id = targetId then rest
            else Entry (id, attrs) :: filter rest
        | filter (Marker :: rest) = Marker :: filter rest
    in
      #activeFormatting tb := filter (!(#activeFormatting tb))
    end

  fun isNodeInOpenStack (tb : tree_builder, targetId : node_id) : bool =
    List.exists (fn id => id = targetId) (!(#openStack tb))

  fun adoptionAgency (tb : tree_builder, targetTag : string) =
    let
      fun outerLoop count =
        if count >= 8 then ()
        else
          case findFormattingElement (tb, targetTag) of
              NONE => anyOtherEndTag (tb, targetTag)
            | SOME (fmtId, fmtAttrs) =>
                if not (isNodeInOpenStack (tb, fmtId)) then
                  (addError (tb, "adoption-agency-1.2", "formatting element not in open stack");
                   removeFormattingElement (tb, fmtId))
                else if not (hasElementInScope (tb, targetTag, HtmlNs)) then
                  addError (tb, "adoption-agency-4.4", "formatting element not in scope")
                else
                  let
                    val stack = !(#openStack tb)
                    fun splitBefore [] acc = (acc, NONE, [])
                      | splitBefore (x :: xs) acc =
                          if x = fmtId then (acc, SOME (case xs of p :: _ => p | [] => x), xs)
                          else splitBefore xs (x :: acc)
                    val (descendantsRev, parentOpt, _) = splitBefore stack []
                    val furthestBlockOpt =
                      List.find (fn id => isSpecialElement (elementTag (tb, id), elementNs (tb, id))) descendantsRev
                  in
                    case furthestBlockOpt of
                        NONE =>
                          let
                            fun popUpTo () =
                              case popElement tb of
                                  NONE => ()
                                | SOME id => if id = fmtId then () else popUpTo ()
                          in
                            popUpTo ();
                            removeFormattingElement (tb, fmtId)
                          end
                      | SOME furthestBlock =>
                          let
                            val commonAncestor =
                              case parentOpt of
                                  SOME p => p
                                | NONE => List.last stack
                            fun getBetween [] = []
                              | getBetween (x :: xs) =
                                  if x = furthestBlock then
                                    let
                                      fun takeUntilFmt [] = []
                                        | takeUntilFmt (y :: ys) =
                                            if y = fmtId then [y]
                                            else y :: takeUntilFmt ys
                                    in
                                      takeUntilFmt xs
                                    end
                                  else getBetween xs
                            val betweenNodes = getBetween stack

                            fun innerWalk ([], lastNode) = lastNode
                              | innerWalk (node :: rest, lastNode) =
                                  if node = fmtId then lastNode
                                  else
                                    let
                                      val isFormat =
                                        List.exists (fn Entry (id, _) => id = node | Marker => false) (!(#activeFormatting tb))
                                    in
                                      if not isFormat then
                                        (#openStack tb := List.filter (fn id => id <> node) (!(#openStack tb));
                                         innerWalk (rest, lastNode))
                                      else
                                        let
                                          val rawAttrs =
                                            case List.foldl (fn (Entry (id, a), acc) => if id = node then SOME a else acc | (Marker, acc) => acc) NONE (!(#activeFormatting tb)) of
                                                SOME a => a | NONE => []
                                          val clone = cloneFormattingElement (tb, node, rawAttrs)
                                          val () = #activeFormatting tb := List.map (fn Entry (id, a) => if id = node then Entry (clone, a) else Entry (id, a) | Marker => Marker) (!(#activeFormatting tb))
                                          val () = #openStack tb := List.map (fn id => if id = node then clone else id) (!(#openStack tb))
                                          val () = case findParent (tb, lastNode) of SOME p => removeChild (tb, p, lastNode) | NONE => ()
                                          val () = appendChild (tb, clone, lastNode)
                                        in
                                          innerWalk (rest, clone)
                                        end
                                    end

                            val lastNode = innerWalk (betweenNodes, furthestBlock)
                            val () = case findParent (tb, lastNode) of SOME p => removeChild (tb, p, lastNode) | NONE => ()
                            val () =
                              if isFosterTarget (tb, commonAncestor) then
                                fosterPlace (tb, lastNode)
                              else
                                appendChild (tb, commonAncestor, lastNode)

                            val clone = cloneFormattingElement (tb, fmtId, fmtAttrs)
                            val () = reparentChildren (tb, furthestBlock, clone)
                            val () = appendChild (tb, furthestBlock, clone)

                            fun replaceAfe [] = [Entry (clone, fmtAttrs)]
                              | replaceAfe (Entry (id, a) :: rest) =
                                  if id = fmtId then Entry (clone, a) :: rest
                                  else Entry (id, a) :: replaceAfe rest
                              | replaceAfe (Marker :: rest) = Marker :: replaceAfe rest
                            val () = #activeFormatting tb := replaceAfe (!(#activeFormatting tb))

                            val stackWithoutFmt = List.filter (fn id => id <> fmtId) (!(#openStack tb))
                            fun insertClone [] = [clone]
                              | insertClone (x :: xs) =
                                  if x = furthestBlock then clone :: x :: xs
                                  else x :: insertClone xs
                            val () = #openStack tb := insertClone stackWithoutFmt
                          in
                            outerLoop (count + 1)
                          end
                  end
    in
      outerLoop 0
    end

  fun reconstructActiveFormattingElements (tb : tree_builder) =
    case !(#activeFormatting tb) of
        [] => ()
      | Marker :: _ => ()
      | Entry (topId, _) :: _ =>
          if isNodeInOpenStack (tb, topId) then ()
          else
            let
              fun collectUnopened [] acc = acc
                | collectUnopened (Marker :: _) acc = acc
                | collectUnopened (Entry (id, attrs) :: rest) acc =
                    if isNodeInOpenStack (tb, id) then acc
                    else collectUnopened rest ((id, attrs) :: acc)
              val toReconstruct = collectUnopened (!(#activeFormatting tb)) []
              fun rebuild [] = ()
                | rebuild ((oldId, attrs) :: rest) =
                    let
                      val ns = elementNs (tb, oldId)
                      val tag = elementTag (tb, oldId)
                      val newId = insertElement (tb, ns, tag, attrs)
                      val () =
                        #activeFormatting tb :=
                          List.map (fn Entry (id, a) => if id = oldId then Entry (newId, a) else Entry (id, a)
                                     | Marker => Marker) (!(#activeFormatting tb))
                    in
                      rebuild rest
                    end
            in
              rebuild toReconstruct
            end



  fun resetInsertionMode (tb : tree_builder) =
    let
      fun walk [] = #mode tb := InBody
        | walk (id :: rest) =
            let
              val tag = elementTag (tb, id)
              (* In the fragment case the context element stands in for the
                 bottommost node of the stack (WHATWG §13.2.4.1). *)
              val isLast = List.null rest orelse isContextNode (tb, id)
            in
              case tag of
                  "select" => #mode tb := InSelect
                | "td" => if not isLast then #mode tb := InCell else #mode tb := InBody
                | "th" => if not isLast then #mode tb := InCell else #mode tb := InBody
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

  fun dropLeadingWhitespace (s : string) : string =
    let
      val n = String.size s
      fun loop i =
        if i >= n then ""
        else
          let val c = String.sub (s, i)
          in
            if c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\012" then
              loop (i + 1)
            else String.extract (s, i, NONE)
          end
    in
      loop 0
    end

  (* §13.2.6.4.7 end tags in body for HTML elements (other than body, html, p). *)
  fun htmlEndTag (tb : tree_builder, name : string) =
    let
      fun isBlockEnd n =
        List.exists (fn s => s = n)
          ["address", "article", "aside", "blockquote", "button", "center", "details", "dialog",
           "dir", "div", "dl", "fieldset", "figcaption", "figure", "footer", "header", "hgroup",
           "listing", "main", "menu", "nav", "ol", "pre", "search", "section", "summary", "ul"]
      fun err () = addError (tb, "unexpected-end-tag-in-body", "unexpected end tag: </" ^ name ^ ">")
    in
      if isBlockEnd name then
        if not (hasElementInScope (tb, name, HtmlNs)) then err ()
        else (generateImpliedEndTags (tb, NONE); popUntil (tb, name, HtmlNs))
      else if name = "form" then
        if hasTemplateOnStack tb then
          if not (hasElementInScope (tb, "form", HtmlNs)) then err ()
          else (generateImpliedEndTags (tb, NONE); popUntil (tb, "form", HtmlNs))
        else
          (case !(#formId tb) of
               NONE => err ()
             | SOME fid =>
                 (#formId tb := NONE;
                  if not (hasNodeInScope (tb, fid)) then err ()
                  else (generateImpliedEndTags (tb, NONE); removeFromStack (tb, fid))))
      else if name = "li" then
        if not (hasElementInListItemScope (tb, "li")) then err ()
        else (generateImpliedEndTags (tb, SOME "li"); popUntil (tb, "li", HtmlNs))
      else if name = "dd" orelse name = "dt" then
        if not (hasElementInScope (tb, name, HtmlNs)) then err ()
        else (generateImpliedEndTags (tb, SOME name); popUntil (tb, name, HtmlNs))
      else if isHeadingTag name then
        if not (hasHeadingInScope tb) then err ()
        else
          let
            val () = generateImpliedEndTags (tb, NONE)
            fun loop () =
              case !(#openStack tb) of
                  id :: _ =>
                    if isContextNode (tb, id) then ()
                    else
                      let val t = elementTag (tb, id)
                      in
                        case popElement tb of
                            NONE => ()
                          | SOME _ => if isHeadingTag t andalso elementNs (tb, id) = HtmlNs then () else loop ()
                      end
                | [] => ()
          in
            loop ()
          end
      else if isFormattingTag name then
        adoptionAgency (tb, name)
      else if name = "applet" orelse name = "marquee" orelse name = "object" then
        if not (hasElementInScope (tb, name, HtmlNs)) then err ()
        else (generateImpliedEndTags (tb, NONE); popUntil (tb, name, HtmlNs); clearActiveFormattingToMarker tb)
      else if name = "br" then
        (err ();
         reconstructActiveFormattingElements tb;
         ignore (insertElement (tb, HtmlNs, "br", []));
         ignore (popElement tb);
         #framesetOk tb := false)
      else
        anyOtherEndTag (tb, name)
    end

  fun processToken (tb : tree_builder, tok : HtmlStream.token) : unit =
    if !(#skipNextNewline tb) then
      let
        val () = #skipNextNewline tb := false
      in
        case tok of
            HtmlStream.Characters s =>
              let
                val s' = if String.isPrefix "\n" s then String.extract (s, 1, NONE) else s
              in
                if s' = "" then ()
                else processTokenLoop (tb, HtmlStream.Characters s')
              end
          | other => processTokenLoop (tb, other)
      end
    else
      processTokenLoop (tb, tok)

  and processTokenLoop (tb : tree_builder, tok : HtmlStream.token) : unit =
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
                                   orelse String.isPrefix "-//w3c//dtd html 4.0 frameset" pl
                                   orelse (systemId = NONE andalso
                                           (String.isPrefix "-//w3c//dtd html 4.01 transitional" pl
                                            orelse String.isPrefix "-//w3c//dtd html 4.01 frameset" pl)) then Quirks
                                else if String.isPrefix "-//w3c//dtd xhtml 1.0" pl
                                        orelse (systemId <> NONE andalso
                                                (String.isPrefix "-//w3c//dtd html 4.01 transitional" pl
                                                 orelse String.isPrefix "-//w3c//dtd html 4.01 frameset" pl)) then LimitedQuirks
                                else NoQuirks
                              end
                          | NONE =>
                              (case systemId of
                                   SOME sys =>
                                     let val sysl = HtmlTables.lowerStr sys
                                     in
                                       if sysl = "http://www.ibm.com/data/dtd/v11/ibmxhtml1-transitional.dtd"
                                          orelse sysl = "http://www.ibm.com/data/dtd/v11/ibmxhtml10.dtd"
                                          orelse sysl = "http://www.ibm.com/data/dtd/v11/ibmxhtml.dtd" then Quirks
                                       else NoQuirks
                                     end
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
                 let val s' = dropLeadingWhitespace s
                 in
                   if s' = "" then ()
                   else
                     let val hid = insertElement (tb, HtmlNs, "html", [])
                     in #mode tb := BeforeHead; processToken (tb, HtmlStream.Characters s') end
                 end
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
                 let val s' = dropLeadingWhitespace s
                 in
                   if s' = "" then ()
                   else
                     let val hid = insertElement (tb, HtmlNs, "head", [])
                     in #headId tb := SOME hid; #mode tb := InHead; processToken (tb, HtmlStream.Characters s') end
                 end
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
             | HtmlStream.StartTag {name = "noscript", attributes, ...} =>
                 if HtmlConfig.scriptingOf (#cfg tb) then
                   let val eid = insertElement (tb, HtmlNs, "noscript", attributes)
                   in #origMode tb := InHead; #mode tb := TextMode end
                 else
                   let val eid = insertElement (tb, HtmlNs, "noscript", attributes)
                   in #mode tb := InHeadNoscript end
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
               HtmlStream.Comment s => insertComment (tb, s)
             | HtmlStream.Characters s =>
                 if isAllWhitespace s then insertText (tb, s)
                 else
                   (addError (tb, "unexpected-token-in-head-noscript", "unexpected token in noscript");
                    ignore (popElement tb);
                    #mode tb := InHead;
                    processToken (tb, tok))
             | HtmlStream.StartTag {name = "link", attributes, ...} =>
                 let val eid = insertElement (tb, HtmlNs, "link", attributes)
                 in ignore (popElement tb) end
             | HtmlStream.StartTag {name = "meta", attributes, ...} =>
                 let val eid = insertElement (tb, HtmlNs, "meta", attributes)
                 in ignore (popElement tb) end
             | HtmlStream.StartTag {name = "style", attributes, ...} =>
                 let val eid = insertElement (tb, HtmlNs, "style", attributes)
                 in #origMode tb := InHeadNoscript; #mode tb := TextMode end
             | HtmlStream.EndTag {name = "noscript", ...} =>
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
                 else
                   let val bid = insertElement (tb, HtmlNs, "body", [])
                   in #mode tb := InBody; processToken (tb, tok) end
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
          if (currentNamespace tb = SvgNs orelse currentNamespace tb = MathMlNs) andalso
             (case tok of HtmlStream.StartTag {name, ...} => isBreakoutTag name | _ => false) then
            (popUntilHtmlContext tb; processToken (tb, tok))
          else
          (case tok of
               HtmlStream.Comment s => insertComment (tb, s)
             | HtmlStream.Characters s =>
                 if isAllWhitespace s then insertText (tb, s)
                 else (reconstructActiveFormattingElements tb; insertText (tb, s))
             | HtmlStream.StartTag {name = "html", attributes, ...} =>
                 (addError (tb, "unexpected-html-start-tag", "unexpected <html> in body");
                  mergeHtmlAttrs (tb, attributes))
             | HtmlStream.StartTag {name = "body", attributes, ...} =>
                 (addError (tb, "unexpected-body-start-tag", "unexpected <body> in body");
                  mergeBodyAttrs (tb, attributes))
             | HtmlStream.StartTag {name = "head", ...} =>
                 addError (tb, "unexpected-head-start-tag", "unexpected <head> in body")
             | HtmlStream.StartTag {name, attributes, selfClosing} =>
                 let
                   fun closeP () = if hasElementInButtonScope (tb, "p") then closePElement tb else ()
                   fun insert n = insertElement (tb, HtmlNs, n, attributes)
                   fun insertVoid n = (ignore (insert n); ignore (popElement tb))
                   fun isClosePBlock n =
                     List.exists (fn s => s = n)
                       ["address", "article", "aside", "blockquote", "center", "details", "dialog",
                        "dir", "div", "dl", "fieldset", "figcaption", "figure", "footer", "header",
                        "hgroup", "main", "menu", "nav", "ol", "p", "search", "section", "summary", "ul"]
                 in
                   if currentNamespace tb <> HtmlNs andalso name <> "svg" andalso name <> "math" then
                     (* Foreign content that is not a breakout tag stays in its namespace. *)
                     let
                       val ns = currentNamespace tb
                       val eid = insertElement (tb, ns, name, attributes)
                     in
                       if selfClosing then ignore (popElement tb) else ()
                     end
                   else if name = "svg" orelse name = "math" then
                     (reconstructActiveFormattingElements tb;
                      let val eid = insertElement (tb, if name = "svg" then SvgNs else MathMlNs, name, attributes)
                      in if selfClosing then ignore (popElement tb) else () end)
                   else if isClosePBlock name then
                     (closeP (); ignore (insert name))
                   else if isHeadingTag name then
                     (closeP ();
                      if isHeadingTag (elementTag (tb, currentElement tb)) andalso elementNs (tb, currentElement tb) = HtmlNs then
                        (addError (tb, "nested-heading", "heading inside heading"); ignore (popElement tb))
                      else ();
                      ignore (insert name))
                   else if name = "pre" orelse name = "listing" then
                     (closeP ();
                      ignore (insert name);
                      #framesetOk tb := false;
                      #skipNextNewline tb := true)
                   else if name = "form" then
                     if Option.isSome (!(#formId tb)) andalso not (hasTemplateOnStack tb) then
                       addError (tb, "unexpected-form-start-tag", "nested <form> ignored")
                     else
                       (closeP ();
                        let val fid = insert "form"
                        in if hasTemplateOnStack tb then () else #formId tb := SOME fid end)
                   else if name = "li" then
                     (#framesetOk tb := false; closeLiElement tb; closeP (); ignore (insert "li"))
                   else if name = "dd" orelse name = "dt" then
                     (#framesetOk tb := false; closeDdOrDtElement tb; closeP (); ignore (insert name))
                   else if name = "plaintext" then
                     (closeP (); ignore (insert "plaintext"))
                   else if name = "button" then
                     ((if hasElementInScope (tb, "button", HtmlNs) then
                         (addError (tb, "nested-button", "nested <button>");
                          generateImpliedEndTags (tb, NONE);
                          popUntil (tb, "button", HtmlNs))
                       else ());
                      reconstructActiveFormattingElements tb;
                      ignore (insert "button");
                      #framesetOk tb := false)
                   else if name = "a" then
                     ((case findFormattingElement (tb, "a") of
                           SOME (aid, _) =>
                             (addError (tb, "unexpected-start-tag-implies-end-tag", "nested <a>");
                              adoptionAgency (tb, "a");
                              removeFormattingElement (tb, aid);
                              removeFromStack (tb, aid))
                         | NONE => ());
                      reconstructActiveFormattingElements tb;
                      let val eid = insert "a"
                      in pushActiveFormatting (tb, eid, attributes) end)
                   else if name = "nobr" then
                     (reconstructActiveFormattingElements tb;
                      if hasElementInScope (tb, "nobr", HtmlNs) then
                        (addError (tb, "unexpected-start-tag-implies-end-tag", "nested <nobr>");
                         adoptionAgency (tb, "nobr");
                         reconstructActiveFormattingElements tb)
                      else ();
                      let val eid = insert "nobr"
                      in pushActiveFormatting (tb, eid, attributes) end)
                   else if isFormattingTag name then
                     (reconstructActiveFormattingElements tb;
                      let val eid = insert name
                      in pushActiveFormatting (tb, eid, attributes) end)
                   else if name = "applet" orelse name = "marquee" orelse name = "object" then
                     (reconstructActiveFormattingElements tb;
                      ignore (insert name);
                      pushMarker tb;
                      #framesetOk tb := false)
                   else if name = "table" then
                     ((if docQuirks tb <> Quirks then closeP () else ());
                      ignore (insert "table");
                      #framesetOk tb := false;
                      #mode tb := InTable)
                   else if name = "area" orelse name = "br" orelse name = "embed" orelse name = "img"
                           orelse name = "keygen" orelse name = "wbr" orelse name = "input" then
                     (reconstructActiveFormattingElements tb;
                      insertVoid name;
                      #framesetOk tb := false)
                   else if name = "image" then
                     (addError (tb, "image-start-tag", "<image> treated as <img>");
                      reconstructActiveFormattingElements tb;
                      insertVoid "img";
                      #framesetOk tb := false)
                   else if name = "param" orelse name = "source" orelse name = "track"
                           orelse name = "base" orelse name = "basefont" orelse name = "bgsound"
                           orelse name = "link" orelse name = "meta" then
                     insertVoid name
                   else if name = "hr" then
                     (closeP (); insertVoid "hr"; #framesetOk tb := false)
                   else if name = "textarea" then
                     (ignore (insert "textarea");
                      #origMode tb := InBody;
                      #mode tb := TextMode;
                      #framesetOk tb := false;
                      #skipNextNewline tb := true)
                   else if name = "xmp" then
                     (closeP ();
                      reconstructActiveFormattingElements tb;
                      #framesetOk tb := false;
                      ignore (insert "xmp"))
                   else if name = "iframe" then
                     (#framesetOk tb := false; ignore (insert "iframe"))
                   else if name = "select" then
                     (reconstructActiveFormattingElements tb;
                      ignore (insert "select");
                      #framesetOk tb := false;
                      #mode tb := selectMode tb)
                   else if name = "optgroup" orelse name = "option" then
                     ((if elementTag (tb, currentElement tb) = "option" andalso elementNs (tb, currentElement tb) = HtmlNs
                       then ignore (popElement tb) else ());
                      reconstructActiveFormattingElements tb;
                      ignore (insert name))
                   else if name = "template" then
                     (ignore (insert "template");
                      pushMarker tb;
                      #templateModes tb := InTemplate :: !(#templateModes tb);
                      #mode tb := InTemplate)
                   else if name = "caption" orelse name = "col" orelse name = "colgroup"
                           orelse name = "frame" orelse name = "head" orelse name = "tbody"
                           orelse name = "td" orelse name = "tfoot" orelse name = "th"
                           orelse name = "thead" orelse name = "tr" orelse name = "frameset" then
                     addError (tb, "unexpected-start-tag-in-body", "unexpected <" ^ name ^ "> in body")
                   else if name = "script" orelse name = "style" orelse name = "title"
                           orelse name = "noframes" orelse name = "noembed" orelse name = "noscript" then
                     (* Raw-text content is tokenized by the context-tracking tokenizer;
                        the end tag closes the element through "any other end tag". *)
                     ignore (insert name)
                   else
                     (reconstructActiveFormattingElements tb;
                      ignore (insert name))
                 end
             | HtmlStream.EndTag {name = "body", ...} =>
                 if isFragment tb then addError (tb, "unexpected-end-tag-in-body", "unexpected </body>")
                 else if hasElementInScope (tb, "body", HtmlNs) then
                   #mode tb := AfterBody
                 else addError (tb, "unexpected-end-tag-in-body", "unexpected </body>")
             | HtmlStream.EndTag {name = "html", ...} =>
                 if isFragment tb then addError (tb, "unexpected-end-tag-in-body", "unexpected </html>")
                 else if hasElementInScope (tb, "body", HtmlNs) then
                   (#mode tb := AfterBody; processToken (tb, tok))
                 else addError (tb, "unexpected-end-tag-in-body", "unexpected </html>")
             | HtmlStream.EndTag {name = "p", ...} =>
                 if hasElementInButtonScope (tb, "p") then
                   closePElement tb
                 else
                   (addError (tb, "unexpected-end-tag-in-body", "unexpected </p>");
                    ignore (insertElement (tb, HtmlNs, "p", []));
                    closePElement tb)
             | HtmlStream.EndTag {name, ...} =>
                 if elementNs (tb, currentElement tb) <> HtmlNs then
                   (* §13.2.6.5 any other end tag in foreign content *)
                   let
                     fun loop [] = ()
                       | loop (id :: rest) =
                           if isContextNode (tb, id) then ()
                           else if elementNs (tb, id) = HtmlNs then htmlEndTag (tb, name)
                           else if HtmlTables.lowerStr (elementTag (tb, id)) = name then popUntilId (tb, id)
                           else loop rest
                   in
                     loop (!(#openStack tb))
                   end
                 else htmlEndTag (tb, name)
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
                 (clearStackToTableContext tb;
                  pushMarker tb;
                  ignore (insertElement (tb, HtmlNs, "caption", attributes));
                  #mode tb := InCaption)
             | HtmlStream.StartTag {name = "colgroup", attributes, ...} =>
                 (clearStackToTableContext tb;
                  ignore (insertElement (tb, HtmlNs, "colgroup", attributes));
                  #mode tb := InColumnGroup)
             | HtmlStream.StartTag {name = "col", ...} =>
                 (clearStackToTableContext tb;
                  ignore (insertElement (tb, HtmlNs, "colgroup", []));
                  #mode tb := InColumnGroup;
                  processToken (tb, tok))
             | HtmlStream.StartTag {name = "table", ...} =>
                 (addError (tb, "unexpected-table-in-table", "nested <table>");
                  if hasElementInTableScope (tb, "table") then
                    (popUntil (tb, "table", HtmlNs); resetInsertionMode tb; processToken (tb, tok))
                  else ())
             | HtmlStream.StartTag {name = "style", attributes, ...} =>
                 ignore (insertElement (tb, HtmlNs, "style", attributes))
             | HtmlStream.StartTag {name = "script", attributes, ...} =>
                 ignore (insertElement (tb, HtmlNs, "script", attributes))
             | HtmlStream.StartTag {name = "template", attributes, ...} =>
                 (ignore (insertElement (tb, HtmlNs, "template", attributes));
                  pushMarker tb;
                  #templateModes tb := InTemplate :: !(#templateModes tb);
                  #mode tb := InTemplate)
             | HtmlStream.StartTag {name = "input", attributes, ...} =>
                 if List.exists (fn ({name = n, value = v} : HtmlStream.raw_attr) =>
                                    n = "type" andalso HtmlTables.lowerStr v = "hidden") attributes then
                   (addError (tb, "unexpected-hidden-input-in-table", "hidden <input> in table");
                    ignore (insertElement (tb, HtmlNs, "input", attributes));
                    ignore (popElement tb))
                 else
                   let val saved = !(#mode tb)
                   in
                     #fosterParenting tb := true;
                     #mode tb := InBody;
                     processToken (tb, tok);
                     #fosterParenting tb := false;
                     if !(#mode tb) = InBody then #mode tb := saved else ()
                   end
             | HtmlStream.StartTag {name = "form", attributes, ...} =>
                 (case (if hasTemplateOnStack tb then SOME 0 else Option.map (fn _ => 0) (!(#formId tb))) of
                      SOME _ => addError (tb, "unexpected-form-in-table", "unexpected <form> in table")
                    | NONE =>
                        let
                          val fid = insertElement (tb, HtmlNs, "form", attributes)
                        in
                          #formId tb := SOME fid;
                          ignore (popElement tb)
                        end)
             | HtmlStream.StartTag {name, attributes, ...} =>
                 if name = "tbody" orelse name = "thead" orelse name = "tfoot" then
                   (clearStackToTableContext tb;
                    ignore (insertElement (tb, HtmlNs, name, attributes));
                    #mode tb := InTableBody)
                 else if name = "tr" then
                   (clearStackToTableContext tb;
                    ignore (insertElement (tb, HtmlNs, "tbody", []));
                    #mode tb := InTableBody;
                    processToken (tb, tok))
                 else if name = "td" orelse name = "th" then
                   (clearStackToTableContext tb;
                    ignore (insertElement (tb, HtmlNs, "tbody", []));
                    #mode tb := InTableBody;
                    processToken (tb, tok))
                 else
                   (* Foster parenting *)
                   let val saved = !(#mode tb)
                   in
                     #fosterParenting tb := true;
                     #mode tb := InBody;
                     processToken (tb, tok);
                     #fosterParenting tb := false;
                     if !(#mode tb) = InBody then #mode tb := saved else ()
                   end
             | HtmlStream.EndTag {name = "table", ...} =>
                 if hasElementInTableScope (tb, "table") then
                   (popUntil (tb, "table", HtmlNs); resetInsertionMode tb)
                 else addError (tb, "unexpected-end-tag-in-table", "unexpected </table>")
             | HtmlStream.EndTag {name, ...} =>
                 if name = "body" orelse name = "caption" orelse name = "col" orelse name = "colgroup"
                    orelse name = "html" orelse name = "tbody" orelse name = "td" orelse name = "tfoot"
                    orelse name = "th" orelse name = "thead" orelse name = "tr" then
                   addError (tb, "unexpected-end-tag-in-table", "unexpected </" ^ name ^ "> in table")
                 else
                   (#fosterParenting tb := true;
                    #mode tb := InBody;
                    processToken (tb, tok);
                    #fosterParenting tb := false;
                    if !(#mode tb) = InBody then #mode tb := InTable else ())
             | _ =>
                 (#fosterParenting tb := true;
                  #mode tb := InBody;
                  processToken (tb, tok);
                  #fosterParenting tb := false;
                  if !(#mode tb) = InBody then #mode tb := InTable else ()))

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
                     (* §13.2.6.4.10: non-whitespace table text is processed with
                        the "in body" character rules under foster parenting. *)
                     (#fosterParenting tb := true;
                      reconstructActiveFormattingElements tb;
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
             | HtmlStream.StartTag {name, ...} =>
                 if name = "caption" orelse name = "col" orelse name = "colgroup"
                    orelse name = "tbody" orelse name = "td" orelse name = "tfoot"
                    orelse name = "th" orelse name = "thead" orelse name = "tr" then
                   if hasElementInTableScope (tb, "caption") then
                     (popUntil (tb, "caption", HtmlNs);
                      clearActiveFormattingToMarker tb;
                      #mode tb := InTable;
                      processToken (tb, tok))
                   else
                     addError (tb, "unexpected-token-in-caption", "unexpected token in caption")
                 else
                   let val saved = !(#mode tb)
                   in
                     #mode tb := InBody;
                     processToken (tb, tok);
                     if !(#mode tb) = InBody then #mode tb := saved else ()
                   end
             | HtmlStream.EndTag {name = "table", ...} =>
                 if hasElementInTableScope (tb, "caption") then
                   (popUntil (tb, "caption", HtmlNs);
                    clearActiveFormattingToMarker tb;
                    #mode tb := InTable;
                    processToken (tb, tok))
                 else
                   addError (tb, "unexpected-end-tag-in-caption", "unexpected </table> in caption")
             | HtmlStream.EndTag {name, ...} =>
                 if name = "body" orelse name = "col" orelse name = "colgroup"
                    orelse name = "html" orelse name = "tbody" orelse name = "td"
                    orelse name = "tfoot" orelse name = "th" orelse name = "thead"
                    orelse name = "tr" then
                   addError (tb, "unexpected-end-tag-in-caption", "unexpected end tag in caption: </" ^ name ^ ">")
                 else
                   let val saved = !(#mode tb)
                   in
                     #mode tb := InBody;
                     processToken (tb, tok);
                     if !(#mode tb) = InBody then #mode tb := saved else ()
                   end
             | _ =>
                 let val saved = !(#mode tb)
                 in
                   #mode tb := InBody;
                   processToken (tb, tok);
                   if !(#mode tb) = InBody then #mode tb := saved else ()
                 end)

      | InColumnGroup =>
          (case tok of
               HtmlStream.Characters s =>
                 if isAllWhitespace s then insertText (tb, s)
                 else
                   let
                     val n = String.size s
                     fun wsPrefix i =
                       if i < n andalso (case String.sub (s, i) of
                                             #" " => true | #"\t" => true | #"\n" => true
                                           | #"\r" => true | #"\012" => true | _ => false)
                       then wsPrefix (i + 1) else i
                     val k = wsPrefix 0
                   in
                     insertText (tb, String.substring (s, 0, k));
                     if elementTag (tb, currentElement tb) = "colgroup" andalso not (isContextNode (tb, currentElement tb)) then
                       (ignore (popElement tb); #mode tb := InTable; processToken (tb, HtmlStream.Characters (String.extract (s, k, NONE))))
                     else addError (tb, "unexpected-characters-in-column-group", "unexpected text in <colgroup>")
                   end
             | HtmlStream.Comment s => insertComment (tb, s)
             | HtmlStream.StartTag {name = "col", attributes, ...} =>
                 let val eid = insertElement (tb, HtmlNs, "col", attributes)
                 in ignore (popElement tb) end
             | HtmlStream.StartTag {name = "template", attributes, ...} =>
                 (ignore (insertElement (tb, HtmlNs, "template", attributes));
                  pushMarker tb;
                  #templateModes tb := InTemplate :: !(#templateModes tb);
                  #mode tb := InTemplate)
             | HtmlStream.EndTag {name = "colgroup", ...} =>
                 if elementTag (tb, currentElement tb) = "colgroup" andalso not (isContextNode (tb, currentElement tb)) then
                   (ignore (popElement tb); #mode tb := InTable)
                 else addError (tb, "unexpected-end-tag-in-column-group", "unexpected </colgroup>")
             | HtmlStream.EndTag {name = "col", ...} =>
                 addError (tb, "unexpected-end-tag-in-column-group", "unexpected </col>")
             | HtmlStream.Eof => ()
             | _ =>
                 if elementTag (tb, currentElement tb) = "colgroup" andalso not (isContextNode (tb, currentElement tb)) then
                   (ignore (popElement tb); #mode tb := InTable; processToken (tb, tok))
                 else addError (tb, "unexpected-token-in-column-group", "unexpected token in <colgroup>"))

      | InTableBody =>
          (case tok of
               HtmlStream.Characters s =>
                 if isAllWhitespace s then insertText (tb, s)
                 else
                   (#pendingTableText tb := [s];
                    #origMode tb := InTableBody;
                    #mode tb := InTableText)
             | HtmlStream.Comment s => insertComment (tb, s)
             | HtmlStream.StartTag {name = "tr", attributes, ...} =>
                 (clearStackToTableBodyContext tb;
                  ignore (insertElement (tb, HtmlNs, "tr", attributes));
                  #mode tb := InRow)
             | HtmlStream.StartTag {name, ...} =>
                 if name = "th" orelse name = "td" then
                   (clearStackToTableBodyContext tb;
                    ignore (insertElement (tb, HtmlNs, "tr", []));
                    #mode tb := InRow;
                    processToken (tb, tok))
                 else if name = "caption" orelse name = "col" orelse name = "colgroup"
                         orelse name = "tbody" orelse name = "tfoot" orelse name = "thead" then
                   if hasElementInTableScope (tb, "tbody") orelse hasElementInTableScope (tb, "thead") orelse hasElementInTableScope (tb, "tfoot") then
                     (clearStackToTableBodyContext tb;
                      ignore (popElement tb);
                      #mode tb := InTable;
                      processToken (tb, tok))
                   else
                     addError (tb, "unexpected-table-subtag-in-table-body", "unexpected start tag in table body: <" ^ name ^ ">")
                 else
                   let val saved = !(#mode tb)
                   in
                     #mode tb := InTable;
                     processToken (tb, tok);
                     if !(#mode tb) = InTable then #mode tb := saved else ()
                   end
             | HtmlStream.EndTag {name, ...} =>
                 if name = "tbody" orelse name = "thead" orelse name = "tfoot" then
                   if hasElementInTableScope (tb, name) then
                     (clearStackToTableBodyContext tb; ignore (popElement tb); #mode tb := InTable)
                   else addError (tb, "unexpected-end-tag-in-table-body", "unexpected end tag")
                 else if name = "table" then
                   if hasElementInTableScope (tb, "tbody") orelse hasElementInTableScope (tb, "thead") orelse hasElementInTableScope (tb, "tfoot") then
                     (clearStackToTableBodyContext tb; ignore (popElement tb); #mode tb := InTable; processToken (tb, tok))
                   else addError (tb, "unexpected-end-tag-in-table-body", "unexpected end tag")
                 else if name = "body" orelse name = "caption" orelse name = "col" orelse name = "colgroup"
                         orelse name = "html" orelse name = "td" orelse name = "th" orelse name = "tr" then
                   addError (tb, "unexpected-end-tag-in-table-body", "unexpected end tag")
                 else
                   let val saved = !(#mode tb)
                   in
                     #mode tb := InTable;
                     processToken (tb, tok);
                     if !(#mode tb) = InTable then #mode tb := saved else ()
                   end
             | _ =>
                 let val saved = !(#mode tb)
                 in
                   #mode tb := InTable;
                   processToken (tb, tok);
                   if !(#mode tb) = InTable then #mode tb := saved else ()
                 end)

      | InRow =>
          let
            (* clear the stack back to a table row context *)
            fun clearToRow () =
              case !(#openStack tb) of
                  id :: _ =>
                    if isContextNode (tb, id) then ()
                    else
                      (case elementTag (tb, id) of
                           "tr" => () | "template" => () | "html" => ()
                         | _ => (case popElement tb of NONE => () | SOME _ => clearToRow ()))
                | [] => ()
            fun closeRow () =
              (clearToRow ();
               (if elementTag (tb, currentElement tb) = "tr" andalso not (isContextNode (tb, currentElement tb))
                then ignore (popElement tb) else ());
               #mode tb := InTableBody)
            fun asInTable () =
              let val saved = !(#mode tb)
              in
                #mode tb := InTable;
                processToken (tb, tok);
                if !(#mode tb) = InTable then #mode tb := saved else ()
              end
          in
            case tok of
                HtmlStream.Characters s =>
                  if isAllWhitespace s then insertText (tb, s)
                  else
                    (#pendingTableText tb := [s];
                     #origMode tb := InRow;
                     #mode tb := InTableText)
              | HtmlStream.Comment s => insertComment (tb, s)
              | HtmlStream.StartTag {name, attributes, ...} =>
                  if name = "th" orelse name = "td" then
                    (clearToRow ();
                     ignore (insertElement (tb, HtmlNs, name, attributes));
                     #mode tb := InCell;
                     pushMarker tb)
                  else if name = "caption" orelse name = "col" orelse name = "colgroup"
                          orelse name = "tbody" orelse name = "tfoot" orelse name = "thead"
                          orelse name = "tr" then
                    if hasElementInTableScope (tb, "tr") then
                      (closeRow (); processToken (tb, tok))
                    else
                      addError (tb, "unexpected-table-subtag-in-row", "unexpected <" ^ name ^ "> in row")
                  else asInTable ()
              | HtmlStream.EndTag {name = "tr", ...} =>
                  if hasElementInTableScope (tb, "tr") then closeRow ()
                  else addError (tb, "unexpected-end-tag-in-row", "unexpected </tr>")
              | HtmlStream.EndTag {name = "table", ...} =>
                  if hasElementInTableScope (tb, "tr") then (closeRow (); processToken (tb, tok))
                  else addError (tb, "unexpected-end-tag-in-row", "unexpected </table>")
              | HtmlStream.EndTag {name, ...} =>
                  if name = "tbody" orelse name = "tfoot" orelse name = "thead" then
                    if not (hasElementInTableScope (tb, name)) then
                      addError (tb, "unexpected-end-tag-in-row", "unexpected </" ^ name ^ ">")
                    else if not (hasElementInTableScope (tb, "tr")) then ()
                    else (closeRow (); processToken (tb, tok))
                  else if name = "body" orelse name = "caption" orelse name = "col" orelse name = "colgroup"
                          orelse name = "html" orelse name = "td" orelse name = "th" then
                    addError (tb, "unexpected-end-tag-in-row", "unexpected </" ^ name ^ ">")
                  else asInTable ()
              | _ => asInTable ()
          end

      | InCell =>
          (case tok of
               HtmlStream.StartTag {name, ...} =>
                 if name = "caption" orelse name = "col" orelse name = "colgroup"
                    orelse name = "tbody" orelse name = "td" orelse name = "tfoot"
                    orelse name = "th" orelse name = "thead" orelse name = "tr" then
                   if (hasElementInTableScope (tb, "td") orelse hasElementInTableScope (tb, "th")) then
                     (generateImpliedEndTags (tb, NONE);
                      if hasElementInTableScope (tb, "td") then popUntil (tb, "td", HtmlNs)
                      else popUntil (tb, "th", HtmlNs);
                      clearActiveFormattingToMarker tb;
                      #mode tb := InRow;
                      processToken (tb, tok))
                   else
                     addError (tb, "unexpected-table-element-in-cell", "unexpected start tag in cell: <" ^ name ^ ">")
                 else
                   let
                     val oldMode = !(#mode tb)
                     val () = #mode tb := InBody
                     val () = processToken (tb, tok)
                   in
                     if !(#mode tb) = InBody then #mode tb := oldMode else ()
                   end
             | HtmlStream.EndTag {name, ...} =>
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
                   let
                     val oldMode = !(#mode tb)
                     val () = #mode tb := InBody
                     val () = processToken (tb, tok)
                   in
                     if !(#mode tb) = InBody then #mode tb := oldMode else ()
                   end
             | _ =>
                   let
                     val oldMode = !(#mode tb)
                     val () = #mode tb := InBody
                     val () = processToken (tb, tok)
                   in
                     if !(#mode tb) = InBody then #mode tb := oldMode else ()
                   end)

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
             | HtmlStream.StartTag {name = "select", ...} =>
                 (addError (tb, "unexpected-select-in-select", "nested <select>");
                  if hasElementInSelectScope (tb, "select") then
                    (popUntil (tb, "select", HtmlNs); resetInsertionMode tb)
                  else ())
             | HtmlStream.StartTag {name = "hr", attributes, ...} =>
                 (if elementTag (tb, currentElement tb) = "option" then ignore (popElement tb) else ();
                  if elementTag (tb, currentElement tb) = "optgroup" then ignore (popElement tb) else ();
                  ignore (insertElement (tb, HtmlNs, "hr", attributes));
                  ignore (popElement tb))
             | HtmlStream.StartTag {name = "script", attributes, ...} =>
                 (ignore (insertElement (tb, HtmlNs, "script", attributes));
                  #origMode tb := selectMode tb;
                  #mode tb := TextMode)
             | HtmlStream.StartTag {name = "template", attributes, ...} =>
                 (ignore (insertElement (tb, HtmlNs, "template", attributes));
                  pushMarker tb;
                  #templateModes tb := InTemplate :: !(#templateModes tb);
                  #mode tb := InTemplate)
             | HtmlStream.EndTag {name = "template", ...} =>
                 if hasElementInScope (tb, "template", HtmlNs) then
                   (popUntil (tb, "template", HtmlNs);
                    clearActiveFormattingToMarker tb;
                    (case !(#templateModes tb) of _ :: rest => #templateModes tb := rest | [] => ());
                    resetInsertionMode tb)
                 else addError (tb, "unexpected-end-tag-in-select", "unexpected </template>")
             | HtmlStream.StartTag {name, ...} =>
                 if name = "input" orelse name = "keygen" orelse name = "textarea" then
                   if hasElementInSelectScope (tb, "select") then
                     (popUntil (tb, "select", HtmlNs);
                      resetInsertionMode tb;
                      processToken (tb, tok))
                   else
                     addError (tb, "unexpected-start-tag-in-select", "unexpected <" ^ name ^ "> in select")
                 else
                   addError (tb, "unexpected-start-tag-in-select", "unexpected start tag in select: <" ^ name ^ ">")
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
                   in #mode tb := InSelect; processToken (tb, tok); if !(#mode tb) = InSelect then #mode tb := saved else () end
             | HtmlStream.EndTag {name, ...} =>
                 if name = "caption" orelse name = "table" orelse name = "tbody" orelse name = "tfoot" orelse name = "thead" orelse name = "tr" orelse name = "td" orelse name = "th" then
                   (popUntil (tb, "select", HtmlNs); resetInsertionMode tb; processToken (tb, tok))
                 else
                   let val saved = !(#mode tb)
                   in #mode tb := InSelect; processToken (tb, tok); if !(#mode tb) = InSelect then #mode tb := saved else () end
             | _ =>
                 let val saved = !(#mode tb)
                 in #mode tb := InSelect; processToken (tb, tok); if !(#mode tb) = InSelect then #mode tb := saved else () end)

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
                 (#mode tb := InBody; processToken (tb, tok))
             | HtmlStream.EndTag {name = "html", ...} =>
                 if isFragment tb then addError (tb, "unexpected-end-tag-after-body", "unexpected </html>")
                 else #mode tb := AfterAfterBody
             | HtmlStream.Eof => ()
             | _ => (#mode tb := InBody; processToken (tb, tok)))

      | InFrameset =>
          (case tok of
               HtmlStream.StartTag {name = "frame", attributes, ...} =>
                 let val eid = insertElement (tb, HtmlNs, "frame", attributes)
                 in ignore (popElement tb) end
             | HtmlStream.StartTag {name = "frameset", attributes, ...} =>
                 ignore (insertElement (tb, HtmlNs, "frameset", attributes))
             | HtmlStream.StartTag {name = "noframes", attributes, ...} =>
                 let val eid = insertElement (tb, HtmlNs, "noframes", attributes)
                 in #origMode tb := InFrameset; #mode tb := TextMode end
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
                 else
                   let val bid = insertElement (tb, HtmlNs, "body", [])
                   in #mode tb := InBody; processToken (tb, tok) end
             | HtmlStream.Eof => ()
             | _ => (#mode tb := InBody; processToken (tb, tok)))

      | AfterAfterFrameset =>
          (case tok of
               HtmlStream.Comment s => insertCommentToDoc (tb, s)
             | HtmlStream.Eof => ()
             | _ => ())

  (* The parser never leaves adjacent text siblings (WHATWG §13.2.6.1 inserts a
     character into a preceding Text node); foster parenting and adoption can
     place text runs side by side in the arena, so they are merged on freezing. *)
  fun coalesceTexts (ns : node list) : node list =
    case ns of
        Text a :: Text b :: rest => coalesceTexts (Text (a ^ b) :: rest)
      | x :: rest => x :: coalesceTexts rest
      | [] => []

  fun freezeNode (tb : tree_builder, id : node_id) : node option =
    case getNode (tb, id) of
        AE_Doc _ => NONE
      | AE_Doctype _ => NONE
      | AE_Comment s => SOME (Comment s)
      | AE_Text strRef => SOME (Text (!strRef))
      | AE_Element {ns, tag, attributes, children, templateContent} =>
          let
            val frozenChildren = coalesceTexts (List.mapPartial (fn cid => freezeNode (tb, cid)) (!children))
            val frozenTemplate =
              case templateContent of
                  SOME tref => SOME (coalesceTexts (List.mapPartial (fn cid => freezeNode (tb, cid)) (!tref)))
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
            val frozenChildren = coalesceTexts (List.mapPartial (fn cid => freezeNode (tb, cid)) (!children))
            val frozenTemplate =
              case templateContent of
                  SOME tref => SOME (coalesceTexts (List.mapPartial (fn cid => freezeNode (tb, cid)) (!tref)))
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
        skipNextNewline = ref false,
        fragmentRoot = ref NONE,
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
      val contextId = createElement (tb, contextNs, contextTag, [])
      val () = #openStack tb := [contextId, rootId]
      val () = #fragmentRoot tb := SOME (rootId, contextId)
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

      val initMode =
        case contextTag of
            "title" => HtmlStream.RawSpec {initialState = HtmlStream.RcdataState, lastStartTag = NONE, allowCdata = false}
          | "textarea" => HtmlStream.RawSpec {initialState = HtmlStream.RcdataState, lastStartTag = NONE, allowCdata = false}
          | "style" => HtmlStream.RawSpec {initialState = HtmlStream.RawtextState, lastStartTag = NONE, allowCdata = false}
          | "xmp" => HtmlStream.RawSpec {initialState = HtmlStream.RawtextState, lastStartTag = NONE, allowCdata = false}
          | "iframe" => HtmlStream.RawSpec {initialState = HtmlStream.RawtextState, lastStartTag = NONE, allowCdata = false}
          | "noembed" => HtmlStream.RawSpec {initialState = HtmlStream.RawtextState, lastStartTag = NONE, allowCdata = false}
          | "noframes" => HtmlStream.RawSpec {initialState = HtmlStream.RawtextState, lastStartTag = NONE, allowCdata = false}
          | "script" => HtmlStream.RawSpec {initialState = HtmlStream.ScriptDataState, lastStartTag = NONE, allowCdata = false}
          | "plaintext" => HtmlStream.RawSpec {initialState = HtmlStream.PlaintextState, lastStartTag = NONE, allowCdata = false}
          | "noscript" =>
              if HtmlConfig.scriptingOf cfg then
                HtmlStream.RawSpec {initialState = HtmlStream.RawtextState, lastStartTag = NONE, allowCdata = false}
              else HtmlStream.TrackContext
          | _ => HtmlStream.TrackContext
      val r = HtmlStream.fromStringWith cfg initMode s
      val () = if contextTag = "textarea" orelse contextTag = "pre" orelse contextTag = "listing" then #skipNextNewline tb := true else ()
      fun loop () =
        case HtmlStream.next r of
            NONE => ()
          | SOME (HtmlStream.Eof, _) => processToken (tb, HtmlStream.Eof)
          | SOME (tok, _) => (processToken (tb, tok); loop ())
      val () = loop ()

      val rootChildren = !(getChildrenRef (tb, rootId))
      val fragmentNodes = coalesceTexts (List.mapPartial (fn id => freezeNode (tb, id)) rootChildren)
      val allErrors = List.revAppend (!(#errors tb), HtmlStream.errors r)
    in
      {
        nodes = fragmentNodes,
        errors = allErrors
      }
    end
end
