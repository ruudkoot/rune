(* Tree construction conforming to WHATWG HTML Living Standard section 13.2.6 & section 13.4.
   Uses an indexed node arena during parsing, frozen to immutable HtmlDom.document. *)

structure HtmlTree =
struct
  open HtmlDom

  structure Tok = HtmlTokenizer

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
    | AE_Text of CharBuf.t
    | AE_Comment of string
    | AE_ProcessingInstruction of processing_instruction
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
    | InTemplate
    | AfterBody
    | InFrameset
    | AfterFrameset
    | AfterAfterBody
    | AfterAfterFrameset

  datatype format_entry =
      Entry of node_id * Tok.raw_attr list
    | Marker
    | Bookmark

  type tree_builder = {
    cfg : HtmlConfig.config,
    arena : arena_entry DynArray.t,
    parentArr : int DynArray.t,
    docId : node_id,
    mode : insertion_mode ref,
    origMode : insertion_mode ref,
    openStack : node_id list ref,
    openStackDepth : int ref,
    activeFormatting : format_entry list ref,
    templateModes : insertion_mode list ref,
    headId : node_id option ref,
    formId : node_id option ref,
    fosterParenting : bool ref,
    framesetOk : bool ref,
    pendingTableText : string list ref,
    skipNextNewline : bool ref,
    fragmentRoot : (node_id * node_id) option ref,
    errors : HtmlPos.error list ref,
    errorCount : int ref,
    pendingSwitch : Tok.initial_state option ref,
    encTentative : bool ref,
    curEncoding : Encoding.scheme ref,
    currentSpan : HtmlPos.span ref
  }

  val dummySpan : HtmlPos.span = HtmlPos.emptySpan

  fun newTextBuf (s : string) : CharBuf.t =
    let
      val b = CharBuf.new (Int.max (32, String.size s))
    in
      CharBuf.pushString (b, s);
      b
    end

  fun allocNode (tb : tree_builder, entry : arena_entry) : node_id =
    let
      val arena = #arena tb
      val id = DynArray.length arena
      val () =
        case #maxNodes (HtmlConfig.limitsOf (#cfg tb)) of
            SOME maxN =>
              if id >= maxN then
                raise HtmlPos.HtmlError {
                  category = HtmlPos.Limit,
                  code = "max-nodes-exceeded",
                  message = "maximum DOM node count exceeded (" ^ Int.toString maxN ^ ")",
                  span = !(#currentSpan tb),
                  context = NONE
                }
              else ()
          | NONE => ()
    in
      DynArray.push (arena, entry);
      DynArray.push (#parentArr tb, ~1);
      id
    end

  fun getNode (tb : tree_builder, id : node_id) : arena_entry =
    DynArray.sub (#arena tb, id)

  fun currentElement (tb : tree_builder) : node_id =
    case !(#openStack tb) of
        x :: _ => x
      | [] => #docId tb

  fun addError (tb : tree_builder, code : string, msg : string) =
    let
      val sp = !(#currentSpan tb)
      val err : HtmlPos.error = {
        category = HtmlPos.TreeBuild,
        code = code,
        message = msg,
        span = sp,
        context = NONE
      }
    in
      if HtmlConfig.strictErrorsOf (#cfg tb) then
        raise HtmlPos.HtmlError err
      else if HtmlConfig.collectErrorsOf (#cfg tb) then
        case #maxErrors (HtmlConfig.limitsOf (#cfg tb)) of
            SOME m =>
              if !(#errorCount tb) >= m then
                raise HtmlPos.HtmlError {
                  category = HtmlPos.Limit,
                  code = "max-errors-exceeded",
                  message = "maximum parse errors exceeded",
                  span = sp,
                  context = NONE
                }
              else
                (#errors tb := err :: !(#errors tb);
                 #errorCount tb := !(#errorCount tb) + 1)
          | NONE =>
              (#errors tb := err :: !(#errors tb);
               #errorCount tb := !(#errorCount tb) + 1)
      else ()
    end

  (* An attribute as the tokenizer gave it: no namespace, literal name. *)
  fun rawAttrToAttribute (raw : Tok.raw_attr) : attribute =
    {ns = NoNs, prefix = NONE, localName = #name raw, value = #value raw}

  (* WHATWG section 13.2.6.1 "adjust foreign attributes", for SVG and MathML elements. *)
  fun adjustForeignAttr (a : attribute) : attribute =
    let
      fun mk (ns, pfx, lname) = {ns = ns, prefix = pfx, localName = lname, value = #value a}
    in
      case #localName a of
          "xlink:actuate" => mk (XlinkNs, SOME "xlink", "actuate")
        | "xlink:arcrole" => mk (XlinkNs, SOME "xlink", "arcrole")
        | "xlink:href" => mk (XlinkNs, SOME "xlink", "href")
        | "xlink:role" => mk (XlinkNs, SOME "xlink", "role")
        | "xlink:show" => mk (XlinkNs, SOME "xlink", "show")
        | "xlink:title" => mk (XlinkNs, SOME "xlink", "title")
        | "xlink:type" => mk (XlinkNs, SOME "xlink", "type")
        | "xml:lang" => mk (XmlNs, SOME "xml", "lang")
        | "xml:space" => mk (XmlNs, SOME "xml", "space")
        | "xmlns" => mk (XmlnsNs, NONE, "xmlns")
        | "xmlns:xlink" => mk (XmlnsNs, SOME "xmlns", "xlink")
        | _ => a
    end

  fun getChildrenRef (tb : tree_builder, id : node_id) : node_id list ref =
    case getNode (tb, id) of
        AE_Doc {children, ...} => children
      | AE_Element {children, templateContent, ...} =>
          (case templateContent of
               SOME tref => tref
             | NONE => children)
      | _ => ref []

  fun effectiveParentId (tb : tree_builder, parentId : node_id) : node_id =
    case !(#fragmentRoot tb) of
        SOME (rid, cid) => if parentId = cid then rid else parentId
      | NONE => parentId

  (* Children in `AE_Doc` and `AE_Element` are stored in reverse document order
     so appending and coalescing trailing text run in O(1) time. *)
  fun appendChild (tb : tree_builder, parentId : node_id, childId : node_id) =
    let
      val effParent = effectiveParentId (tb, parentId)
      val chRef = getChildrenRef (tb, effParent)
    in
      chRef := childId :: (!chRef);
      DynArray.update (#parentArr tb, childId, effParent)
    end

  fun insertBefore (tb : tree_builder, parentId : node_id, childId : node_id, siblingId : node_id) =
    let
      val effParent = effectiveParentId (tb, parentId)
      val chRef = getChildrenRef (tb, effParent)
      (* In reverse order, inserting before `siblingId` places `childId` right after it. *)
      fun splice ([], _) = childId :: (!chRef)
        | splice (x :: xs, accRev) =
            if x = siblingId then List.revAppend (accRev, x :: childId :: xs)
            else splice (xs, x :: accRev)
    in
      chRef := splice (!chRef, []);
      DynArray.update (#parentArr tb, childId, effParent)
    end

  fun removeChild (tb : tree_builder, parentId : node_id, childId : node_id) =
    let
      val effParent = effectiveParentId (tb, parentId)
      val chRef = getChildrenRef (tb, effParent)
      fun loop ([], accRev) = List.rev accRev
        | loop (x :: xs, accRev) =
            if x = childId then List.revAppend (accRev, xs)
            else loop (xs, x :: accRev)
    in
      chRef := loop (!chRef, []);
      if DynArray.sub (#parentArr tb, childId) = effParent then
        DynArray.update (#parentArr tb, childId, ~1)
      else ()
    end

  fun findParent (tb : tree_builder, childId : node_id) : node_id option =
    let
      val p = DynArray.sub (#parentArr tb, childId)
    in
      if p < 0 then NONE else SOME p
    end

  fun elementTag (tb : tree_builder, id : node_id) : string =
    case getNode (tb, id) of
        AE_Element {tag, ...} => tag
      | _ => ""

  fun elementNs (tb : tree_builder, id : node_id) : namespace =
    case getNode (tb, id) of
        AE_Element {ns, ...} => ns
      | _ => HtmlNs

  fun isFragment (tb : tree_builder) : bool =
    case !(#fragmentRoot tb) of SOME _ => true | NONE => false

  (* The fragment context element sits on the stack above the synthetic root
     so it can serve as the adjusted current node, but per WHATWG section 13.4 it is
     not on the stack of open elements: scope checks stop at it. *)
  fun isContextNode (tb : tree_builder, id : node_id) : bool =
    case !(#fragmentRoot tb) of SOME (_, cid) => id = cid | NONE => false

  (* Foster-parent `childId` relative to the last table on the stack. *)
  fun fosterPlace (tb : tree_builder, childId : node_id) =
    let
      val cur = currentElement tb
      (* WHATWG section 13.2.6.1 appropriate place for inserting a node, with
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
    if not (HtmlConfig.preserveCommentsOf (#cfg tb)) then ()
    else
      let
        val cid = allocNode (tb, AE_Comment s)
      in
        if !(#fosterParenting tb) then
          fosterInsertNode (tb, cid)
        else
          appendChild (tb, currentElement tb, cid)
      end

  fun insertCommentToDoc (tb : tree_builder, s : string) =
    if not (HtmlConfig.preserveCommentsOf (#cfg tb)) then ()
    else
      let
        val cid = allocNode (tb, AE_Comment s)
      in
        appendChild (tb, #docId tb, cid)
      end

  (* "Insert a processing instruction" (WHATWG 13.2.6.1) at the adjusted
     insertion location, as a comment is. *)
  fun insertPi (tb : tree_builder, pi : processing_instruction) =
    let
      val cid = allocNode (tb, AE_ProcessingInstruction pi)
    in
      if !(#fosterParenting tb) then
        fosterInsertNode (tb, cid)
      else
        appendChild (tb, currentElement tb, cid)
    end

  fun insertPiToDoc (tb : tree_builder, pi : processing_instruction) =
    let
      val cid = allocNode (tb, AE_ProcessingInstruction pi)
    in
      appendChild (tb, #docId tb, cid)
    end

  fun insertText (tb : tree_builder, s : string) =
    if s = "" then ()
    else if !(#fosterParenting tb) then
      let
        val tid = allocNode (tb, AE_Text (newTextBuf s))
      in
        fosterInsertNode (tb, tid)
      end
    else
      let
        val cur = effectiveParentId (tb, currentElement tb)
        val chRef = getChildrenRef (tb, cur)
      in
        case !chRef of
            lastId :: _ =>
              (case getNode (tb, lastId) of
                   AE_Text buf => CharBuf.pushString (buf, s)
                 | _ =>
                     let
                       val tid = allocNode (tb, AE_Text (newTextBuf s))
                     in
                       chRef := tid :: (!chRef);
                       DynArray.update (#parentArr tb, tid, cur)
                     end)
          | [] =>
              let
                val tid = allocNode (tb, AE_Text (newTextBuf s))
              in
                chRef := [tid];
                DynArray.update (#parentArr tb, tid, cur)
              end
      end

  fun adjustSvgAttr (a : attribute) : attribute =
    {ns = #ns a, prefix = #prefix a, localName = HtmlTables.adjustSvgAttrName (#localName a), value = #value a}

  fun adjustMathMlAttr (a : attribute) : attribute =
    case #localName a of
        "definitionurl" => {ns = #ns a, prefix = #prefix a, localName = "definitionURL", value = #value a}
      | _ => a

  fun createElement (tb : tree_builder, ns : namespace, tag : string, rawAttrs : Tok.raw_attr list) : node_id =
    let
      val actualTag = if ns = SvgNs then HtmlTables.adjustSvgTagName tag else tag
      val baseAttrs = List.map rawAttrToAttribute rawAttrs
      val attrs =
        case ns of
            SvgNs => List.map (adjustForeignAttr o adjustSvgAttr) baseAttrs
          | MathMlNs => List.map (adjustForeignAttr o adjustMathMlAttr) baseAttrs
          | HtmlNs => baseAttrs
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

  fun pushOpenElement (tb : tree_builder, id : node_id) =
    let
      val () =
        case #maxElementDepth (HtmlConfig.limitsOf (#cfg tb)) of
            SOME maxD =>
              if !(#openStackDepth tb) >= maxD then
                raise HtmlPos.HtmlError {
                  category = HtmlPos.Limit,
                  code = "max-element-depth-exceeded",
                  message = "maximum element nesting depth exceeded (" ^ Int.toString maxD ^ ")",
                  span = !(#currentSpan tb),
                  context = NONE
                }
              else ()
          | NONE => ()
    in
      #openStack tb := id :: !(#openStack tb);
      #openStackDepth tb := !(#openStackDepth tb) + 1
    end

  fun insertElement (tb : tree_builder, ns : namespace, tag : string, rawAttrs : Tok.raw_attr list) : node_id =
    let
      val eid = createElement (tb, ns, tag, rawAttrs)
    in
      if !(#fosterParenting tb) then
        fosterInsertNode (tb, eid)
      else
        appendChild (tb, currentElement tb, eid);
      pushOpenElement (tb, eid);
      eid
    end

  fun popElement (tb : tree_builder) : node_id option =
    case !(#openStack tb) of
        [_] => NONE
      | x :: xs =>
          (#openStack tb := xs;
           #openStackDepth tb := !(#openStackDepth tb) - 1;
           SOME x)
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

  fun mergeBodyAttrs (tb : tree_builder, rawAttrs : Tok.raw_attr list) : unit =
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

  fun mergeHtmlAttrs (tb : tree_builder, rawAttrs : Tok.raw_attr list) : unit =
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

  (* WHATWG section 13.2.4.2 "has an element in scope": the element types that end
     the search (the button and list item scopes add to these). *)
  fun isScopeBoundary (tb : tree_builder, id : node_id) : bool =
    let val t = elementTag (tb, id)
    in
      case elementNs (tb, id) of
          HtmlNs => List.exists (fn s => s = t) ["applet", "caption", "html", "table", "td", "th", "marquee", "object", "select", "template"]
        | MathMlNs => List.exists (fn s => s = t) ["mi", "mo", "mn", "ms", "mtext", "annotation-xml"]
        | SvgNs => List.exists (fn s => s = t) ["foreignObject", "desc", "title"]
    end

  fun hasElementInScope (tb : tree_builder, targetTag : string, targetNs : namespace) : bool =
    let
      fun check [] = false
        | check (id :: rest) =
            let
              val t = elementTag (tb, id)
              val ns = elementNs (tb, id)
            in
              if isContextNode (tb, id) then false
              else if t = targetTag andalso ns = targetNs then true
              else if isScopeBoundary (tb, id) then false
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
              else if (ns = HtmlNs andalso t = "button") orelse isScopeBoundary (tb, id) then false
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
              let val t = elementTag (tb, id); val ns = elementNs (tb, id)
              in
                if ns = HtmlNs andalso (t = "table" orelse t = "template" orelse t = "html") then ()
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
              let val t = elementTag (tb, id); val ns = elementNs (tb, id)
              in
                if ns = HtmlNs andalso (t = "tbody" orelse t = "thead" orelse t = "tfoot" orelse t = "template" orelse t = "html") then ()
                else (ignore (popElement tb); loop ())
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

  (* ---- WHATWG section 13.2.6 stack helpers used by the "in body" rules ---- *)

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
    let
      val filtered = List.filter (fn id => id <> target) (!(#openStack tb))
    in
      #openStack tb := filtered;
      #openStackDepth tb := List.length filtered
    end

  fun hasNodeInScope (tb : tree_builder, target : node_id) : bool =
    let
      fun check [] = false
        | check (id :: rest) =
            if isContextNode (tb, id) then false
            else if id = target then true
            else if isScopeBoundary (tb, id) then false
            else check rest
    in
      check (!(#openStack tb))
    end

  fun hasElementInListItemScope (tb : tree_builder, targetTag : string) : bool =
    let
      fun check [] = false
        | check (id :: rest) =
            let
              val t = elementTag (tb, id)
              val ns = elementNs (tb, id)
            in
              if isContextNode (tb, id) then false
              else if t = targetTag andalso ns = HtmlNs then true
              else if (ns = HtmlNs andalso (t = "ol" orelse t = "ul")) orelse isScopeBoundary (tb, id) then false
              else check rest
            end
    in
      check (!(#openStack tb))
    end

  fun isHeadingTag (t : string) : bool =
    t = "h1" orelse t = "h2" orelse t = "h3" orelse t = "h4" orelse t = "h5" orelse t = "h6"

  fun hasHeadingInScope (tb : tree_builder) : bool =
    List.exists (fn h => hasElementInScope (tb, h, HtmlNs)) ["h1", "h2", "h3", "h4", "h5", "h6"]

  (* section 13.2.6.3 generate implied end tags, optionally excepting one tag name. *)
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

  (* section 13.2.6.4.7 "any other end tag" in body. *)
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

  (* Push onto the list of active formatting elements with the Noah's Ark
     clause (WHATWG section 13.2.4.3): at most three entries after the last marker
     with the same tag name, namespace and attributes. *)
  fun pushActiveFormatting (tb : tree_builder, eid : node_id, attrs : Tok.raw_attr list) =
    let
      fun insertSorted (x : string * string, []) = [x]
        | insertSorted (x, y :: ys) = if #1 x <= #1 y then x :: y :: ys else y :: insertSorted (x, ys)
      fun norm (xs : Tok.raw_attr list) =
        List.foldl insertSorted [] (List.map (fn {name, value} => (name, value)) xs)
      val key = (elementTag (tb, eid), elementNs (tb, eid), norm attrs)
      fun same (id, a) = (elementTag (tb, id), elementNs (tb, id), norm a) = key
      fun matches (Marker :: _, acc) = acc
        | matches (Bookmark :: rest, acc) = matches (rest, acc)
        | matches (Entry (id, a) :: rest, acc) =
            matches (rest, if same (id, a) then id :: acc else acc)
        | matches ([], acc) = acc
      (* `ms` has oldest match at head (reversed by tail-recursive walk) *)
      val ms = matches (!(#activeFormatting tb), [])
      val afe =
        case ms of
            oldest :: _ =>
              if List.length ms >= 3 then
                List.filter (fn Entry (id, _) => id <> oldest | Marker => true | Bookmark => true) (!(#activeFormatting tb))
              else !(#activeFormatting tb)
          | [] => !(#activeFormatting tb)
    in
      #activeFormatting tb := Entry (eid, attrs) :: afe
    end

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

  fun reparentChildren (tb : tree_builder, fromId : node_id, toId : node_id) =
    let
      val effFrom = effectiveParentId (tb, fromId)
      val effTo = effectiveParentId (tb, toId)
      val fromRef = getChildrenRef (tb, effFrom)
      val toRef = getChildrenRef (tb, effTo)
      val moved = !fromRef
    in
      List.app (fn c => DynArray.update (#parentArr tb, c, effTo)) moved;
      (* Reversed lists: rev(T @ F) = rev(F) @ rev(T) *)
      toRef := moved @ (!toRef);
      fromRef := []
    end

  fun cloneFormattingElement (tb : tree_builder, origId : node_id, rawAttrs : Tok.raw_attr list) : node_id =
    createElement (tb, elementNs (tb, origId), elementTag (tb, origId), rawAttrs)

  fun findFormattingElement (tb : tree_builder, targetTag : string) : (node_id * Tok.raw_attr list) option =
    let
      fun search [] = NONE
        | search (Marker :: _) = NONE
        | search (Bookmark :: rest) = search rest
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
        | filter (Bookmark :: rest) = Bookmark :: filter rest
    in
      #activeFormatting tb := filter (!(#activeFormatting tb))
    end

  fun isNodeInOpenStack (tb : tree_builder, targetId : node_id) : bool =
    List.exists (fn id => id = targetId) (!(#openStack tb))

  fun findInAfe (tb : tree_builder, targetId : node_id) : Tok.raw_attr list option =
    let
      fun search [] = NONE
        | search (Entry (id, a) :: rest) = if id = targetId then SOME a else search rest
        | search (_ :: rest) = search rest
    in
      search (!(#activeFormatting tb))
    end

  (* WHATWG section 13.2.6.4.7 Adoption Agency Algorithm:
     outer loop strictly bounded at <= 8, inner loop strictly bounded at <= 3,
     with exact bookmark tracking in the active formatting elements list. *)
  fun adoptionAgency (tb : tree_builder, targetTag : string) =
    let
      fun insertBookmarkBefore (targetId : node_id, xs : format_entry list) : format_entry list =
        case xs of
            [] => [Bookmark]
          | (e as Entry (id, _)) :: rest =>
              if id = targetId then Bookmark :: e :: rest
              else e :: insertBookmarkBefore (targetId, rest)
          | Bookmark :: rest => insertBookmarkBefore (targetId, rest)
          | Marker :: rest => Marker :: insertBookmarkBefore (targetId, rest)

      fun moveBookmarkAfterSpec (targetId : node_id) : unit =
        let
          (* In our reversed AFE list, "immediately after targetId in spec order"
             is "immediately before targetId" in the list. *)
          val stripped = List.filter (fn Bookmark => false | _ => true) (!(#activeFormatting tb))
        in
          #activeFormatting tb := insertBookmarkBefore (targetId, stripped)
        end

      fun finalizeAfe (fmtId : node_id, newEntry : format_entry) : unit =
        let
          fun go [] = []
            | go (Entry (id, a) :: rest) =
                if id = fmtId then go rest
                else Entry (id, a) :: go rest
            | go (Bookmark :: rest) = newEntry :: go rest
            | go (Marker :: rest) = Marker :: go rest
        in
          #activeFormatting tb := go (!(#activeFormatting tb))
        end

      fun outerLoop count =
        if count >= 8 then ()
        else
          case findFormattingElement (tb, targetTag) of
              NONE => anyOtherEndTag (tb, targetTag)
            | SOME (fmtId, fmtAttrs) =>
                if not (isNodeInOpenStack (tb, fmtId)) then
                  (addError (tb, "adoption-agency-1.2", "formatting element not in open stack");
                   removeFormattingElement (tb, fmtId))
                else if not (hasNodeInScope (tb, fmtId)) then
                  addError (tb, "adoption-agency-4.4", "formatting element not in scope")
                else
                  let
                    val () =
                      if fmtId <> currentElement tb then
                        addError (tb, "adoption-agency-1.3", "formatting element is not current node")
                      else ()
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
                            (* Step 11: set bookmark to position of fmtId in AFE. *)
                            val () = moveBookmarkAfterSpec fmtId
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

                            (* Step 13: inner loop with exact > 3 eviction bound. *)
                            fun innerWalk ([], _, lastNode) = lastNode
                              | innerWalk (node :: rest, innerCount, lastNode) =
                                  if node = fmtId then lastNode
                                  else
                                    let
                                      val innerCount' = innerCount + 1
                                      val () =
                                        if innerCount' > 3 andalso Option.isSome (findInAfe (tb, node)) then
                                          removeFormattingElement (tb, node)
                                        else ()
                                    in
                                      case findInAfe (tb, node) of
                                          NONE =>
                                            (removeFromStack (tb, node);
                                             innerWalk (rest, innerCount', lastNode))
                                        | SOME rawAttrs =>
                                            let
                                              val clone = cloneFormattingElement (tb, node, rawAttrs)
                                              val () = #activeFormatting tb :=
                                                List.map (fn Entry (id, a) => if id = node then Entry (clone, a) else Entry (id, a)
                                                           | Marker => Marker
                                                           | Bookmark => Bookmark) (!(#activeFormatting tb))
                                              val () = #openStack tb :=
                                                List.map (fn id => if id = node then clone else id) (!(#openStack tb))
                                              val () =
                                                if lastNode = furthestBlock then
                                                  moveBookmarkAfterSpec clone
                                                else ()
                                              val () = case findParent (tb, lastNode) of SOME p => removeChild (tb, p, lastNode) | NONE => ()
                                              val () = appendChild (tb, clone, lastNode)
                                            in
                                              innerWalk (rest, innerCount', clone)
                                            end
                                    end

                            val lastNode = innerWalk (betweenNodes, 0, furthestBlock)
                            val () = case findParent (tb, lastNode) of SOME p => removeChild (tb, p, lastNode) | NONE => ()
                            val () =
                              if isFosterTarget (tb, commonAncestor) then
                                fosterPlace (tb, lastNode)
                              else
                                appendChild (tb, commonAncestor, lastNode)

                            val clone = cloneFormattingElement (tb, fmtId, fmtAttrs)
                            val () = reparentChildren (tb, furthestBlock, clone)
                            val () = appendChild (tb, furthestBlock, clone)

                            val () = finalizeAfe (fmtId, Entry (clone, fmtAttrs))

                            val stackWithoutFmt = List.filter (fn id => id <> fmtId) (!(#openStack tb))
                            fun insertClone [] = [clone]
                              | insertClone (x :: xs) =
                                  if x = furthestBlock then clone :: x :: xs
                                  else x :: insertClone xs
                            val newStack = insertClone stackWithoutFmt
                            val () = (#openStack tb := newStack; #openStackDepth tb := List.length newStack)
                          in
                            outerLoop (count + 1)
                          end
                  end
    in
      outerLoop 0
    end

  fun reconstructActiveFormattingElements (tb : tree_builder) =
    let
      fun topEntry [] = NONE
        | topEntry (Marker :: _) = NONE
        | topEntry (Bookmark :: rest) = topEntry rest
        | topEntry (Entry (id, _) :: _) = SOME id
    in
      case topEntry (!(#activeFormatting tb)) of
          NONE => ()
        | SOME topId =>
            if isNodeInOpenStack (tb, topId) then ()
            else
              let
                fun collectUnopened [] acc = acc
                  | collectUnopened (Marker :: _) acc = acc
                  | collectUnopened (Bookmark :: rest) acc = collectUnopened rest acc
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
                                       | Marker => Marker
                                       | Bookmark => Bookmark) (!(#activeFormatting tb))
                      in
                        rebuild rest
                      end
              in
                rebuild toReconstruct
              end
    end



  fun resetInsertionMode (tb : tree_builder) =
    let
      fun walk [] = #mode tb := InBody
        | walk (id :: rest) =
            let
              val tag = elementTag (tb, id)
              val ns = elementNs (tb, id)
              (* In the fragment case the context element stands in for the
                 bottommost node of the stack (WHATWG section 13.2.4.1). *)
              val isLast = List.null rest orelse isContextNode (tb, id)
            in
              if ns <> HtmlNs then
                if isLast then #mode tb := InBody else walk rest
              else
                case tag of
                    "td" => if not isLast then #mode tb := InCell else #mode tb := InBody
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

  (* ==== WHATWG section 13.2.6 tree construction ==== *)

  exception Reparse of Encoding.scheme

  fun isWsChar c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\012"

  (* `splitWs s` is the leading run of ASCII whitespace of `s` and the rest. *)
  fun splitWs (s : string) : string * string =
    let
      val n = size s
      fun go i = if i < n andalso isWsChar (String.sub (s, i)) then go (i + 1) else i
      val k = go 0
    in
      (String.substring (s, 0, k), String.extract (s, k, NONE))
    end

  fun onlyWs (s : string) : string = String.implode (List.filter isWsChar (String.explode s))

  fun dropNulls (tb : tree_builder, s : string) : string =
    if CharVector.exists (fn c => c = #"\000") s then
      (addError (tb, "unexpected-null-character", "NULL character ignored");
       String.implode (List.filter (fn c => c <> #"\000") (String.explode s)))
    else s

  fun replaceNulls (tb : tree_builder, s : string) : string =
    if CharVector.exists (fn c => c = #"\000") s then
      (addError (tb, "unexpected-null-character", "NULL character replaced");
       String.translate (fn #"\000" => "\239\191\189" | c => str c) s)
    else s

  fun attrValue (attrs : Tok.raw_attr list, name : string) : string option =
    case List.find (fn ({name = n, ...} : Tok.raw_attr) => n = name) attrs of
        SOME {value, ...} => SOME value
      | NONE => NONE

  fun isHtmlEl (tb : tree_builder, id : node_id, tag : string) : bool =
    not (isContextNode (tb, id)) andalso elementNs (tb, id) = HtmlNs andalso elementTag (tb, id) = tag

  fun currentIs (tb : tree_builder, tag : string) : bool =
    case !(#openStack tb) of
        id :: _ => isHtmlEl (tb, id, tag)
      | [] => false

  fun contextTag (tb : tree_builder) : string option =
    case !(#fragmentRoot tb) of
        SOME (_, cid) => if elementNs (tb, cid) = HtmlNs then SOME (elementTag (tb, cid)) else NONE
      | NONE => NONE

  fun attrsOf (tb : tree_builder, id : node_id) : attribute list =
    case getNode (tb, id) of
        AE_Element {attributes, ...} => !attributes
      | _ => []

  (* section 13.2.6.5 HTML integration points and MathML text integration points. *)
  fun isHtmlIntegrationPoint (tb : tree_builder, id : node_id) : bool =
    case (elementNs (tb, id), elementTag (tb, id)) of
        (SvgNs, "foreignObject") => true
      | (SvgNs, "desc") => true
      | (SvgNs, "title") => true
      | (MathMlNs, "annotation-xml") =>
          List.exists (fn (a : attribute) =>
                         #ns a = NoNs andalso #localName a = "encoding" andalso
                         (HtmlTables.lowerStr (#value a) = "text/html" orelse
                          HtmlTables.lowerStr (#value a) = "application/xhtml+xml"))
                      (attrsOf (tb, id))
      | _ => false

  fun isMathMlTextIntegrationPoint (tb : tree_builder, id : node_id) : bool =
    elementNs (tb, id) = MathMlNs andalso
    (case elementTag (tb, id) of
         "mi" => true | "mo" => true | "mn" => true | "ms" => true | "mtext" => true
       | _ => false)

  (* section 13.2.6.2 generic raw text and RCDATA element parsing; the tokenizer switch
     is applied by the driving sink after the token is processed. *)
  fun genericText (tb : tree_builder, name : string, attrs : Tok.raw_attr list, state : Tok.initial_state) =
    (ignore (insertElement (tb, HtmlNs, name, attrs));
     #pendingSwitch tb := SOME state;
     #origMode tb := !(#mode tb);
     #mode tb := TextMode)

  fun generateAllImpliedEndTagsThoroughly (tb : tree_builder) =
    let
      fun implied t =
        List.exists (fn s => s = t)
          ["caption", "colgroup", "dd", "dt", "li", "optgroup", "option", "p", "rb", "rp", "rt", "rtc",
           "tbody", "td", "tfoot", "th", "thead", "tr"]
      fun loop () =
        case !(#openStack tb) of
            id :: _ =>
              if not (isContextNode (tb, id)) andalso elementNs (tb, id) = HtmlNs andalso implied (elementTag (tb, id))
              then (case popElement tb of NONE => () | SOME _ => loop ())
              else ()
          | [] => ()
    in
      loop ()
    end

  fun popTemplateMode (tb : tree_builder) =
    case !(#templateModes tb) of _ :: rest => #templateModes tb := rest | [] => ()

  fun pushTemplateMode (tb : tree_builder, m : insertion_mode) =
    #templateModes tb := m :: !(#templateModes tb)

  fun templateEndTag (tb : tree_builder) =
    if not (hasTemplateOnStack tb) then
      addError (tb, "unexpected-end-tag", "unexpected </template>")
    else
      (generateAllImpliedEndTagsThoroughly tb;
       if not (currentIs (tb, "template")) then addError (tb, "end-tag-too-early", "</template> closes open elements") else ();
       popUntil (tb, "template", HtmlNs);
       clearActiveFormattingToMarker tb;
       popTemplateMode tb;
       resetInsertionMode tb)

  fun templateStartTag (tb : tree_builder, attrs : Tok.raw_attr list) =
    (ignore (insertElement (tb, HtmlNs, "template", attrs));
     pushMarker tb;
     #framesetOk tb := false;
     #mode tb := InTemplate;
     pushTemplateMode (tb, InTemplate))

  (* section 13.2.3.4 changing the encoding while parsing. *)
  fun changeEncoding (tb : tree_builder, newEnc : Encoding.scheme) =
    let
      val cur = !(#curEncoding tb)
    in
      if not (!(#encTentative tb)) then ()
      else if cur = Encoding.Utf16BE orelse cur = Encoding.Utf16LE then
        #encTentative tb := false
      else
        let
          val enc =
            case newEnc of
                Encoding.Utf16BE => Encoding.Utf8
              | Encoding.Utf16LE => Encoding.Utf8
              | Encoding.XUserDefined => Encoding.Windows1252
              | e => e
        in
          if enc = cur then #encTentative tb := false
          else raise Reparse enc
        end
    end

  fun metaEncoding (tb : tree_builder, attrs : Tok.raw_attr list) =
    if not (!(#encTentative tb)) then ()
    else
      let
        fun tryHttpEquiv () =
          case (attrValue (attrs, "http-equiv"), attrValue (attrs, "content")) of
              (SOME he, SOME content) =>
                if HtmlTables.lowerStr he = "content-type" then
                  (case HtmlEncoding.extractCharsetFromContent content of
                       SOME label =>
                         (case Encoding.fromWhatwgLabel label of SOME e => changeEncoding (tb, e) | NONE => ())
                     | NONE => ())
                else ()
            | _ => ()
      in
        case attrValue (attrs, "charset") of
            SOME label =>
              (case Encoding.fromWhatwgLabel label of
                   SOME e => changeEncoding (tb, e)
                 | NONE => tryHttpEquiv ())
          | NONE => tryHttpEquiv ()
      end

  (* section 13.2.6.4.1 quirks mode from the DOCTYPE token. *)
  fun doctypeQuirks (name : string option, publicId : string option, systemId : string option, forceQuirks : bool) : quirks_mode =
    let
      val pub = Option.map HtmlTables.lowerStr publicId
      val sys = Option.map HtmlTables.lowerStr systemId
      fun pubIs s = pub = SOME s
      fun pubStarts ps = case pub of SOME p => List.exists (fn x => String.isPrefix x p) ps | NONE => false
      val quirkPrefixes = List.map HtmlTables.lowerStr
        ["+//Silmaril//dtd html Pro v0r11 19970101//", "-//AS//DTD HTML 3.0 asWedit + extensions//",
         "-//AdvaSoft Ltd//DTD HTML 3.0 asWedit + extensions//", "-//IETF//DTD HTML 2.0 Level 1//",
         "-//IETF//DTD HTML 2.0 Level 2//", "-//IETF//DTD HTML 2.0 Strict Level 1//",
         "-//IETF//DTD HTML 2.0 Strict Level 2//", "-//IETF//DTD HTML 2.0 Strict//", "-//IETF//DTD HTML 2.0//",
         "-//IETF//DTD HTML 2.1E//", "-//IETF//DTD HTML 3.0//", "-//IETF//DTD HTML 3.2 Final//",
         "-//IETF//DTD HTML 3.2//", "-//IETF//DTD HTML 3//", "-//IETF//DTD HTML Level 0//",
         "-//IETF//DTD HTML Level 1//", "-//IETF//DTD HTML Level 2//", "-//IETF//DTD HTML Level 3//",
         "-//IETF//DTD HTML Strict Level 0//", "-//IETF//DTD HTML Strict Level 1//",
         "-//IETF//DTD HTML Strict Level 2//", "-//IETF//DTD HTML Strict Level 3//", "-//IETF//DTD HTML Strict//",
         "-//IETF//DTD HTML//", "-//Metrius//DTD Metrius Presentational//",
         "-//Microsoft//DTD Internet Explorer 2.0 HTML Strict//", "-//Microsoft//DTD Internet Explorer 2.0 HTML//",
         "-//Microsoft//DTD Internet Explorer 2.0 Tables//", "-//Microsoft//DTD Internet Explorer 3.0 HTML Strict//",
         "-//Microsoft//DTD Internet Explorer 3.0 HTML//", "-//Microsoft//DTD Internet Explorer 3.0 Tables//",
         "-//Netscape Comm. Corp.//DTD HTML//", "-//Netscape Comm. Corp.//DTD Strict HTML//",
         "-//O'Reilly and Associates//DTD HTML 2.0//", "-//O'Reilly and Associates//DTD HTML Extended 1.0//",
         "-//O'Reilly and Associates//DTD HTML Extended Relaxed 1.0//",
         "-//SQ//DTD HTML 2.0 HoTMetaL + extensions//",
         "-//SoftQuad Software//DTD HoTMetaL PRO 6.0::19990601::extensions to HTML 4.0//",
         "-//SoftQuad//DTD HoTMetaL PRO 4.0::19971010::extensions to HTML 4.0//",
         "-//Spyglass//DTD HTML 2.0 Extended//", "-//Sun Microsystems Corp.//DTD HotJava HTML//",
         "-//Sun Microsystems Corp.//DTD HotJava Strict HTML//", "-//W3C//DTD HTML 3 1995-03-24//",
         "-//W3C//DTD HTML 3.2 Draft//", "-//W3C//DTD HTML 3.2 Final//", "-//W3C//DTD HTML 3.2//",
         "-//W3C//DTD HTML 3.2S Draft//", "-//W3C//DTD HTML 4.0 Frameset//", "-//W3C//DTD HTML 4.0 Transitional//",
         "-//W3C//DTD HTML Experimental 19960712//", "-//W3C//DTD HTML Experimental 970421//",
         "-//W3C//DTD W3 HTML//", "-//W3O//DTD W3 HTML 3.0//", "-//WebTechs//DTD Mozilla HTML 2.0//",
         "-//WebTechs//DTD Mozilla HTML//"]
      val html401 = ["-//w3c//dtd html 4.01 frameset//", "-//w3c//dtd html 4.01 transitional//"]
    in
      if forceQuirks orelse name <> SOME "html" then Quirks
      else if pubIs "-//w3o//dtd w3 html strict 3.0//en//" orelse pubIs "-/w3c/dtd html 4.0 transitional/en"
              orelse pubIs "html" then Quirks
      else if sys = SOME "http://www.ibm.com/data/dtd/v11/ibmxhtml1-transitional.dtd" then Quirks
      else if pubStarts quirkPrefixes then Quirks
      else if systemId = NONE andalso pubStarts html401 then Quirks
      else if pubStarts ["-//w3c//dtd xhtml 1.0 frameset//", "-//w3c//dtd xhtml 1.0 transitional//"] then LimitedQuirks
      else if systemId <> NONE andalso pubStarts html401 then LimitedQuirks
      else NoQuirks
    end

  fun setDocQuirks (tb : tree_builder, q : quirks_mode) =
    case getNode (tb, #docId tb) of
        AE_Doc {quirks, ...} => quirks := q
      | _ => ()

  (* Insert a foreign element (section 13.2.6.1 "insert a foreign element"); the
     tag and attribute adjustments happen in createElement. *)
  fun insertForeign (tb : tree_builder, ns : namespace, name : string, attrs : Tok.raw_attr list, selfClosing : bool) =
    (ignore (insertElement (tb, ns, name, attrs));
     if selfClosing then ignore (popElement tb) else ())

  fun isForeignBreakout (name : string, attrs : Tok.raw_attr list) : bool =
    List.exists (fn s => s = name)
      ["b", "big", "blockquote", "body", "br", "center", "code", "dd", "div", "dl", "dt", "em", "embed",
       "h1", "h2", "h3", "h4", "h5", "h6", "head", "hr", "i", "img", "li", "listing", "menu", "meta", "nobr",
       "ol", "p", "pre", "ruby", "s", "small", "span", "strong", "strike", "sub", "sup", "table", "tt", "u",
       "ul", "var"]
    orelse (name = "font" andalso
            List.exists (fn ({name = n, ...} : Tok.raw_attr) => n = "color" orelse n = "face" orelse n = "size") attrs)

  (* Pop until the current node is an HTML element, a MathML text integration
     point, an HTML integration point, or the fragment context. *)
  fun popToHtmlContent (tb : tree_builder) =
    case !(#openStack tb) of
        id :: _ =>
          if isContextNode (tb, id) orelse elementNs (tb, id) = HtmlNs
             orelse isMathMlTextIntegrationPoint (tb, id) orelse isHtmlIntegrationPoint (tb, id) then ()
          else (case popElement tb of NONE => () | SOME _ => popToHtmlContent tb)
      | [] => ()

  (* "in body" li / dd / dt start tags (section 13.2.6.4.7). *)
  fun closeListItems (tb : tree_builder, targets : string list) =
    let
      fun loop [] = ()
        | loop (id :: rest) =
            if isContextNode (tb, id) then ()
            else
              let val t = elementTag (tb, id)
              in
                if elementNs (tb, id) = HtmlNs andalso List.exists (fn x => x = t) targets then
                  (generateImpliedEndTags (tb, SOME t);
                   if not (currentIs (tb, t)) then addError (tb, "end-tag-too-early", "implied </" ^ t ^ "> closes open elements") else ();
                   popUntil (tb, t, HtmlNs))
                else if isSpecialElement (t, elementNs (tb, id)) andalso t <> "address" andalso t <> "div" andalso t <> "p" then ()
                else loop rest
              end
    in
      loop (!(#openStack tb))
    end

  (* section 13.2.6.4.7 end tags in body for HTML elements (other than body, html, p). *)
  fun htmlEndTag (tb : tree_builder, name : string) =
    let
      fun isBlockEnd n =
        List.exists (fn s => s = n)
          ["address", "article", "aside", "blockquote", "button", "center", "details", "dialog",
           "dir", "div", "dl", "fieldset", "figcaption", "figure", "footer", "header", "hgroup",
           "listing", "main", "menu", "nav", "ol", "pre", "search", "section", "select", "summary", "ul"]
      fun err () = addError (tb, "unexpected-end-tag", "unexpected end tag: </" ^ name ^ ">")
    in
      if isBlockEnd name then
        if not (hasElementInScope (tb, name, HtmlNs)) then err ()
        else
          (generateImpliedEndTags (tb, NONE);
           if not (currentIs (tb, name)) then err () else ();
           popUntil (tb, name, HtmlNs))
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

  (* ---- The dispatcher and the insertion modes ---- *)

  fun processToken (tb : tree_builder, tok : Tok.token) : unit =
    if !(#skipNextNewline tb) then
      let
        val () = #skipNextNewline tb := false
      in
        case tok of
            Tok.Characters s =>
              let
                val s' = if String.isPrefix "\n" s then String.extract (s, 1, NONE) else s
              in
                if s' = "" then () else dispatch (tb, Tok.Characters s')
              end
          | other => dispatch (tb, other)
      end
    else
      dispatch (tb, tok)

  (* section 13.2.6 tree construction dispatcher: HTML content or foreign content. *)
  and dispatch (tb : tree_builder, tok : Tok.token) : unit =
    let
      val acn = currentElement tb
      val ns = if List.null (!(#openStack tb)) then HtmlNs else elementNs (tb, acn)
      fun html () = processWithRules (tb, !(#mode tb), tok)
    in
      if ns = HtmlNs then html ()
      else
        case tok of
            Tok.StartTag {name, ...} =>
              if isMathMlTextIntegrationPoint (tb, acn) andalso name <> "mglyph" andalso name <> "malignmark" then html ()
              else if ns = MathMlNs andalso elementTag (tb, acn) = "annotation-xml" andalso name = "svg" then html ()
              else if isHtmlIntegrationPoint (tb, acn) then html ()
              else inForeignContent (tb, tok)
          | Tok.Characters _ =>
              if isMathMlTextIntegrationPoint (tb, acn) orelse isHtmlIntegrationPoint (tb, acn) then html ()
              else inForeignContent (tb, tok)
          | Tok.Eof => html ()
          | _ => inForeignContent (tb, tok)
    end

  (* "Process the token using the rules for" a mode: the insertion mode itself
     does not change. *)
  and processWithRules (tb : tree_builder, rules : insertion_mode, tok : Tok.token) : unit =
    case rules of
        Initial => initial (tb, tok)
      | BeforeHtml => beforeHtml (tb, tok)
      | BeforeHead => beforeHead (tb, tok)
      | InHead => inHead (tb, tok)
      | InHeadNoscript => inHeadNoscript (tb, tok)
      | AfterHead => afterHead (tb, tok)
      | InBody => inBody (tb, tok)
      | TextMode => textMode (tb, tok)
      | InTable => inTable (tb, tok)
      | InTableText => inTableText (tb, tok)
      | InCaption => inCaption (tb, tok)
      | InColumnGroup => inColumnGroup (tb, tok)
      | InTableBody => inTableBody (tb, tok)
      | InRow => inRow (tb, tok)
      | InCell => inCell (tb, tok)
      | InTemplate => inTemplate (tb, tok)
      | AfterBody => afterBody (tb, tok)
      | InFrameset => inFrameset (tb, tok)
      | AfterFrameset => afterFrameset (tb, tok)
      | AfterAfterBody => afterAfterBody (tb, tok)
      | AfterAfterFrameset => afterAfterFrameset (tb, tok)

  (* section 13.2.6.5 the rules for parsing tokens in foreign content. *)
  and inForeignContent (tb : tree_builder, tok : Tok.token) : unit =
    case tok of
        Tok.Characters s =>
          let val s' = replaceNulls (tb, s)
          in insertText (tb, s'); if isAllWhitespace s' then () else #framesetOk tb := false end
      | Tok.Comment s => insertComment (tb, s)
      | Tok.ProcessingInstruction pi => insertPi (tb, pi)
      | Tok.Doctype _ => addError (tb, "unexpected-doctype", "DOCTYPE in foreign content")
      | Tok.StartTag {name, attributes, selfClosing} =>
          if isForeignBreakout (name, attributes) then
            (addError (tb, "unexpected-html-element-in-foreign-content", "<" ^ name ^ "> breaks out of foreign content");
             popToHtmlContent tb;
             processWithRules (tb, !(#mode tb), tok))
          else
            insertForeign (tb, elementNs (tb, currentElement tb), name, attributes, selfClosing)
      | Tok.EndTag {name, ...} =>
          if name = "br" orelse name = "p" then
            (addError (tb, "unexpected-html-element-in-foreign-content", "</" ^ name ^ "> in foreign content");
             popToHtmlContent tb;
             processWithRules (tb, !(#mode tb), tok))
          else if name = "script" andalso elementNs (tb, currentElement tb) = SvgNs
                  andalso elementTag (tb, currentElement tb) = "script" then
            ignore (popElement tb)
          else
            let
              val stack = !(#openStack tb)
              val () =
                case stack of
                    id :: _ =>
                      if HtmlTables.lowerStr (elementTag (tb, id)) <> name then
                        addError (tb, "unexpected-end-tag", "unexpected end tag in foreign content: </" ^ name ^ ">")
                      else ()
                  | [] => ()
              fun loop [] = ()
                | loop [_] = ()
                | loop (id :: rest) =
                    if isContextNode (tb, id) then ()
                    else if HtmlTables.lowerStr (elementTag (tb, id)) = name then popUntilId (tb, id)
                    else
                      (case rest of
                           next :: _ =>
                             if not (isContextNode (tb, next)) andalso elementNs (tb, next) = HtmlNs then
                               processWithRules (tb, !(#mode tb), tok)
                             else loop rest
                         | [] => ())
            in
              loop stack
            end
      | Tok.Eof => processWithRules (tb, !(#mode tb), tok)

  and initial (tb : tree_builder, tok : Tok.token) : unit =
    case tok of
        Tok.Characters s =>
          let val (_, rest) = splitWs s
          in
            if rest = "" then ()
            else
              (addError (tb, "expected-doctype-but-got-chars", "missing DOCTYPE");
               setDocQuirks (tb, Quirks);
               #mode tb := BeforeHtml;
               processToken (tb, Tok.Characters rest))
          end
      | Tok.Comment s => insertCommentToDoc (tb, s)
      | Tok.ProcessingInstruction pi => insertPiToDoc (tb, pi)
      | Tok.Doctype {name, publicId, systemId, forceQuirks} =>
          let
            val did = allocNode (tb, AE_Doctype {name = name, publicId = publicId, systemId = systemId})
          in
            appendChild (tb, #docId tb, did);
            setDocQuirks (tb, doctypeQuirks (name, publicId, systemId, forceQuirks));
            #mode tb := BeforeHtml
          end
      | _ =>
          (addError (tb, "expected-doctype-but-got-other", "missing DOCTYPE");
           setDocQuirks (tb, Quirks);
           #mode tb := BeforeHtml;
           processToken (tb, tok))

  and beforeHtml (tb : tree_builder, tok : Tok.token) : unit =
    let
      fun anythingElse t =
        (ignore (insertElement (tb, HtmlNs, "html", []));
         #mode tb := BeforeHead;
         processToken (tb, t))
    in
      case tok of
          Tok.Doctype _ => addError (tb, "unexpected-doctype", "unexpected DOCTYPE")
        | Tok.Comment s => insertCommentToDoc (tb, s)
        | Tok.ProcessingInstruction pi => insertPiToDoc (tb, pi)
        | Tok.Characters s =>
            let val (_, rest) = splitWs s
            in if rest = "" then () else anythingElse (Tok.Characters rest) end
        | Tok.StartTag {name = "html", attributes, ...} =>
            (ignore (insertElement (tb, HtmlNs, "html", attributes)); #mode tb := BeforeHead)
        | Tok.EndTag {name, ...} =>
            if name = "head" orelse name = "body" orelse name = "html" orelse name = "br" then anythingElse tok
            else addError (tb, "unexpected-end-tag", "unexpected end tag before <html>")
        | _ => anythingElse tok
    end

  and beforeHead (tb : tree_builder, tok : Tok.token) : unit =
    let
      fun anythingElse t =
        let val hid = insertElement (tb, HtmlNs, "head", [])
        in #headId tb := SOME hid; #mode tb := InHead; processToken (tb, t) end
    in
      case tok of
          Tok.Characters s =>
            let val (_, rest) = splitWs s
            in if rest = "" then () else anythingElse (Tok.Characters rest) end
        | Tok.Comment s => insertComment (tb, s)
        | Tok.ProcessingInstruction pi => insertPi (tb, pi)
        | Tok.Doctype _ => addError (tb, "unexpected-doctype", "unexpected DOCTYPE")
        | Tok.StartTag {name = "html", ...} => inBody (tb, tok)
        | Tok.StartTag {name = "head", attributes, ...} =>
            let val hid = insertElement (tb, HtmlNs, "head", attributes)
            in #headId tb := SOME hid; #mode tb := InHead end
        | Tok.EndTag {name, ...} =>
            if name = "head" orelse name = "body" orelse name = "html" orelse name = "br" then anythingElse tok
            else addError (tb, "unexpected-end-tag", "unexpected end tag before <head>")
        | _ => anythingElse tok
    end

  and inHead (tb : tree_builder, tok : Tok.token) : unit =
    let
      fun anythingElse t =
        (ignore (popElement tb); #mode tb := AfterHead; processToken (tb, t))
    in
      case tok of
          Tok.Characters s =>
            let val (ws, rest) = splitWs s
            in insertText (tb, ws); if rest = "" then () else anythingElse (Tok.Characters rest) end
        | Tok.Comment s => insertComment (tb, s)
        | Tok.ProcessingInstruction pi => insertPi (tb, pi)
        | Tok.Doctype _ => addError (tb, "unexpected-doctype", "unexpected DOCTYPE")
        | Tok.StartTag {name, attributes, ...} =>
            (case name of
                 "html" => inBody (tb, tok)
               | "base" => (ignore (insertElement (tb, HtmlNs, name, attributes)); ignore (popElement tb))
               | "basefont" => (ignore (insertElement (tb, HtmlNs, name, attributes)); ignore (popElement tb))
               | "bgsound" => (ignore (insertElement (tb, HtmlNs, name, attributes)); ignore (popElement tb))
               | "link" => (ignore (insertElement (tb, HtmlNs, name, attributes)); ignore (popElement tb))
               | "meta" =>
                   (ignore (insertElement (tb, HtmlNs, "meta", attributes));
                    ignore (popElement tb);
                    metaEncoding (tb, attributes))
               | "title" => genericText (tb, "title", attributes, Tok.RcdataState)
               | "noscript" =>
                   if HtmlConfig.scriptingOf (#cfg tb) then genericText (tb, "noscript", attributes, Tok.RawtextState)
                   else (ignore (insertElement (tb, HtmlNs, "noscript", attributes)); #mode tb := InHeadNoscript)
               | "noframes" => genericText (tb, name, attributes, Tok.RawtextState)
               | "style" => genericText (tb, name, attributes, Tok.RawtextState)
               | "script" => genericText (tb, "script", attributes, Tok.ScriptDataState)
               | "template" => templateStartTag (tb, attributes)
               | "head" => addError (tb, "unexpected-start-tag", "unexpected <head>")
               | _ => anythingElse tok)
        | Tok.EndTag {name, ...} =>
            (case name of
                 "head" => (ignore (popElement tb); #mode tb := AfterHead)
               | "body" => anythingElse tok
               | "html" => anythingElse tok
               | "br" => anythingElse tok
               | "template" => templateEndTag tb
               | _ => addError (tb, "unexpected-end-tag", "unexpected end tag in <head>"))
        | Tok.Eof => anythingElse tok
    end

  and inHeadNoscript (tb : tree_builder, tok : Tok.token) : unit =
    let
      fun anythingElse t =
        (addError (tb, "unexpected-token-in-head-noscript", "unexpected token in <noscript>");
         ignore (popElement tb);
         #mode tb := InHead;
         processToken (tb, t))
    in
      case tok of
          Tok.Doctype _ => addError (tb, "unexpected-doctype", "unexpected DOCTYPE")
        | Tok.StartTag {name = "html", ...} => inBody (tb, tok)
        | Tok.EndTag {name = "noscript", ...} => (ignore (popElement tb); #mode tb := InHead)
        | Tok.Characters s =>
            let val (ws, rest) = splitWs s
            in inHead (tb, Tok.Characters ws); if rest = "" then () else anythingElse (Tok.Characters rest) end
        | Tok.Comment _ => inHead (tb, tok)
        | Tok.ProcessingInstruction _ => inHead (tb, tok)
        | Tok.StartTag {name, ...} =>
            if List.exists (fn s => s = name) ["basefont", "bgsound", "link", "meta", "noframes", "style"] then inHead (tb, tok)
            else if name = "head" orelse name = "noscript" then addError (tb, "unexpected-start-tag", "unexpected <" ^ name ^ ">")
            else anythingElse tok
        | Tok.EndTag {name = "br", ...} => anythingElse tok
        | Tok.EndTag _ => addError (tb, "unexpected-end-tag", "unexpected end tag in <noscript>")
        | Tok.Eof => anythingElse tok
    end

  and afterHead (tb : tree_builder, tok : Tok.token) : unit =
    let
      fun anythingElse t =
        (ignore (insertElement (tb, HtmlNs, "body", [])); #mode tb := InBody; processToken (tb, t))
    in
      case tok of
          Tok.Characters s =>
            let val (ws, rest) = splitWs s
            in insertText (tb, ws); if rest = "" then () else anythingElse (Tok.Characters rest) end
        | Tok.Comment s => insertComment (tb, s)
        | Tok.ProcessingInstruction pi => insertPi (tb, pi)
        | Tok.Doctype _ => addError (tb, "unexpected-doctype", "unexpected DOCTYPE")
        | Tok.StartTag {name, attributes, ...} =>
            if name = "html" then inBody (tb, tok)
            else if name = "body" then
              (ignore (insertElement (tb, HtmlNs, "body", attributes)); #framesetOk tb := false; #mode tb := InBody)
            else if name = "frameset" then
              (ignore (insertElement (tb, HtmlNs, "frameset", attributes)); #mode tb := InFrameset)
            else if List.exists (fn s => s = name)
                      ["base", "basefont", "bgsound", "link", "meta", "noframes", "script", "style", "template", "title"] then
              (addError (tb, "unexpected-start-tag", "<" ^ name ^ "> after </head>");
               case !(#headId tb) of
                   SOME hid =>
                     (pushOpenElement (tb, hid);
                      inHead (tb, tok);
                      removeFromStack (tb, hid))
                 | NONE => inHead (tb, tok))
            else if name = "head" then addError (tb, "unexpected-start-tag", "unexpected <head>")
            else anythingElse tok
        | Tok.EndTag {name, ...} =>
            if name = "template" then inHead (tb, tok)
            else if name = "body" orelse name = "html" orelse name = "br" then anythingElse tok
            else addError (tb, "unexpected-end-tag", "unexpected end tag after </head>")
        | Tok.Eof => anythingElse tok
    end

  and inBody (tb : tree_builder, tok : Tok.token) : unit =
    case tok of
        Tok.Characters s0 =>
          let val s = dropNulls (tb, s0)
          in
            if s = "" then ()
            else
              (reconstructActiveFormattingElements tb;
               insertText (tb, s);
               if isAllWhitespace s then () else #framesetOk tb := false)
          end
      | Tok.Comment s => insertComment (tb, s)
      | Tok.ProcessingInstruction pi => insertPi (tb, pi)
      | Tok.Doctype _ => addError (tb, "unexpected-doctype", "unexpected DOCTYPE")
      | Tok.Eof =>
          if not (List.null (!(#templateModes tb))) then inTemplate (tb, tok) else ()
      | Tok.StartTag {name, attributes, selfClosing} => inBodyStart (tb, tok, name, attributes, selfClosing)
      | Tok.EndTag {name, ...} =>
          (case name of
               "template" => inHead (tb, tok)
             | "body" =>
                 if not (hasElementInScope (tb, "body", HtmlNs)) then
                   addError (tb, "unexpected-end-tag", "unexpected </body>")
                 else #mode tb := AfterBody
             | "html" =>
                 if not (hasElementInScope (tb, "body", HtmlNs)) then
                   addError (tb, "unexpected-end-tag", "unexpected </html>")
                 else (#mode tb := AfterBody; processToken (tb, tok))
             | "p" =>
                 if hasElementInButtonScope (tb, "p") then closePElement tb
                 else
                   (addError (tb, "unexpected-end-tag", "unexpected </p>");
                    ignore (insertElement (tb, HtmlNs, "p", []));
                    closePElement tb)
             | _ => htmlEndTag (tb, name))

  and inBodyStart (tb : tree_builder, tok : Tok.token, name : string, attributes : Tok.raw_attr list, selfClosing : bool) : unit =
    let
      fun closeP () = if hasElementInButtonScope (tb, "p") then closePElement tb else ()
      fun insert n = insertElement (tb, HtmlNs, n, attributes)
      fun insertVoid n = (ignore (insert n); ignore (popElement tb))
      fun isClosePBlock n =
        List.exists (fn s => s = n)
          ["address", "article", "aside", "blockquote", "center", "details", "dialog",
           "dir", "div", "dl", "fieldset", "figcaption", "figure", "footer", "header",
           "hgroup", "main", "menu", "nav", "ol", "p", "search", "section", "summary", "ul"]
      fun inSelectScope () = hasElementInScope (tb, "select", HtmlNs)
      fun stackLength () = List.length (List.filter (fn id => not (isContextNode (tb, id))) (!(#openStack tb)))
      fun secondIsBody () =
        case List.rev (List.filter (fn id => not (isContextNode (tb, id))) (!(#openStack tb))) of
            _ :: second :: _ => isHtmlEl (tb, second, "body")
          | _ => false
    in
      if name = "html" then
        (addError (tb, "unexpected-start-tag", "unexpected <html>");
         if hasTemplateOnStack tb then () else mergeHtmlAttrs (tb, attributes))
      else if List.exists (fn s => s = name)
                ["base", "basefont", "bgsound", "link", "meta", "noframes", "script", "style", "template", "title"] then
        inHead (tb, tok)
      else if name = "body" then
        (addError (tb, "unexpected-start-tag", "unexpected <body>");
         if stackLength () < 2 orelse not (secondIsBody ()) orelse hasTemplateOnStack tb then ()
         else (#framesetOk tb := false; mergeBodyAttrs (tb, attributes)))
      else if name = "frameset" then
        (addError (tb, "unexpected-start-tag", "unexpected <frameset>");
         if stackLength () < 2 orelse not (secondIsBody ()) orelse not (!(#framesetOk tb)) then ()
         else
           let
             val stack = List.filter (fn id => not (isContextNode (tb, id))) (!(#openStack tb))
             val bodyId = List.nth (List.rev stack, 1)
             val () = case findParent (tb, bodyId) of SOME p => removeChild (tb, p, bodyId) | NONE => ()
             fun popToRoot () =
               case !(#openStack tb) of
                   [_] => ()
                 | id :: _ => if isContextNode (tb, id) then () else (ignore (popElement tb); popToRoot ())
                 | [] => ()
           in
             popToRoot ();
             ignore (insert "frameset");
             #mode tb := InFrameset
           end)
      else if isClosePBlock name then
        (closeP (); ignore (insert name))
      else if isHeadingTag name then
        (closeP ();
         if isHeadingTag (elementTag (tb, currentElement tb)) andalso elementNs (tb, currentElement tb) = HtmlNs
            andalso not (isContextNode (tb, currentElement tb)) then
           (addError (tb, "nested-heading", "heading inside heading"); ignore (popElement tb))
         else ();
         ignore (insert name))
      else if name = "pre" orelse name = "listing" then
        (closeP (); ignore (insert name); #skipNextNewline tb := true; #framesetOk tb := false)
      else if name = "form" then
        if Option.isSome (!(#formId tb)) andalso not (hasTemplateOnStack tb) then
          addError (tb, "unexpected-start-tag", "nested <form> ignored")
        else
          (closeP ();
           let val fid = insert "form"
           in if hasTemplateOnStack tb then () else #formId tb := SOME fid end)
      else if name = "li" then
        (#framesetOk tb := false; closeListItems (tb, ["li"]); closeP (); ignore (insert "li"))
      else if name = "dd" orelse name = "dt" then
        (#framesetOk tb := false; closeListItems (tb, ["dd", "dt"]); closeP (); ignore (insert name))
      else if name = "plaintext" then
        (closeP (); ignore (insert "plaintext"); #pendingSwitch tb := SOME Tok.PlaintextState)
      else if name = "button" then
        ((if hasElementInScope (tb, "button", HtmlNs) then
            (addError (tb, "unexpected-start-tag", "nested <button>");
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
         let val eid = insert "a" in pushActiveFormatting (tb, eid, attributes) end)
      else if name = "nobr" then
        (reconstructActiveFormattingElements tb;
         if hasElementInScope (tb, "nobr", HtmlNs) then
           (addError (tb, "unexpected-start-tag-implies-end-tag", "nested <nobr>");
            adoptionAgency (tb, "nobr");
            reconstructActiveFormattingElements tb)
         else ();
         let val eid = insert "nobr" in pushActiveFormatting (tb, eid, attributes) end)
      else if isFormattingTag name then
        (reconstructActiveFormattingElements tb;
         let val eid = insert name in pushActiveFormatting (tb, eid, attributes) end)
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
              orelse name = "keygen" orelse name = "wbr" then
        (reconstructActiveFormattingElements tb; insertVoid name; #framesetOk tb := false)
      else if name = "input" then
        if contextTag tb = SOME "select" then
          addError (tb, "unexpected-start-tag", "<input> in a select fragment")
        else
          ((if inSelectScope () then
              (addError (tb, "unexpected-start-tag", "<input> closes <select>");
               popUntil (tb, "select", HtmlNs))
            else ());
           reconstructActiveFormattingElements tb;
           insertVoid "input";
           case attrValue (attributes, "type") of
               SOME t => if HtmlTables.lowerStr t = "hidden" then () else #framesetOk tb := false
             | NONE => #framesetOk tb := false)
      else if name = "param" orelse name = "source" orelse name = "track" then
        insertVoid name
      else if name = "hr" then
        (closeP ();
         (if inSelectScope () then
            (generateImpliedEndTags (tb, NONE);
             if hasElementInScope (tb, "option", HtmlNs) orelse hasElementInScope (tb, "optgroup", HtmlNs) then
               addError (tb, "unexpected-start-tag", "<hr> inside an open option")
             else ())
          else ());
         insertVoid "hr";
         #framesetOk tb := false)
      else if name = "image" then
        (addError (tb, "unexpected-start-tag", "<image> treated as <img>");
         inBodyStart (tb, Tok.StartTag {name = "img", attributes = attributes, selfClosing = selfClosing},
                      "img", attributes, selfClosing))
      else if name = "textarea" then
        (ignore (insert "textarea");
         #skipNextNewline tb := true;
         #pendingSwitch tb := SOME Tok.RcdataState;
         #origMode tb := !(#mode tb);
         #framesetOk tb := false;
         #mode tb := TextMode)
      else if name = "xmp" then
        (closeP ();
         reconstructActiveFormattingElements tb;
         #framesetOk tb := false;
         genericText (tb, "xmp", attributes, Tok.RawtextState))
      else if name = "iframe" then
        (#framesetOk tb := false; genericText (tb, "iframe", attributes, Tok.RawtextState))
      else if name = "noembed" orelse (name = "noscript" andalso HtmlConfig.scriptingOf (#cfg tb)) then
        genericText (tb, name, attributes, Tok.RawtextState)
      else if name = "select" then
        if contextTag tb = SOME "select" then
          addError (tb, "unexpected-start-tag", "<select> in a select fragment")
        else if inSelectScope () then
          (addError (tb, "unexpected-start-tag", "nested <select>");
           popUntil (tb, "select", HtmlNs))
        else
          (reconstructActiveFormattingElements tb;
           ignore (insert "select");
           #framesetOk tb := false)
      else if name = "option" then
        ((if inSelectScope () then
            (generateImpliedEndTags (tb, SOME "optgroup");
             if hasElementInScope (tb, "option", HtmlNs) then
               addError (tb, "unexpected-start-tag", "<option> inside an open option")
             else ())
          else if currentIs (tb, "option") then ignore (popElement tb)
          else ());
         reconstructActiveFormattingElements tb;
         ignore (insert "option"))
      else if name = "optgroup" then
        ((if inSelectScope () then
            (generateImpliedEndTags (tb, NONE);
             if hasElementInScope (tb, "option", HtmlNs) orelse hasElementInScope (tb, "optgroup", HtmlNs) then
               addError (tb, "unexpected-start-tag", "<optgroup> inside an open option or optgroup")
             else ())
          else if currentIs (tb, "option") then ignore (popElement tb)
          else ());
         reconstructActiveFormattingElements tb;
         ignore (insert "optgroup"))
      else if name = "rb" orelse name = "rtc" then
        ((if hasElementInScope (tb, "ruby", HtmlNs) then
            (generateImpliedEndTags (tb, NONE);
             if currentIs (tb, "ruby") then () else addError (tb, "unexpected-start-tag", "<" ^ name ^ "> outside <ruby>"))
          else ());
         ignore (insert name))
      else if name = "rp" orelse name = "rt" then
        ((if hasElementInScope (tb, "ruby", HtmlNs) then
            (generateImpliedEndTags (tb, SOME "rtc");
             if currentIs (tb, "rtc") orelse currentIs (tb, "ruby") then ()
             else addError (tb, "unexpected-start-tag", "<" ^ name ^ "> outside <ruby>"))
          else ());
         ignore (insert name))
      else if name = "math" then
        (reconstructActiveFormattingElements tb; insertForeign (tb, MathMlNs, "math", attributes, selfClosing))
      else if name = "svg" then
        (reconstructActiveFormattingElements tb; insertForeign (tb, SvgNs, "svg", attributes, selfClosing))
      else if List.exists (fn s => s = name)
                ["caption", "col", "colgroup", "frame", "head", "tbody", "td", "tfoot", "th", "thead", "tr"] then
        addError (tb, "unexpected-start-tag", "unexpected <" ^ name ^ "> in body")
      else
        (reconstructActiveFormattingElements tb; ignore (insert name))
    end

  and textMode (tb : tree_builder, tok : Tok.token) : unit =
    case tok of
        Tok.Characters s => insertText (tb, s)
      | Tok.Eof =>
          (addError (tb, "eof-in-element", "end of file in raw text");
           ignore (popElement tb);
           #mode tb := !(#origMode tb);
           processToken (tb, tok))
      | Tok.EndTag _ => (ignore (popElement tb); #mode tb := !(#origMode tb))
      | _ => (ignore (popElement tb); #mode tb := !(#origMode tb); processToken (tb, tok))

  and inTable (tb : tree_builder, tok : Tok.token) : unit =
    let
      fun anythingElse () =
        (addError (tb, "unexpected-token-in-table", "token foster-parented out of <table>");
         #fosterParenting tb := true;
         inBody (tb, tok);
         #fosterParenting tb := false)
      fun currentIsTableish () =
        case !(#openStack tb) of
            id :: _ =>
              not (isContextNode (tb, id)) andalso elementNs (tb, id) = HtmlNs andalso
              List.exists (fn s => s = elementTag (tb, id)) ["table", "tbody", "template", "tfoot", "thead", "tr"]
          | [] => false
    in
      case tok of
          Tok.Characters _ =>
            if currentIsTableish () then
              (#pendingTableText tb := [];
               #origMode tb := !(#mode tb);
               #mode tb := InTableText;
               processToken (tb, tok))
            else anythingElse ()
        | Tok.Comment s => insertComment (tb, s)
        | Tok.ProcessingInstruction pi => insertPi (tb, pi)
        | Tok.Doctype _ => addError (tb, "unexpected-doctype", "unexpected DOCTYPE")
        | Tok.StartTag {name, attributes, ...} =>
            (case name of
                 "caption" =>
                   (clearStackToTableContext tb; pushMarker tb;
                    ignore (insertElement (tb, HtmlNs, "caption", attributes)); #mode tb := InCaption)
               | "colgroup" =>
                   (clearStackToTableContext tb;
                    ignore (insertElement (tb, HtmlNs, "colgroup", attributes)); #mode tb := InColumnGroup)
               | "col" =>
                   (clearStackToTableContext tb; ignore (insertElement (tb, HtmlNs, "colgroup", []));
                    #mode tb := InColumnGroup; processToken (tb, tok))
               | "tbody" => (clearStackToTableContext tb; ignore (insertElement (tb, HtmlNs, name, attributes)); #mode tb := InTableBody)
               | "tfoot" => (clearStackToTableContext tb; ignore (insertElement (tb, HtmlNs, name, attributes)); #mode tb := InTableBody)
               | "thead" => (clearStackToTableContext tb; ignore (insertElement (tb, HtmlNs, name, attributes)); #mode tb := InTableBody)
               | "td" => (clearStackToTableContext tb; ignore (insertElement (tb, HtmlNs, "tbody", [])); #mode tb := InTableBody; processToken (tb, tok))
               | "th" => (clearStackToTableContext tb; ignore (insertElement (tb, HtmlNs, "tbody", [])); #mode tb := InTableBody; processToken (tb, tok))
               | "tr" => (clearStackToTableContext tb; ignore (insertElement (tb, HtmlNs, "tbody", [])); #mode tb := InTableBody; processToken (tb, tok))
               | "table" =>
                   (addError (tb, "unexpected-start-tag", "nested <table>");
                    if hasElementInTableScope (tb, "table") then
                      (popUntil (tb, "table", HtmlNs); resetInsertionMode tb; processToken (tb, tok))
                    else ())
               | "style" => inHead (tb, tok)
               | "script" => inHead (tb, tok)
               | "template" => inHead (tb, tok)
               | "input" =>
                   (case attrValue (attributes, "type") of
                        SOME t =>
                          if HtmlTables.lowerStr t = "hidden" then
                            (addError (tb, "unexpected-hidden-input-in-table", "hidden <input> in <table>");
                             ignore (insertElement (tb, HtmlNs, "input", attributes));
                             ignore (popElement tb))
                          else anythingElse ()
                      | NONE => anythingElse ())
               | "form" =>
                   (addError (tb, "unexpected-start-tag", "<form> in <table>");
                    if hasTemplateOnStack tb orelse Option.isSome (!(#formId tb)) then ()
                    else
                      let val fid = insertElement (tb, HtmlNs, "form", attributes)
                      in #formId tb := SOME fid; ignore (popElement tb) end)
               | _ => anythingElse ())
        | Tok.EndTag {name, ...} =>
            if name = "table" then
              if not (hasElementInTableScope (tb, "table")) then addError (tb, "unexpected-end-tag", "unexpected </table>")
              else (popUntil (tb, "table", HtmlNs); resetInsertionMode tb)
            else if List.exists (fn s => s = name)
                      ["body", "caption", "col", "colgroup", "html", "tbody", "td", "tfoot", "th", "thead", "tr"] then
              addError (tb, "unexpected-end-tag", "unexpected </" ^ name ^ "> in <table>")
            else if name = "template" then inHead (tb, tok)
            else anythingElse ()
        | Tok.Eof => inBody (tb, tok)
    end

  and inTableText (tb : tree_builder, tok : Tok.token) : unit =
    case tok of
        Tok.Characters s0 =>
          let val s = dropNulls (tb, s0)
          in if s = "" then () else #pendingTableText tb := s :: !(#pendingTableText tb) end
      | _ =>
          let
            val text = String.concat (List.rev (!(#pendingTableText tb)))
            val () = #pendingTableText tb := []
          in
            (if text = "" then ()
             else if isAllWhitespace text then insertText (tb, text)
             else
               (addError (tb, "unexpected-character-in-table", "text foster-parented out of <table>");
                #fosterParenting tb := true;
                inBody (tb, Tok.Characters text);
                #fosterParenting tb := false));
            #mode tb := !(#origMode tb);
            processToken (tb, tok)
          end

  and inCaption (tb : tree_builder, tok : Tok.token) : unit =
    let
      fun closeCaption () =
        (generateImpliedEndTags (tb, NONE);
         if currentIs (tb, "caption") then () else addError (tb, "end-tag-too-early", "</caption> closes open elements");
         popUntil (tb, "caption", HtmlNs);
         clearActiveFormattingToMarker tb;
         #mode tb := InTable)
    in
      case tok of
          Tok.EndTag {name = "caption", ...} =>
            if not (hasElementInTableScope (tb, "caption")) then addError (tb, "unexpected-end-tag", "unexpected </caption>")
            else closeCaption ()
        | Tok.StartTag {name, ...} =>
            if List.exists (fn s => s = name) ["caption", "col", "colgroup", "tbody", "td", "tfoot", "th", "thead", "tr"] then
              if not (hasElementInTableScope (tb, "caption")) then addError (tb, "unexpected-start-tag", "unexpected <" ^ name ^ ">")
              else (closeCaption (); processToken (tb, tok))
            else inBody (tb, tok)
        | Tok.EndTag {name = "table", ...} =>
            if not (hasElementInTableScope (tb, "caption")) then addError (tb, "unexpected-end-tag", "unexpected </table>")
            else (closeCaption (); processToken (tb, tok))
        | Tok.EndTag {name, ...} =>
            if List.exists (fn s => s = name) ["body", "col", "colgroup", "html", "tbody", "td", "tfoot", "th", "thead", "tr"] then
              addError (tb, "unexpected-end-tag", "unexpected </" ^ name ^ "> in <caption>")
            else inBody (tb, tok)
        | _ => inBody (tb, tok)
    end

  and inColumnGroup (tb : tree_builder, tok : Tok.token) : unit =
    let
      fun anythingElse t =
        if currentIs (tb, "colgroup") then (ignore (popElement tb); #mode tb := InTable; processToken (tb, t))
        else addError (tb, "unexpected-token-in-column-group", "unexpected token in <colgroup>")
    in
      case tok of
          Tok.Characters s =>
            let val (ws, rest) = splitWs s
            in insertText (tb, ws); if rest = "" then () else anythingElse (Tok.Characters rest) end
        | Tok.Comment s => insertComment (tb, s)
        | Tok.ProcessingInstruction pi => insertPi (tb, pi)
        | Tok.Doctype _ => addError (tb, "unexpected-doctype", "unexpected DOCTYPE")
        | Tok.StartTag {name = "html", ...} => inBody (tb, tok)
        | Tok.StartTag {name = "col", attributes, ...} =>
            (ignore (insertElement (tb, HtmlNs, "col", attributes)); ignore (popElement tb))
        | Tok.EndTag {name = "colgroup", ...} =>
            if currentIs (tb, "colgroup") then (ignore (popElement tb); #mode tb := InTable)
            else addError (tb, "unexpected-end-tag", "unexpected </colgroup>")
        | Tok.EndTag {name = "col", ...} => addError (tb, "unexpected-end-tag", "unexpected </col>")
        | Tok.StartTag {name = "template", ...} => inHead (tb, tok)
        | Tok.EndTag {name = "template", ...} => inHead (tb, tok)
        | Tok.Eof => inBody (tb, tok)
        | _ => anythingElse tok
    end

  and inTableBody (tb : tree_builder, tok : Tok.token) : unit =
    let
      fun anyBodySection () =
        hasElementInTableScope (tb, "tbody") orelse hasElementInTableScope (tb, "thead") orelse hasElementInTableScope (tb, "tfoot")
    in
      case tok of
          Tok.StartTag {name = "tr", attributes, ...} =>
            (clearStackToTableBodyContext tb; ignore (insertElement (tb, HtmlNs, "tr", attributes)); #mode tb := InRow)
        | Tok.StartTag {name, ...} =>
            if name = "th" orelse name = "td" then
              (addError (tb, "unexpected-cell-in-table-body", "<" ^ name ^ "> without <tr>");
               clearStackToTableBodyContext tb;
               ignore (insertElement (tb, HtmlNs, "tr", []));
               #mode tb := InRow;
               processToken (tb, tok))
            else if List.exists (fn s => s = name) ["caption", "col", "colgroup", "tbody", "tfoot", "thead"] then
              if not (anyBodySection ()) then addError (tb, "unexpected-start-tag", "unexpected <" ^ name ^ ">")
              else (clearStackToTableBodyContext tb; ignore (popElement tb); #mode tb := InTable; processToken (tb, tok))
            else inTable (tb, tok)
        | Tok.EndTag {name, ...} =>
            if name = "tbody" orelse name = "tfoot" orelse name = "thead" then
              if not (hasElementInTableScope (tb, name)) then addError (tb, "unexpected-end-tag", "unexpected </" ^ name ^ ">")
              else (clearStackToTableBodyContext tb; ignore (popElement tb); #mode tb := InTable)
            else if name = "table" then
              if not (anyBodySection ()) then addError (tb, "unexpected-end-tag", "unexpected </table>")
              else (clearStackToTableBodyContext tb; ignore (popElement tb); #mode tb := InTable; processToken (tb, tok))
            else if List.exists (fn s => s = name) ["body", "caption", "col", "colgroup", "html", "td", "th", "tr"] then
              addError (tb, "unexpected-end-tag", "unexpected </" ^ name ^ "> in table body")
            else inTable (tb, tok)
        | _ => inTable (tb, tok)
    end

  and inRow (tb : tree_builder, tok : Tok.token) : unit =
    let
      fun clearToRow () =
        case !(#openStack tb) of
            id :: _ =>
              if isContextNode (tb, id) then ()
              else if elementNs (tb, id) = HtmlNs andalso
                      (case elementTag (tb, id) of
                           "tr" => true | "template" => true | "html" => true
                         | _ => false) then ()
              else (case popElement tb of NONE => () | SOME _ => clearToRow ())
          | [] => ()
      fun closeRow () =
        (clearToRow ();
         if currentIs (tb, "tr") then ignore (popElement tb) else ();
         #mode tb := InTableBody)
    in
      case tok of
          Tok.StartTag {name, attributes, ...} =>
            if name = "th" orelse name = "td" then
              (clearToRow ();
               ignore (insertElement (tb, HtmlNs, name, attributes));
               #mode tb := InCell;
               pushMarker tb)
            else if List.exists (fn s => s = name) ["caption", "col", "colgroup", "tbody", "tfoot", "thead", "tr"] then
              if hasElementInTableScope (tb, "tr") then (closeRow (); processToken (tb, tok))
              else addError (tb, "unexpected-start-tag", "unexpected <" ^ name ^ "> in row")
            else inTable (tb, tok)
        | Tok.EndTag {name = "tr", ...} =>
            if hasElementInTableScope (tb, "tr") then closeRow ()
            else addError (tb, "unexpected-end-tag", "unexpected </tr>")
        | Tok.EndTag {name = "table", ...} =>
            if hasElementInTableScope (tb, "tr") then (closeRow (); processToken (tb, tok))
            else addError (tb, "unexpected-end-tag", "unexpected </table>")
        | Tok.EndTag {name, ...} =>
            if name = "tbody" orelse name = "tfoot" orelse name = "thead" then
              if not (hasElementInTableScope (tb, name)) then addError (tb, "unexpected-end-tag", "unexpected </" ^ name ^ ">")
              else if not (hasElementInTableScope (tb, "tr")) then ()
              else (closeRow (); processToken (tb, tok))
            else if List.exists (fn s => s = name) ["body", "caption", "col", "colgroup", "html", "td", "th"] then
              addError (tb, "unexpected-end-tag", "unexpected </" ^ name ^ "> in row")
            else inTable (tb, tok)
        | _ => inTable (tb, tok)
    end

  and inCell (tb : tree_builder, tok : Tok.token) : unit =
    let
      fun closeCell () =
        (generateImpliedEndTags (tb, NONE);
         if currentIs (tb, "td") orelse currentIs (tb, "th") then ()
         else addError (tb, "end-tag-too-early", "cell closed with open elements");
         (if hasElementInTableScope (tb, "td") then popUntil (tb, "td", HtmlNs) else popUntil (tb, "th", HtmlNs));
         clearActiveFormattingToMarker tb;
         #mode tb := InRow)
    in
      case tok of
          Tok.EndTag {name, ...} =>
            if name = "td" orelse name = "th" then
              if not (hasElementInTableScope (tb, name)) then addError (tb, "unexpected-end-tag", "unexpected </" ^ name ^ ">")
              else
                (generateImpliedEndTags (tb, NONE);
                 if currentIs (tb, name) then () else addError (tb, "end-tag-too-early", "</" ^ name ^ "> closes open elements");
                 popUntil (tb, name, HtmlNs);
                 clearActiveFormattingToMarker tb;
                 #mode tb := InRow)
            else if List.exists (fn s => s = name) ["body", "caption", "col", "colgroup", "html"] then
              addError (tb, "unexpected-end-tag", "unexpected </" ^ name ^ "> in cell")
            else if List.exists (fn s => s = name) ["table", "tbody", "tfoot", "thead", "tr"] then
              if not (hasElementInTableScope (tb, name)) then addError (tb, "unexpected-end-tag", "unexpected </" ^ name ^ ">")
              else (closeCell (); processToken (tb, tok))
            else inBody (tb, tok)
        | Tok.StartTag {name, ...} =>
            if List.exists (fn s => s = name) ["caption", "col", "colgroup", "tbody", "td", "tfoot", "th", "thead", "tr"] then
              if hasElementInTableScope (tb, "td") orelse hasElementInTableScope (tb, "th") then
                (closeCell (); processToken (tb, tok))
              else addError (tb, "unexpected-start-tag", "unexpected <" ^ name ^ "> in cell")
            else inBody (tb, tok)
        | _ => inBody (tb, tok)
    end

  and inTemplate (tb : tree_builder, tok : Tok.token) : unit =
    let
      fun switchTo m = (popTemplateMode tb; pushTemplateMode (tb, m); #mode tb := m; processToken (tb, tok))
    in
      case tok of
          Tok.Characters _ => inBody (tb, tok)
        | Tok.Comment _ => inBody (tb, tok)
        | Tok.ProcessingInstruction _ => inBody (tb, tok)
        | Tok.Doctype _ => inBody (tb, tok)
        | Tok.StartTag {name, ...} =>
            if List.exists (fn s => s = name)
                 ["base", "basefont", "bgsound", "link", "meta", "noframes", "script", "style", "template", "title"] then
              inHead (tb, tok)
            else if List.exists (fn s => s = name) ["caption", "colgroup", "tbody", "tfoot", "thead"] then switchTo InTable
            else if name = "col" then switchTo InColumnGroup
            else if name = "tr" then switchTo InTableBody
            else if name = "td" orelse name = "th" then switchTo InRow
            else switchTo InBody
        | Tok.EndTag {name = "template", ...} => inHead (tb, tok)
        | Tok.EndTag _ => addError (tb, "unexpected-end-tag", "unexpected end tag in <template>")
        | Tok.Eof =>
            if not (hasTemplateOnStack tb) then ()
            else
              (addError (tb, "eof-in-template", "end of file in <template>");
               popUntil (tb, "template", HtmlNs);
               clearActiveFormattingToMarker tb;
               popTemplateMode tb;
               resetInsertionMode tb;
               processToken (tb, tok))
    end

  and afterBody (tb : tree_builder, tok : Tok.token) : unit =
    let
      fun anythingElse t = (addError (tb, "unexpected-token-after-body", "content after </body>"); #mode tb := InBody; processToken (tb, t))
    in
      case tok of
          Tok.Characters s =>
            let val (ws, rest) = splitWs s
            in (if ws = "" then () else inBody (tb, Tok.Characters ws));
               if rest = "" then () else anythingElse (Tok.Characters rest)
            end
        | Tok.Comment s =>
            if not (HtmlConfig.preserveCommentsOf (#cfg tb)) then ()
            else
              let
                val cid = allocNode (tb, AE_Comment s)
                val root = List.last (!(#openStack tb)) handle List.Empty => #docId tb
              in
                appendChild (tb, root, cid)
              end
        | Tok.ProcessingInstruction pi =>
            let
              val cid = allocNode (tb, AE_ProcessingInstruction pi)
              val root = List.last (!(#openStack tb)) handle List.Empty => #docId tb
            in
              appendChild (tb, root, cid)
            end
        | Tok.Doctype _ => addError (tb, "unexpected-doctype", "unexpected DOCTYPE")
        | Tok.StartTag {name = "html", ...} => inBody (tb, tok)
        | Tok.EndTag {name = "html", ...} =>
            if isFragment tb then addError (tb, "unexpected-end-tag", "unexpected </html>")
            else #mode tb := AfterAfterBody
        | Tok.Eof => ()
        | _ => anythingElse tok
    end

  and inFrameset (tb : tree_builder, tok : Tok.token) : unit =
    case tok of
        Tok.Characters s => insertText (tb, onlyWs s)
      | Tok.Comment s => insertComment (tb, s)
      | Tok.ProcessingInstruction pi => insertPi (tb, pi)
      | Tok.Doctype _ => addError (tb, "unexpected-doctype", "unexpected DOCTYPE")
      | Tok.StartTag {name = "html", ...} => inBody (tb, tok)
      | Tok.StartTag {name = "frameset", attributes, ...} => ignore (insertElement (tb, HtmlNs, "frameset", attributes))
      | Tok.EndTag {name = "frameset", ...} =>
          if currentIs (tb, "html") orelse isContextNode (tb, currentElement tb) then
            addError (tb, "unexpected-end-tag", "unexpected </frameset>")
          else
            (ignore (popElement tb);
             if not (isFragment tb) andalso not (currentIs (tb, "frameset")) then #mode tb := AfterFrameset else ())
      | Tok.StartTag {name = "frame", attributes, ...} =>
          (ignore (insertElement (tb, HtmlNs, "frame", attributes)); ignore (popElement tb))
      | Tok.StartTag {name = "noframes", ...} => inHead (tb, tok)
      | Tok.Eof => ()
      | _ => addError (tb, "unexpected-token-in-frameset", "unexpected token in <frameset>")

  and afterFrameset (tb : tree_builder, tok : Tok.token) : unit =
    case tok of
        Tok.Characters s => insertText (tb, onlyWs s)
      | Tok.Comment s => insertComment (tb, s)
      | Tok.ProcessingInstruction pi => insertPi (tb, pi)
      | Tok.Doctype _ => addError (tb, "unexpected-doctype", "unexpected DOCTYPE")
      | Tok.StartTag {name = "html", ...} => inBody (tb, tok)
      | Tok.EndTag {name = "html", ...} => #mode tb := AfterAfterFrameset
      | Tok.StartTag {name = "noframes", ...} => inHead (tb, tok)
      | Tok.Eof => ()
      | _ => addError (tb, "unexpected-token-after-frameset", "unexpected token after </frameset>")

  and afterAfterBody (tb : tree_builder, tok : Tok.token) : unit =
    case tok of
        Tok.Comment s => insertCommentToDoc (tb, s)
      | Tok.ProcessingInstruction pi => insertPiToDoc (tb, pi)
      | Tok.Doctype _ => inBody (tb, tok)
      | Tok.StartTag {name = "html", ...} => inBody (tb, tok)
      | Tok.Eof => ()
      | Tok.Characters s =>
          let val (ws, rest) = splitWs s
          in
            (if ws = "" then () else inBody (tb, Tok.Characters ws));
            if rest = "" then ()
            else (addError (tb, "unexpected-token-after-body", "content after </html>");
                  #mode tb := InBody; processToken (tb, Tok.Characters rest))
          end
      | _ => (addError (tb, "unexpected-token-after-body", "content after </html>"); #mode tb := InBody; processToken (tb, tok))

  and afterAfterFrameset (tb : tree_builder, tok : Tok.token) : unit =
    case tok of
        Tok.Comment s => insertCommentToDoc (tb, s)
      | Tok.ProcessingInstruction pi => insertPiToDoc (tb, pi)
      | Tok.Doctype _ => inBody (tb, tok)
      | Tok.StartTag {name = "html", ...} => inBody (tb, tok)
      | Tok.Characters s => let val ws = onlyWs s in if ws = "" then () else inBody (tb, Tok.Characters ws) end
      | Tok.StartTag {name = "noframes", ...} => inHead (tb, tok)
      | Tok.Eof => ()
      | _ => addError (tb, "unexpected-token-after-frameset", "unexpected token after </html>")

  (* ---- Customizable select: selectedcontent (WHATWG section 4.10.17) ----

     The parser runs the option and select "children parsed" steps when it
     pops those elements; for a parse with no script the result is that each
     enabled selectedcontent of a select holds a copy of the selected option's
     children (or, for select multiple, a copy of every option). It is applied
     once, to the finished tree. *)

  fun elementAttrs (tb : tree_builder, id : node_id) : attribute list =
    case getNode (tb, id) of
        AE_Element {attributes, ...} => !attributes
      | _ => []

  fun hasPlainAttr (tb : tree_builder, id : node_id, name : string) : bool =
    List.exists (fn (a : attribute) => #ns a = NoNs andalso #localName a = name) (elementAttrs (tb, id))

  fun plainChildren (tb : tree_builder, id : node_id) : node_id list =
    case getNode (tb, id) of
        AE_Element {children, ...} => List.rev (!children)
      | AE_Doc {children, ...} => List.rev (!children)
      | _ => []

  fun isExcludedFromSelectedcontent (tb : tree_builder, id : node_id) : bool =
    case getNode (tb, id) of
        AE_Element {ns = HtmlNs, tag, ...} =>
          List.exists (fn t => t = tag) ["script", "frame", "iframe", "embed", "object"]
      | AE_Element {ns = SvgNs, tag = "script", ...} => true
      | _ => false

  datatype clone_frame =
      CloneElem of {
        ns : namespace,
        tag : string,
        attributes : attribute list,
        hasTemplate : bool,
        inTemplate : bool,
        doneChildren : node_id list,
        tplPending : node_id list,
        pending : node_id list,
        doneRev : node_id list
      }

  (* Iterative deep copy that leaves out excluded elements and their subtrees.
     Preserves reversed child order in arena lists. *)
  fun cloneForSelectedcontent (tb : tree_builder, rootId : node_id) : node_id =
    let
      fun filterKeep ids =
        List.rev (List.filter (fn c => not (isExcludedFromSelectedcontent (tb, c))) ids)

      fun attach (newId : node_id, []) = newId
        | attach (newId, CloneElem f :: rest) =
            step (CloneElem {
              ns = #ns f, tag = #tag f, attributes = #attributes f,
              hasTemplate = #hasTemplate f, inTemplate = #inTemplate f,
              doneChildren = #doneChildren f, tplPending = #tplPending f,
              pending = #pending f, doneRev = newId :: #doneRev f
            } :: rest)

      and enter (id : node_id, frames : clone_frame list) : node_id =
        case getNode (tb, id) of
            AE_Element {ns, tag, attributes, children, templateContent} =>
              let
                val (hasTpl, tplKids) =
                  case templateContent of
                      SOME r => (true, filterKeep (!r))
                    | NONE => (false, [])
              in
                step (CloneElem {
                  ns = ns, tag = tag, attributes = !attributes,
                  hasTemplate = hasTpl, inTemplate = false,
                  doneChildren = [], tplPending = tplKids,
                  pending = filterKeep (!children), doneRev = []
                } :: frames)
              end
          | AE_Text buf => attach (allocNode (tb, AE_Text (newTextBuf (CharBuf.toString buf))), frames)
          | AE_Comment s => attach (allocNode (tb, AE_Comment s), frames)
          | AE_ProcessingInstruction pi => attach (allocNode (tb, AE_ProcessingInstruction pi), frames)
          | other => attach (allocNode (tb, other), frames)

      and step [] = rootId
        | step (CloneElem f :: rest) =
            case #pending f of
                [] =>
                  if #hasTemplate f andalso not (#inTemplate f) then
                    step (CloneElem {
                      ns = #ns f, tag = #tag f, attributes = #attributes f,
                      hasTemplate = true, inTemplate = true,
                      doneChildren = #doneRev f, tplPending = [],
                      pending = #tplPending f, doneRev = []
                    } :: rest)
                  else
                    let
                      val finalChildren = if #inTemplate f then #doneChildren f else #doneRev f
                      val finalTpl = if #hasTemplate f then SOME (ref (#doneRev f)) else NONE
                      val newId = allocNode (tb, AE_Element {
                        ns = #ns f, tag = #tag f, attributes = ref (#attributes f),
                        children = ref finalChildren, templateContent = finalTpl
                      })
                    in
                      attach (newId, rest)
                    end
              | cid :: more =>
                  enter (cid, CloneElem {
                    ns = #ns f, tag = #tag f, attributes = #attributes f,
                    hasTemplate = #hasTemplate f, inTemplate = #inTemplate f,
                    doneChildren = #doneChildren f, tplPending = #tplPending f,
                    pending = more, doneRev = #doneRev f
                  } :: rest)
    in
      enter (rootId, [])
    end

  (* The selectedcontent elements (WHATWG 4.10.17, as of 11 December 2026),
     as they stand when the parser has finished. *)
  fun applySelectedcontent (tb : tree_builder, root : node_id) =
    let
      fun isHtml (id, t) =
        case getNode (tb, id) of
            AE_Element {ns = HtmlNs, tag, ...} => tag = t
          | _ => false
      fun parseNonNegSize (s : string) : int option =
        let
          val n = String.size s
          fun skip i = if i < n andalso isWsChar (String.sub (s, i)) then skip (i + 1) else i
          val i0 = skip 0
          val i1 = if i0 < n andalso String.sub (s, i0) = #"+" then i0 + 1 else i0
          fun digits (i, acc, saw) =
            if i >= n then (if saw then SOME acc else NONE)
            else
              let val c = String.sub (s, i) in
                if c >= #"0" andalso c <= #"9" then
                  let val acc' = if acc > 1000000 then acc else acc * 10 + (ord c - ord #"0")
                  in digits (i + 1, acc', true) end
                else if saw then SOME acc else NONE
              end
        in
          digits (i1, 0, false)
        end
      (* "list of options", paired with whether each option is disabled
         (its own attribute, or a disabled optgroup parent) *)
      fun listOfOptions sel =
        let
          fun walk ([], accRev) = List.rev accRev
            | walk (([], _, _) :: rest, accRev) = walk (rest, accRev)
            | walk ((c :: more, parentDisabledOptgroup, inOptgroup) :: rest, accRev) =
                let
                  val rest' = if List.null more then rest else (more, parentDisabledOptgroup, inOptgroup) :: rest
                in
                  if isHtml (c, "option") then
                    walk (rest', (c, parentDisabledOptgroup orelse hasPlainAttr (tb, c, "disabled")) :: accRev)
                  else if isHtml (c, "select") orelse isHtml (c, "hr") orelse isHtml (c, "datalist")
                          orelse isHtml (c, "selectedcontent") then
                    walk (rest', accRev)
                  else if isHtml (c, "optgroup") then
                    if inOptgroup then walk (rest', accRev)
                    else walk ((plainChildren (tb, c), hasPlainAttr (tb, c, "disabled"), true) :: rest', accRev)
                  else
                    walk ((plainChildren (tb, c), false, inOptgroup) :: rest', accRev)
                end
        in
          walk ([(plainChildren (tb, sel), false, false)], [])
        end
      fun replaceChildren (sc, ids) =
        case getNode (tb, sc) of
            AE_Element {children, ...} => children := List.rev ids
          | _ => ()
      fun cloneChildren opt =
        List.map (fn c => cloneForSelectedcontent (tb, c))
                 (List.filter (fn c => not (isExcludedFromSelectedcontent (tb, c))) (plainChildren (tb, opt)))
      fun displaySizeOne sel =
        case List.find (fn (a : attribute) => #ns a = NoNs andalso #localName a = "size") (elementAttrs (tb, sel)) of
            SOME a => (case parseNonNegSize (#value a) of SOME n => n <= 1 | NONE => true)
          | NONE => true
      fun update (sel, sc) =
        let
          val opts = listOfOptions sel
        in
          if hasPlainAttr (tb, sel, "multiple") then
            replaceChildren (sc, List.map (fn (opt, _) => cloneForSelectedcontent (tb, opt)) opts)
          else
            let
              val chosen =
                case List.rev (List.filter (fn (opt, _) => hasPlainAttr (tb, opt, "selected")) opts) of
                    (opt, _) :: _ => SOME opt
                  | [] =>
                      if displaySizeOne sel then
                        Option.map #1 (List.find (fn (_, disabled) => not disabled) opts)
                      else NONE
            in
              replaceChildren (sc, case chosen of SOME opt => cloneChildren opt | NONE => [])
            end
        end
      (* Iterative traversal over the tree to locate and update enabled selectedcontent elements. *)
      fun visitStack [] = ()
        | visitStack ((id, selects, blocked) :: stack) =
            let
              fun step ([], st) = st
                | step (c :: rest, st) =
                    if isHtml (c, "selectedcontent") then
                      ((case (selects, blocked) of
                            ([sel], false) => update (sel, c)
                          | _ => ());
                       step (rest, st))
                    else
                      let
                        val nextSel = if isHtml (c, "select") then c :: selects else selects
                        val nextBlk = blocked orelse isHtml (c, "option")
                      in
                        step (rest, (c, nextSel, nextBlk) :: st)
                      end
            in
              visitStack (step (plainChildren (tb, id), stack))
            end
    in
      visitStack [(root, [], false)]
    end

  (* The parser never leaves adjacent text siblings (WHATWG section 13.2.6.1 inserts a
     character into a preceding Text node); foster parenting and adoption can
     place text runs side by side in the arena, so they are merged on freezing. *)
  fun coalesceTexts (ns : node list) : node list =
    let
      fun flush ([], acc) = acc
        | flush ([s], acc) = Text s :: acc
        | flush (ssRev, acc) = Text (String.concat (List.rev ssRev)) :: acc
      fun loop ([], txtRev, acc) = List.rev (flush (txtRev, acc))
        | loop (Text s :: rest, txtRev, acc) = loop (rest, s :: txtRev, acc)
        | loop (n :: rest, txtRev, acc) = loop (rest, [], n :: flush (txtRev, acc))
    in
      loop (ns, [], [])
    end

  datatype freeze_frame =
      FreezeElem of {
        ns : namespace,
        tag : string,
        attributes : attribute list,
        isTemplate : bool,
        pending : node_id list,
        doneRev : node list
      }

  (* Iterative tree freeze: O(N) time and O(1) call stack even on deeply nested DOMs. *)
  fun freezeNode (tb : tree_builder, rootId : node_id) : node option =
    let
      fun attach (n : node, []) = SOME n
        | attach (n, FreezeElem f :: rest) =
            step (FreezeElem {
              ns = #ns f, tag = #tag f, attributes = #attributes f,
              isTemplate = #isTemplate f, pending = #pending f,
              doneRev = n :: #doneRev f
            } :: rest)

      and enter (id : node_id, frames : freeze_frame list) : node option =
        case getNode (tb, id) of
            AE_Doc _ => step frames
          | AE_Doctype _ => step frames
          | AE_Comment s => attach (Comment s, frames)
          | AE_ProcessingInstruction pi => attach (ProcessingInstruction pi, frames)
          | AE_Text buf => attach (Text (CharBuf.toString buf), frames)
          | AE_Element {ns, tag, attributes, children, templateContent} =>
              let
                val (isTpl, kidIds) =
                  case templateContent of
                      SOME tref => (true, List.rev (!tref))
                    | NONE => (false, List.rev (!children))
              in
                step (FreezeElem {
                  ns = ns, tag = tag, attributes = !attributes,
                  isTemplate = isTpl, pending = kidIds, doneRev = []
                } :: frames)
              end

      and step [] = NONE
        | step (FreezeElem f :: rest) =
            case #pending f of
                [] =>
                  let
                    val kids = coalesceTexts (List.rev (#doneRev f))
                    val el : element = {
                      ns = #ns f,
                      tag = #tag f,
                      attributes = #attributes f,
                      children = if #isTemplate f then [] else kids,
                      templateContent = if #isTemplate f then SOME kids else NONE
                    }
                  in
                    attach (Element el, rest)
                  end
              | cid :: more =>
                  enter (cid, FreezeElem {
                    ns = #ns f, tag = #tag f, attributes = #attributes f,
                    isTemplate = #isTemplate f, pending = more,
                    doneRev = #doneRev f
                  } :: rest)
    in
      enter (rootId, [])
    end

  fun freezeDocNode (tb : tree_builder, id : node_id) : doc_node option =
    case getNode (tb, id) of
        AE_Doctype dt => SOME (DocDoctype dt)
      | AE_Comment s => SOME (DocComment s)
      | AE_ProcessingInstruction pi => SOME (DocProcessingInstruction pi)
      | AE_Element _ =>
          (case freezeNode (tb, id) of
               SOME (Element el) => SOME (DocElement el)
             | _ => NONE)
      | _ => NONE

  fun freezeDocument (tb : tree_builder, encoding : Encoding.scheme) : document =
    let
      val () = applySelectedcontent (tb, #docId tb)
      val (q, ch) =
        case getNode (tb, #docId tb) of
            AE_Doc {quirks, children} => (!quirks, List.rev (!children))
          | _ => (NoQuirks, [])
      val docNodes = List.mapPartial (fn id => freezeDocNode (tb, id)) ch
    in
      {
        quirks = q,
        encoding = encoding,
        baseUri = HtmlConfig.baseUriOf (#cfg tb),
        nodes = docNodes
      }
    end

  fun createBuilder (cfg : HtmlConfig.config) : tree_builder =
    let
      val tb : tree_builder = {
        cfg = cfg,
        arena = DynArray.new (64, AE_Comment ""),
        parentArr = DynArray.new (64, ~1),
        docId = 0,
        mode = ref Initial,
        origMode = ref Initial,
        openStack = ref [],
        openStackDepth = ref 0,
        activeFormatting = ref [],
        templateModes = ref [],
        headId = ref NONE,
        formId = ref NONE,
        fosterParenting = ref false,
        framesetOk = ref true,
        pendingTableText = ref [],
        skipNextNewline = ref false,
        fragmentRoot = ref NONE,
        errors = ref [],
        errorCount = ref 0,
        pendingSwitch = ref NONE,
        encTentative = ref false,
        curEncoding = ref Encoding.Utf8,
        currentSpan = ref (HtmlPos.spanAt (HtmlConfig.sourceNameOf cfg, HtmlPos.start))
      }
      val docEntry = AE_Doc {quirks = ref NoQuirks, children = ref []}
      val _ = allocNode (tb, docEntry)
    in
      tb
    end

  (* Runs the tokenizer with tree construction as its sink: after each token
     the tree builder may switch the tokenizer state (section 13.2.6.2 and friends),
     and CDATA sections are allowed exactly when the adjusted current node is
     not an HTML element (section 13.2.5.42). *)
  fun runDriven (tb : tree_builder, initial : Tok.initial_state, input : Tok.drive_input) : HtmlPos.error list =
    Tok.drive (#cfg tb, initial, input, fn (ctl : Tok.control) => fn (tok, sp) =>
      (#currentSpan tb := sp;
       processToken (tb, tok);
       (case !(#pendingSwitch tb) of
            SOME st => (#setState ctl st; #pendingSwitch tb := NONE)
          | NONE => ());
       #setAllowCdata ctl (not (List.null (!(#openStack tb))) andalso elementNs (tb, currentElement tb) <> HtmlNs)))

  (* String input is already decoded: its encoding confidence is irrelevant,
     so a <meta> does not change anything (section 13.2.3.4). The reported encoding
     is what sniffing the leading bytes would give, as before. *)
  fun parseWithErrors (cfg : HtmlConfig.config) (s : string) : parse_result =
    let
      val tb = createBuilder cfg
      val prefixLen = Int.min (String.size s, 1024)
      val prefixBytes = Byte.stringToBytes (String.substring (s, 0, prefixLen))
      val enc = #encoding (HtmlEncoding.sniff (cfg, prefixBytes))
      val tokErrors = runDriven (tb, Tok.DataState, Tok.DriveString s)
    in
      {document = freezeDocument (tb, enc), errors = List.revAppend (!(#errors tb), tokErrors)}
    end

  (* Byte input follows section 13.2.3: sniffing gives the encoding and its
     confidence; a <meta> seen while the confidence is tentative may change
     the encoding, in which case the bytes are parsed again with the new
     encoding and confidence certain. *)
  fun parseBytesWithErrors (cfg : HtmlConfig.config) (bytes : Word8Vector.vector) : parse_result =
    let
      val sniffRes = HtmlEncoding.sniff (cfg, bytes)
      val tb = createBuilder cfg
      val () = #curEncoding tb := #encoding sniffRes
      val () = #encTentative tb := (#confidence sniffRes = HtmlEncoding.Tentative andalso HtmlConfig.allowMetaEncodingChangeOf cfg)
      val input = Tok.DriveBytes {bytes = bytes, encoding = #encoding sniffRes, skipBytes = #skipBytes sniffRes}
    in
      let
        val tokErrors = runDriven (tb, Tok.DataState, input)
      in
        {document = freezeDocument (tb, #encoding sniffRes), errors = List.revAppend (!(#errors tb), tokErrors)}
      end
      handle Reparse enc => parseBytesWithErrors (HtmlConfig.withEncoding (SOME enc) cfg) bytes
    end

  fun parseBinStreamWithErrors (cfg : HtmlConfig.config) (strm : BinIO.instream) : parse_result =
    let
      val maxB = Option.map IntInf.fromInt (#maxInputBytes (HtmlConfig.limitsOf cfg))
      val pb = PullBuf.fromInstream {instream = strm, chunkSize = 8192, maxBytes = maxB}
      fun loop acc =
        let
          val v =
            PullBuf.takeUpTo (pb, 65536)
            handle PullBuf.StreamLimitExceeded {limit} =>
              raise HtmlPos.HtmlError {
                category = HtmlPos.Limit,
                code = "max-input-bytes-exceeded",
                message = "maximum input byte size exceeded (" ^ IntInf.toString limit ^ ")",
                span = HtmlPos.spanAt (HtmlConfig.sourceNameOf cfg, HtmlPos.start),
                context = NONE
              }
        in
          if Word8Vector.length v = 0 then Word8Vector.concat (List.rev acc)
          else loop (v :: acc)
        end
    in
      parseBytesWithErrors cfg (loop [])
    end

  fun parseFileWithErrors (cfg : HtmlConfig.config) (path : string) : parse_result =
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
      parseBytesWithErrors cfg bytes
    end

  (* section 13.4 the HTML fragment parsing algorithm. *)
  fun parseFragmentWithErrors (cfg : HtmlConfig.config) ({contextNs, contextTag} : {contextNs : namespace, contextTag : string}) (s : string) : fragment_result =
    let
      val tb = createBuilder cfg
      val rootId = insertElement (tb, HtmlNs, "html", [])
      val contextId = createElement (tb, contextNs, contextTag, [])
      val () = #openStack tb := [contextId, rootId]
      val () = #openStackDepth tb := 2
      val () = #fragmentRoot tb := SOME (rootId, contextId)
      val () = if contextNs = HtmlNs andalso contextTag = "template" then #templateModes tb := [InTemplate] else ()
      val () = resetInsertionMode tb
      val initial =
        if contextNs <> HtmlNs then Tok.DataState
        else
          case contextTag of
              "title" => Tok.RcdataState
            | "textarea" => Tok.RcdataState
            | "style" => Tok.RawtextState
            | "xmp" => Tok.RawtextState
            | "iframe" => Tok.RawtextState
            | "noembed" => Tok.RawtextState
            | "noframes" => Tok.RawtextState
            | "script" => Tok.ScriptDataState
            | "noscript" => if HtmlConfig.scriptingOf cfg then Tok.RawtextState else Tok.DataState
            | "plaintext" => Tok.PlaintextState
            | _ => Tok.DataState
      val tokErrors = runDriven (tb, initial, Tok.DriveString s)
      val () = applySelectedcontent (tb, rootId)
      val rootChildren = List.rev (!(getChildrenRef (tb, rootId)))
      val fragmentNodes = coalesceTexts (List.mapPartial (fn id => freezeNode (tb, id)) rootChildren)
    in
      {nodes = fragmentNodes, errors = List.revAppend (!(#errors tb), tokErrors)}
    end
end
