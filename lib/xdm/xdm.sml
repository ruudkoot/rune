(* XDM 3.1 implementation: preorder-indexed TinyTree nodes, memoized lazy
   sequences, persistent AVL maps, persistent 16-way radix arrays, and
   function items (docs/plans/lib/xml-part2.md, M4). *)

(* Implements: XDM *)
structure Xdm :> XDM =
struct
  datatype node_kind =
      DocumentNode
    | ElementNode
    | AttributeNode
    | NamespaceNode
    | TextNode
    | CommentNode
    | PINode

  type psvi_annotation = {
    typeName : XmlName.qname,
    typedValue : XdmAtomic.atomic list,
    nilled : bool,
    isId : bool,
    isIdrefs : bool
  }

  (* ---- TinyTree immutable storage ---- *)

  type tree_data = {
    treeId : int,
    kind : node_kind vector,
    parent : int vector,
    nextSibling : int vector,
    subtreeSize : int vector,
    qname : XmlName.qname option vector,
    text : string vector,
    attrStart : int vector,
    attrCount : int vector,
    nsStart : int vector,
    nsCount : int vector,
    declNsStart : int vector,
    declNsCount : int vector,
    declNs : XmlStream.ns_decl vector,
    span : XmlPos.span option vector,
    baseUri : Uri.t option vector,
    psvi : psvi_annotation option vector,
    attrParent : int vector,
    attrName : XmlName.qname vector,
    attrValue : string vector,
    attrType : XmlDtd.attr_type vector,
    attrPsvi : psvi_annotation option vector,
    nsParent : int vector,
    nsPrefix : string option vector,
    nsUri : string vector,
    docUri : Uri.t option,
    unparsedEntities : XmlDtd.unparsed_entity_info list,
    xmlVersion : XmlName.version,
    standalone : bool option,
    doctype : Xml.doctype_decl option
  }

  datatype node_ref =
      MainNode of int
    | AttrNode of int
    | NsNode of int

  type node = {tree : tree_data, id : node_ref}

  (* ---- Mutually recursive item, seq, map, array, func_item ---- *)

  datatype item =
      Node of node
    | Atomic of XdmAtomic.atomic
    | Map of xdm_map
    | Array of xdm_array
    | Func of func_item

  and seq_cell =
      Nil
    | Cons of item * seq_cell ref
    | Thunk of unit -> seq_cell
    | Append of seq_cell ref * seq_cell ref

  and xdm_map =
      MEmpty
    | MNode of {
        height : int,
        count : int,
        key : XdmAtomic.atomic,
        value : seq_cell ref,
        left : xdm_map,
        right : xdm_map
      }

  and arr_node =
      ALeaf of seq_cell ref vector
    | ABranch of arr_node vector

  and xdm_array =
      XArr of {size : int, shift : int, root : arr_node}

  and func_item =
      XFunc of {
        name : XmlName.qname option,
        arity : int,
        call : seq_cell ref list -> seq_cell ref
      }

  type seq = seq_cell ref

  (* ---- Global monotonic tree id ---- *)

  val nextTreeIdRef = ref 1

  fun freshTreeId () : int =
    let val id = !nextTreeIdRef
    in nextTreeIdRef := id + 1; id end

  (* ---- Lazy sequences ---- *)

  val empty : seq = ref Nil

  fun singleton (x : item) : seq = ref (Cons (x, empty))

  fun fromList (xs : item list) : seq =
    List.foldr (fn (x, acc) => ref (Cons (x, acc))) empty xs

  fun fromThunk (f : unit -> (item * seq) option) : seq =
    ref (Thunk (fn () =>
      case f () of
        NONE => Nil
      | SOME (x, rest) => Cons (x, rest)))

  fun force (s : seq) : seq_cell =
    let
      fun loop (cur : seq, pending : seq list) : seq_cell =
        case !cur of
          Nil =>
            (case pending of
               [] => Nil
             | next :: rest => loop (next, rest))
        | Cons (x, tail) =>
            (case pending of
               [] => Cons (x, tail)
             | _ =>
                 let
                   val combined =
                     List.foldl (fn (r, acc) => ref (Append (acc, r))) tail pending
                 in
                   Cons (x, combined)
                 end)
        | Thunk f =>
            let val c = f ()
            in cur := c; loop (cur, pending) end
        | Append (a, b) =>
            loop (a, b :: pending)
      val res = loop (s, [])
    in
      s := res;
      res
    end

  fun uncons (s : seq) : (item * seq) option =
    case force s of
      Nil => NONE
    | Cons (x, rest) => SOME (x, rest)
    | _ => NONE

  fun isEmpty (s : seq) : bool =
    case uncons s of NONE => true | SOME _ => false

  fun head (s : seq) : item option =
    case uncons s of NONE => NONE | SOME (x, _) => SOME x

  fun append (a : seq, b : seq) : seq =
    case (!a, !b) of
      (Nil, _) => b
    | (_, Nil) => a
    | _ => ref (Append (a, b))

  fun toList (s : seq) : item list =
    let
      fun loop (cur, acc) =
        case uncons cur of
          NONE => List.rev acc
        | SOME (x, rest) => loop (rest, x :: acc)
    in
      loop (s, [])
    end

  fun count (s : seq) : int =
    let
      fun loop (cur, n) =
        case uncons cur of
          NONE => n
        | SOME (_, rest) => loop (rest, n + 1)
    in
      loop (s, 0)
    end

  fun mapSeq (f : item -> item) (s : seq) : seq =
    fromThunk (fn () =>
      case uncons s of
        NONE => NONE
      | SOME (x, rest) => SOME (f x, mapSeq f rest))

  fun concatMapSeq (f : item -> seq) (s : seq) : seq =
    fromThunk (fn () =>
      let
        fun step cur =
          case uncons cur of
            NONE => NONE
          | SOME (x, rest) =>
              let val sub = f x
              in
                case uncons sub of
                  NONE => step rest
                | SOME (y, subRest) => SOME (y, append (subRest, concatMapSeq f rest))
              end
      in
        step s
      end)

  fun filterSeq (p : item -> bool) (s : seq) : seq =
    fromThunk (fn () =>
      let
        fun step cur =
          case uncons cur of
            NONE => NONE
          | SOME (x, rest) =>
              if p x then SOME (x, filterSeq p rest)
              else step rest
      in
        step s
      end)

  fun takeSeq (n : int, s : seq) : seq =
    if n <= 0 then empty
    else
      fromThunk (fn () =>
        case uncons s of
          NONE => NONE
        | SOME (x, rest) => SOME (x, takeSeq (n - 1, rest)))

  fun dropSeq (n : int, s : seq) : seq =
    if n <= 0 then s
    else
      fromThunk (fn () =>
        let
          fun skip (k, cur) =
            if k <= 0 then uncons cur
            else
              case uncons cur of
                NONE => NONE
              | SOME (_, rest) => skip (k - 1, rest)
        in
          skip (n, s)
        end)

  (* ---- Growable array buffer for single-pass TinyTree construction ---- *)

  type 'a buf = {arr : 'a array ref, len : int ref, dummy : 'a}

  fun mkBuf (dummy : 'a) : 'a buf =
    {arr = ref (Array.array (16, dummy)), len = ref 0, dummy = dummy}

  fun bufLen (b : 'a buf) : int = !(#len b)

  fun bufPush (b : 'a buf, x : 'a) : int =
    let
      val n = !(#len b)
      val a = !(#arr b)
      val cap = Array.length a
      val a' =
        if n < cap then a
        else
          let
            val newCap = cap * 2
            val na = Array.array (newCap, #dummy b)
            fun cp i =
              if i >= n then ()
              else (Array.update (na, i, Array.sub (a, i)); cp (i + 1))
          in
            cp 0;
            (#arr b) := na;
            na
          end
    in
      Array.update (a', n, x);
      (#len b) := n + 1;
      n
    end

  fun bufUpdate (b : 'a buf, i : int, x : 'a) : unit =
    Array.update (!(#arr b), i, x)

  fun bufSub (b : 'a buf, i : int) : 'a =
    Array.sub (!(#arr b), i)

  fun bufToVector (b : 'a buf) : 'a vector =
    let
      val n = !(#len b)
      val a = !(#arr b)
    in
      Vector.tabulate (n, fn i => Array.sub (a, i))
    end

  (* ---- Namespace scope and xml:base helpers ---- *)

  val initialNsScope : (string option * string) list =
    [(SOME "xml", XmlName.xmlNamespace)]

  fun comparePrefixOpt (NONE, NONE) = EQUAL
    | comparePrefixOpt (NONE, SOME _) = LESS
    | comparePrefixOpt (SOME _, NONE) = GREATER
    | comparePrefixOpt (SOME a, SOME b) = String.compare (a, b)

  fun sortNsScope (xs : (string option * string) list) : (string option * string) list =
    let
      fun insert (x, []) = [x]
        | insert (x, y :: ys) =
            case comparePrefixOpt (#1 x, #1 y) of
              GREATER => y :: insert (x, ys)
            | EQUAL => x :: ys
            | LESS => x :: y :: ys
    in
      List.foldl insert [] xs
    end

  fun applyNsDecls (parentScope : (string option * string) list,
                    decls : XmlStream.ns_decl list) : (string option * string) list =
    let
      fun step ({prefix, uri}, scope) =
        if prefix = SOME "xml" then scope
        else
          let val filtered = List.filter (fn (p, _) => p <> prefix) scope
          in
            if size uri = 0 then filtered
            else (prefix, uri) :: filtered
          end
      val updated = List.foldl step parentScope decls
    in
      sortNsScope updated
    end

  fun parseUriOpt (sOpt : string option) : Uri.t option =
    case sOpt of
      NONE => NONE
    | SOME s => (SOME (Uri.parse (Uri.Rfc3987, s)) handle Uri.InvalidUri _ => NONE)

  fun findXmlBaseAttr (attrs : Xml.attribute list) : string option =
    case attrs of
      [] => NONE
    | {name = {uri, localName, prefix}, value, ...} :: rest =>
        if (uri = SOME XmlName.xmlNamespace andalso localName = "base")
           orelse (prefix = NONE andalso localName = "xml:base")
        then SOME value
        else findXmlBaseAttr rest

  fun resolveChildBase (parentBase : Uri.t option, attrs : Xml.attribute list) : Uri.t option =
    case findXmlBaseAttr attrs of
      NONE => parentBase
    | SOME raw =>
        (let val r = Uri.parse (Uri.Rfc3987, raw)
         in
           case parentBase of
             NONE => SOME r
           | SOME b => SOME (Uri.resolve {base = b, reference = r})
         end
         handle Uri.InvalidUri _ => parentBase)

  (* ---- TinyTree builder ---- *)

  val dummyQName : XmlName.qname = {uri = NONE, localName = "", prefix = NONE}
  val dummyNsDecl : XmlStream.ns_decl = {prefix = NONE, uri = ""}

  type tree_builder = {
    kind : node_kind buf,
    parent : int buf,
    nextSibling : int buf,
    subtreeSize : int buf,
    qname : XmlName.qname option buf,
    text : string buf,
    attrStart : int buf,
    attrCount : int buf,
    nsStart : int buf,
    nsCount : int buf,
    declNsStart : int buf,
    declNsCount : int buf,
    declNs : XmlStream.ns_decl buf,
    span : XmlPos.span option buf,
    keepSpans : bool,
    baseUri : Uri.t option buf,
    psvi : psvi_annotation option buf,
    hasPsvi : bool ref,
    attrParent : int buf,
    attrName : XmlName.qname buf,
    attrValue : string buf,
    attrType : XmlDtd.attr_type buf,
    attrPsvi : psvi_annotation option buf,
    nsParent : int buf,
    nsPrefix : string option buf,
    nsUri : string buf
  }

  fun mkBuilder (keepSpans : bool) : tree_builder = {
    kind = mkBuf DocumentNode,
    parent = mkBuf ~1,
    nextSibling = mkBuf ~1,
    subtreeSize = mkBuf 1,
    qname = mkBuf NONE,
    text = mkBuf "",
    attrStart = mkBuf 0,
    attrCount = mkBuf 0,
    nsStart = mkBuf 0,
    nsCount = mkBuf 0,
    declNsStart = mkBuf 0,
    declNsCount = mkBuf 0,
    declNs = mkBuf dummyNsDecl,
    span = mkBuf NONE,
    keepSpans = keepSpans,
    baseUri = mkBuf NONE,
    psvi = mkBuf NONE,
    hasPsvi = ref false,
    attrParent = mkBuf ~1,
    attrName = mkBuf dummyQName,
    attrValue = mkBuf "",
    attrType = mkBuf XmlDtd.CData,
    attrPsvi = mkBuf NONE,
    nsParent = mkBuf ~1,
    nsPrefix = mkBuf NONE,
    nsUri = mkBuf ""
  }

  fun addMainNode (b : tree_builder,
                   k : node_kind,
                   par : int,
                   qn : XmlName.qname option,
                   txt : string,
                   aStart : int, aCount : int,
                   nStart : int, nCount : int,
                   dStart : int, dCount : int,
                   sp : XmlPos.span option,
                   bu : Uri.t option,
                   ps : psvi_annotation option) : int =
    let
      val idx = bufPush (#kind b, k)
      val _ = bufPush (#parent b, par)
      val _ = bufPush (#nextSibling b, ~1)
      val _ = bufPush (#subtreeSize b, 1)
      val _ = bufPush (#qname b, qn)
      val _ = bufPush (#text b, txt)
      val _ = bufPush (#attrStart b, aStart)
      val _ = bufPush (#attrCount b, aCount)
      val _ = bufPush (#nsStart b, nStart)
      val _ = bufPush (#nsCount b, nCount)
      val _ = bufPush (#declNsStart b, dStart)
      val _ = bufPush (#declNsCount b, dCount)
      val _ = if #keepSpans b then ignore (bufPush (#span b, sp)) else ()
      val _ = bufPush (#baseUri b, bu)
      val _ = bufPush (#psvi b, ps)
      val () = if isSome ps then (#hasPsvi b) := true else ()
    in
      idx
    end

  fun addAttrEntry (b : tree_builder,
                    owner : int,
                    qn : XmlName.qname,
                    v : string,
                    at : XmlDtd.attr_type,
                    ps : psvi_annotation option) : int =
    let
      val idx = bufPush (#attrParent b, owner)
      val _ = bufPush (#attrName b, qn)
      val _ = bufPush (#attrValue b, v)
      val _ = bufPush (#attrType b, at)
      val _ = bufPush (#attrPsvi b, ps)
      val () = if isSome ps then (#hasPsvi b) := true else ()
    in
      idx
    end

  fun addNsEntry (b : tree_builder, owner : int, p : string option, u : string) : int =
    let
      val idx = bufPush (#nsParent b, owner)
      val _ = bufPush (#nsPrefix b, p)
      val _ = bufPush (#nsUri b, u)
    in
      idx
    end

  fun freezeBuilder (b : tree_builder,
                     docUri : Uri.t option,
                     unparsedEntities : XmlDtd.unparsed_entity_info list,
                     xmlVersion : XmlName.version,
                     standalone : bool option,
                     doctype : Xml.doctype_decl option) : tree_data =
    {
      treeId = freshTreeId (),
      kind = bufToVector (#kind b),
      parent = bufToVector (#parent b),
      nextSibling = bufToVector (#nextSibling b),
      subtreeSize = bufToVector (#subtreeSize b),
      qname = bufToVector (#qname b),
      text = bufToVector (#text b),
      attrStart = bufToVector (#attrStart b),
      attrCount = bufToVector (#attrCount b),
      nsStart = bufToVector (#nsStart b),
      nsCount = bufToVector (#nsCount b),
      declNsStart = bufToVector (#declNsStart b),
      declNsCount = bufToVector (#declNsCount b),
      declNs = bufToVector (#declNs b),
      span = if #keepSpans b then bufToVector (#span b) else Vector.fromList [],
      baseUri = bufToVector (#baseUri b),
      psvi = if !(#hasPsvi b) then bufToVector (#psvi b) else Vector.fromList [],
      attrParent = bufToVector (#attrParent b),
      attrName = bufToVector (#attrName b),
      attrValue = bufToVector (#attrValue b),
      attrType = bufToVector (#attrType b),
      attrPsvi = if !(#hasPsvi b) then bufToVector (#attrPsvi b) else Vector.fromList [],
      nsParent = bufToVector (#nsParent b),
      nsPrefix = bufToVector (#nsPrefix b),
      nsUri = bufToVector (#nsUri b),
      docUri = docUri,
      unparsedEntities = unparsedEntities,
      xmlVersion = xmlVersion,
      standalone = standalone,
      doctype = doctype
    }

  (* ---- Single-pass fromStream and fromDocument ---- *)

  type open_frame = {
    nodeIdx : int,
    prevChild : int ref,
    nsScope : (string option * string) list,
    baseUri : Uri.t option,
    textRev : string list ref,
    textSpan : XmlPos.span option ref
  }

  fun flushFrameText (b : tree_builder, f : open_frame) : unit =
    case !(#textRev f) of
      [] => ()
    | parts =>
        let
          val s = String.concat (List.rev parts)
          val sp = !(#textSpan f)
        in
          (#textRev f) := [];
          (#textSpan f) := NONE;
          if size s = 0 then ()
          else
            let
              val idx = addMainNode (b, TextNode, #nodeIdx f, NONE, s, 0, 0, 0, 0, 0, 0, sp, #baseUri f, NONE)
              val prev = !(#prevChild f)
            in
              if prev >= 0 then bufUpdate (#nextSibling b, prev, idx) else ();
              (#prevChild f) := idx
            end
        end

  fun fromStream {keepSpans : bool, baseUri : string option} (r : XmlStream.reader) : node =
    let
      val b = mkBuilder keepSpans
      val docUri = parseUriOpt baseUri
      val versionRef = ref XmlName.V1_0
      val standaloneRef = ref (NONE : bool option)
      val doctypeRef = ref (NONE : Xml.doctype_decl option)
      val unparsedRef = ref ([] : XmlDtd.unparsed_entity_info list)
      val docIdx = addMainNode (b, DocumentNode, ~1, NONE, "", 0, 0, 0, 0, 0, 0, NONE, docUri, NONE)
      val docFrame : open_frame = {
        nodeIdx = docIdx,
        prevChild = ref ~1,
        nsScope = initialNsScope,
        baseUri = docUri,
        textRev = ref [],
        textSpan = ref NONE
      }
      val stackRef = ref [docFrame]

      fun topFrame () =
        case !stackRef of
          f :: _ => f
        | [] => docFrame

      fun linkChild (f : open_frame, idx : int) =
        let val prev = !(#prevChild f)
        in
          if prev >= 0 then bufUpdate (#nextSibling b, prev, idx) else ();
          (#prevChild f) := idx
        end

      fun onEvent (ev : XmlStream.event, sp : XmlPos.span) =
        case ev of
          XmlStream.XmlDecl {version, standalone, ...} =>
            (versionRef := version; standaloneRef := standalone)
        | XmlStream.Doctype {name, publicId, systemId, dtd} =>
            let val ues = XmlDtd.unparsedEntities dtd
            in
              unparsedRef := ues;
              doctypeRef := SOME {
                name = name, publicId = publicId, systemId = systemId,
                notations = XmlDtd.notations dtd,
                unparsedEntities = ues
              }
            end
        | XmlStream.StartElement {name, namespaces, attributes, ...} =>
            let
              val pf = topFrame ()
              val () = flushFrameText (b, pf)
              val elemIdx = bufLen (#kind b)
              val effScope = applyNsDecls (#nsScope pf, namespaces)
              val nsStart = bufLen (#nsParent b)
              val () = List.app (fn (p, u) => ignore (addNsEntry (b, elemIdx, p, u))) effScope
              val nsCount = bufLen (#nsParent b) - nsStart
              val dStart = bufLen (#declNs b)
              val () = List.app (fn d => ignore (bufPush (#declNs b, d))) namespaces
              val dCount = bufLen (#declNs b) - dStart
              val aStart = bufLen (#attrParent b)
              val () =
                List.app
                  (fn {name = an, value = av, attrType = at, ...} =>
                    ignore (addAttrEntry (b, elemIdx, an, av, at, NONE)))
                  attributes
              val aCount = bufLen (#attrParent b) - aStart
              val effBase = resolveChildBase (#baseUri pf, attributes)
              val idx =
                addMainNode (b, ElementNode, #nodeIdx pf, SOME name, "",
                             aStart, aCount, nsStart, nsCount, dStart, dCount,
                             SOME sp, effBase, NONE)
              val () = linkChild (pf, idx)
              val ef : open_frame = {
                nodeIdx = idx,
                prevChild = ref ~1,
                nsScope = effScope,
                baseUri = effBase,
                textRev = ref [],
                textSpan = ref NONE
              }
            in
              stackRef := ef :: !stackRef
            end
        | XmlStream.EndElement _ =>
            (case !stackRef of
               ef :: rest =>
                 if #nodeIdx ef = docIdx then ()
                 else
                   (flushFrameText (b, ef);
                    bufUpdate (#subtreeSize b, #nodeIdx ef, bufLen (#kind b) - #nodeIdx ef);
                    stackRef := rest)
             | [] => ())
        | XmlStream.Characters {text, ...} =>
            if size text = 0 then ()
            else
              let val pf = topFrame ()
              in
                if #nodeIdx pf = docIdx then ()
                else
                  (if null (!(#textRev pf)) then (#textSpan pf) := SOME sp else ();
                   (#textRev pf) := text :: !(#textRev pf))
              end
        | XmlStream.Comment body =>
            let
              val pf = topFrame ()
              val () = flushFrameText (b, pf)
              val idx = addMainNode (b, CommentNode, #nodeIdx pf, NONE, body, 0, 0, 0, 0, 0, 0, SOME sp, #baseUri pf, NONE)
            in
              linkChild (pf, idx)
            end
        | XmlStream.PI {target, data} =>
            let
              val pf = topFrame ()
              val () = flushFrameText (b, pf)
              val qn = {uri = NONE, localName = target, prefix = NONE}
              val idx = addMainNode (b, PINode, #nodeIdx pf, SOME qn, data, 0, 0, 0, 0, 0, 0, SOME sp, #baseUri pf, NONE)
            in
              linkChild (pf, idx)
            end
        | XmlStream.UnexpandedEntity _ => ()

      val () = XmlStream.app onEvent r
      val () = flushFrameText (b, docFrame)
      val () = bufUpdate (#subtreeSize b, docIdx, bufLen (#kind b))
      val td = freezeBuilder (b, docUri, !unparsedRef, !versionRef, !standaloneRef, !doctypeRef)
    in
      {tree = td, id = MainNode docIdx}
    end

  fun fromDocument (doc : Xml.document) : node =
    let
      val b = mkBuilder false
      val docUri = parseUriOpt (#baseUri doc)
      val docIdx = addMainNode (b, DocumentNode, ~1, NONE, "", 0, 0, 0, 0, 0, 0, NONE, docUri, NONE)
      val docPrev = ref ~1

      fun linkTo (prevRef : int ref, idx : int) =
        let val p = !prevRef
        in
          if p >= 0 then bufUpdate (#nextSibling b, p, idx) else ();
          prevRef := idx
        end

      fun emitPrologItem (piItem : Xml.prolog_item) =
        case piItem of
          Xml.PrologComment body =>
            let val idx = addMainNode (b, CommentNode, docIdx, NONE, body, 0, 0, 0, 0, 0, 0, NONE, docUri, NONE)
            in linkTo (docPrev, idx) end
        | Xml.PrologPI {target, data} =>
            let
              val qn = {uri = NONE, localName = target, prefix = NONE}
              val idx = addMainNode (b, PINode, docIdx, SOME qn, data, 0, 0, 0, 0, 0, 0, NONE, docUri, NONE)
            in linkTo (docPrev, idx) end

      fun emitElement (parIdx : int, parPrev : int ref, parScope : (string option * string) list,
                       parBase : Uri.t option, el : Xml.element) : unit =
        let
          val elemIdx = bufLen (#kind b)
          val effScope = applyNsDecls (parScope, #namespaces el)
          val nsStart = bufLen (#nsParent b)
          val () = List.app (fn (p, u) => ignore (addNsEntry (b, elemIdx, p, u))) effScope
          val nsCount = bufLen (#nsParent b) - nsStart
          val dStart = bufLen (#declNs b)
          val () = List.app (fn d => ignore (bufPush (#declNs b, d))) (#namespaces el)
          val dCount = bufLen (#declNs b) - dStart
          val aStart = bufLen (#attrParent b)
          val () =
            List.app
              (fn {name = an, value = av, attrType = at, ...} =>
                ignore (addAttrEntry (b, elemIdx, an, av, at, NONE)))
              (#attributes el)
          val aCount = bufLen (#attrParent b) - aStart
          val effBase = resolveChildBase (parBase, #attributes el)
          val idx =
            addMainNode (b, ElementNode, parIdx, SOME (#name el), "",
                         aStart, aCount, nsStart, nsCount, dStart, dCount,
                         NONE, effBase, NONE)
          val () = linkTo (parPrev, idx)
          val myPrev = ref ~1
          val pendingText = ref ([] : string list)
          fun flushText () =
            case !pendingText of
              [] => ()
            | parts =>
                let val s = String.concat (List.rev parts)
                in
                  pendingText := [];
                  if size s = 0 then ()
                  else
                    let val tid = addMainNode (b, TextNode, idx, NONE, s, 0, 0, 0, 0, 0, 0, NONE, effBase, NONE)
                    in linkTo (myPrev, tid) end
                end
          fun emitChild ch =
            case ch of
              Xml.Text s => if size s > 0 then pendingText := s :: !pendingText else ()
            | Xml.Element subEl => (flushText (); emitElement (idx, myPrev, effScope, effBase, subEl))
            | Xml.Comment body =>
                (flushText ();
                 let val cid = addMainNode (b, CommentNode, idx, NONE, body, 0, 0, 0, 0, 0, 0, NONE, effBase, NONE)
                 in linkTo (myPrev, cid) end)
            | Xml.PI {target, data} =>
                (flushText ();
                 let
                   val qn = {uri = NONE, localName = target, prefix = NONE}
                   val pid = addMainNode (b, PINode, idx, SOME qn, data, 0, 0, 0, 0, 0, 0, NONE, effBase, NONE)
                 in linkTo (myPrev, pid) end)
            | Xml.UnexpandedEntity _ => ()
          val () = List.app emitChild (#children el)
          val () = flushText ()
          val () = bufUpdate (#subtreeSize b, idx, bufLen (#kind b) - idx)
        in
          ()
        end

      val () = List.app emitPrologItem (#prolog doc)
      val () = emitElement (docIdx, docPrev, initialNsScope, docUri, #root doc)
      val () = List.app emitPrologItem (#epilog doc)
      val () = bufUpdate (#subtreeSize b, docIdx, bufLen (#kind b))
      val ues =
        case #doctype doc of
          NONE => []
        | SOME dt => #unparsedEntities dt
      val td = freezeBuilder (b, docUri, ues, #version doc, #standalone doc, #doctype doc)
    in
      {tree = td, id = MainNode docIdx}
    end

  (* ---- Accessors ---- *)

  fun nodeKind ({tree, id} : node) : node_kind =
    case id of
      MainNode i => Vector.sub (#kind tree, i)
    | AttrNode _ => AttributeNode
    | NsNode _ => NamespaceNode

  fun treeId ({tree, ...} : node) : int = #treeId tree

  fun sameNode (a : node, b : node) : bool =
    #treeId (#tree a) = #treeId (#tree b) andalso #id a = #id b

  fun orderKey ({tree, id} : node) : int * int * int =
    case id of
      MainNode i => (i, 0, 0)
    | NsNode k => (Vector.sub (#nsParent tree, k), 1, k)
    | AttrNode k => (Vector.sub (#attrParent tree, k), 2, k)

  fun compareOrder (a : node, b : node) : order =
    let
      val ta = #treeId (#tree a)
      val tb = #treeId (#tree b)
    in
      if ta <> tb then Int.compare (ta, tb)
      else
        let
          val (oa, sa, ia) = orderKey a
          val (ob, sb, ib) = orderKey b
        in
          case Int.compare (oa, ob) of
            EQUAL =>
              (case Int.compare (sa, sb) of
                 EQUAL => Int.compare (ia, ib)
               | ord => ord)
          | ord => ord
        end
    end

  fun nodeName ({tree, id} : node) : XmlName.qname option =
    case id of
      MainNode i => Vector.sub (#qname tree, i)
    | AttrNode k => SOME (Vector.sub (#attrName tree, k))
    | NsNode k =>
        (case Vector.sub (#nsPrefix tree, k) of
           NONE => NONE
         | SOME p => SOME {uri = NONE, localName = p, prefix = NONE})

  fun stringValue ({tree, id} : node) : string =
    case id of
      AttrNode k => Vector.sub (#attrValue tree, k)
    | NsNode k => Vector.sub (#nsUri tree, k)
    | MainNode i =>
        (case Vector.sub (#kind tree, i) of
           TextNode => Vector.sub (#text tree, i)
         | CommentNode => Vector.sub (#text tree, i)
         | PINode => Vector.sub (#text tree, i)
         | _ =>
             let
               val stop = i + Vector.sub (#subtreeSize tree, i)
               val kinds = #kind tree
               val texts = #text tree
               fun collect (j, acc) =
                 if j >= stop then String.concat (List.rev acc)
                 else if Vector.sub (kinds, j) = TextNode then
                   collect (j + 1, Vector.sub (texts, j) :: acc)
                 else collect (j + 1, acc)
             in
               collect (i + 1, [])
             end)

  fun xsQName (localName : string) : XmlName.qname =
    {uri = SOME XdmAtomic.xsNamespace, localName = localName, prefix = SOME "xs"}

  val xsUntyped = xsQName "untyped"
  val xsUntypedAtomic = xsQName "untypedAtomic"
  val xsString = xsQName "string"

  fun psviOf ({tree, id} : node) : psvi_annotation option =
    case id of
      MainNode i =>
        if Vector.length (#psvi tree) > i then Vector.sub (#psvi tree, i) else NONE
    | AttrNode k =>
        if Vector.length (#attrPsvi tree) > k then Vector.sub (#attrPsvi tree, k) else NONE
    | NsNode _ => NONE

  fun isXmlSpace (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

  fun splitTokens (s : string) : string list =
    String.tokens isXmlSpace s

  fun parseAttrItem (t : XdmAtomic.builtin_type, raw : string) : XdmAtomic.atomic =
    XdmAtomic.parseLexical (t, raw)
    handle XdmAtomic.CastError _ =>
      XdmAtomic.mkAtomic (XdmAtomic.UntypedAtomic, XdmAtomic.AUntyped raw)

  fun typeName (n as {tree, id} : node) : XmlName.qname =
    case psviOf n of
      SOME p => #typeName p
    | NONE =>
        (case id of
           MainNode i =>
             (case Vector.sub (#kind tree, i) of
                DocumentNode => xsUntyped
              | ElementNode => xsUntyped
              | TextNode => xsUntypedAtomic
              | CommentNode => xsString
              | PINode => xsString
              | _ => xsUntypedAtomic)
         | NsNode _ => xsString
         | AttrNode k =>
             (case Vector.sub (#attrType tree, k) of
                XmlDtd.Id => xsQName "ID"
              | XmlDtd.IdRef => xsQName "IDREF"
              | XmlDtd.IdRefs => xsQName "IDREFS"
              | XmlDtd.Entity => xsQName "ENTITY"
              | XmlDtd.Entities => xsQName "ENTITIES"
              | XmlDtd.Nmtoken => xsQName "NMTOKEN"
              | XmlDtd.Nmtokens => xsQName "NMTOKENS"
              | _ => xsUntypedAtomic))

  fun typedValue (n as {tree, id} : node) : XdmAtomic.atomic list =
    case psviOf n of
      SOME p => if #nilled p then [] else #typedValue p
    | NONE =>
        (case id of
           MainNode i =>
             (case Vector.sub (#kind tree, i) of
                CommentNode => [XdmAtomic.mkAtomic (XdmAtomic.String, XdmAtomic.AString (stringValue n))]
              | PINode => [XdmAtomic.mkAtomic (XdmAtomic.String, XdmAtomic.AString (stringValue n))]
              | _ => [XdmAtomic.mkAtomic (XdmAtomic.UntypedAtomic, XdmAtomic.AUntyped (stringValue n))])
         | NsNode _ =>
             [XdmAtomic.mkAtomic (XdmAtomic.String, XdmAtomic.AString (stringValue n))]
         | AttrNode k =>
             let val raw = Vector.sub (#attrValue tree, k)
             in
               case Vector.sub (#attrType tree, k) of
                 XmlDtd.Id => [parseAttrItem (XdmAtomic.Id, raw)]
               | XmlDtd.IdRef => [parseAttrItem (XdmAtomic.IdRef, raw)]
               | XmlDtd.IdRefs => List.map (fn s => parseAttrItem (XdmAtomic.IdRef, s)) (splitTokens raw)
               | XmlDtd.Entity => [parseAttrItem (XdmAtomic.Entity, raw)]
               | XmlDtd.Entities => List.map (fn s => parseAttrItem (XdmAtomic.Entity, s)) (splitTokens raw)
               | XmlDtd.Nmtoken => [parseAttrItem (XdmAtomic.Nmtoken, raw)]
               | XmlDtd.Nmtokens => List.map (fn s => parseAttrItem (XdmAtomic.Nmtoken, s)) (splitTokens raw)
               | _ => [XdmAtomic.mkAtomic (XdmAtomic.UntypedAtomic, XdmAtomic.AUntyped raw)]
             end)

  fun isNilled (n : node) : bool =
    case psviOf n of
      SOME p => #nilled p
    | NONE => false

  fun isId (n as {tree, id} : node) : bool =
    case psviOf n of
      SOME p => #isId p
    | NONE =>
        (case id of
           AttrNode k =>
             Vector.sub (#attrType tree, k) = XmlDtd.Id orelse
             let val q = Vector.sub (#attrName tree, k)
             in #uri q = SOME XmlName.xmlNamespace andalso #localName q = "id" end
         | _ => false)

  fun isIdrefs (n as {tree, id} : node) : bool =
    case psviOf n of
      SOME p => #isIdrefs p
    | NONE =>
        (case id of
           AttrNode k =>
             let val at = Vector.sub (#attrType tree, k)
             in at = XmlDtd.IdRef orelse at = XmlDtd.IdRefs end
         | _ => false)

  fun piTarget ({tree, id} : node) : string option =
    case id of
      MainNode i =>
        if Vector.sub (#kind tree, i) = PINode then
          Option.map #localName (Vector.sub (#qname tree, i))
        else NONE
    | _ => NONE

  fun nsPrefix ({tree, id} : node) : string option =
    case id of
      NsNode k => Vector.sub (#nsPrefix tree, k)
    | _ => NONE

  fun nsUri ({tree, id} : node) : string option =
    case id of
      NsNode k => SOME (Vector.sub (#nsUri tree, k))
    | _ => NONE

  fun baseUri ({tree, id} : node) : Uri.t option =
    case id of
      MainNode i => Vector.sub (#baseUri tree, i)
    | AttrNode k =>
        let val p = Vector.sub (#attrParent tree, k)
        in if p >= 0 then Vector.sub (#baseUri tree, p) else NONE end
    | NsNode _ => NONE

  fun documentUri ({tree, id} : node) : Uri.t option =
    case id of
      MainNode i =>
        if Vector.sub (#kind tree, i) = DocumentNode then #docUri tree else NONE
    | _ => NONE

  fun sourceSpan ({tree, id} : node) : XmlPos.span option =
    let val spans = #span tree
    in
      if Vector.length spans = 0 then NONE
      else
        case id of
          MainNode i => Vector.sub (spans, i)
        | AttrNode k =>
            let val p = Vector.sub (#attrParent tree, k)
            in if p >= 0 then Vector.sub (spans, p) else NONE end
        | NsNode k =>
            let val p = Vector.sub (#nsParent tree, k)
            in if p >= 0 then Vector.sub (spans, p) else NONE end
    end

  fun unparsedEntities ({tree, ...} : node) : XmlDtd.unparsed_entity_info list =
    #unparsedEntities tree

  fun findUnparsed ({tree, ...} : node, name : string) : XmlDtd.unparsed_entity_info option =
    List.find (fn e => #name e = name) (#unparsedEntities tree)

  fun unparsedEntitySystemId (n : node, name : string) : string option =
    Option.map #systemId (findUnparsed (n, name))

  fun unparsedEntityPublicId (n : node, name : string) : string option =
    case findUnparsed (n, name) of
      NONE => NONE
    | SOME e => #publicId e

  (* ---- TinyTree axes (all in document order) ---- *)

  fun parent ({tree, id} : node) : node option =
    case id of
      MainNode i =>
        let val p = Vector.sub (#parent tree, i)
        in if p < 0 then NONE else SOME {tree = tree, id = MainNode p} end
    | AttrNode k =>
        let val p = Vector.sub (#attrParent tree, k)
        in if p < 0 then NONE else SOME {tree = tree, id = MainNode p} end
    | NsNode k =>
        let val p = Vector.sub (#nsParent tree, k)
        in if p < 0 then NONE else SOME {tree = tree, id = MainNode p} end

  fun root (n as {tree, id} : node) : node =
    case id of
      MainNode _ => {tree = tree, id = MainNode 0}
    | AttrNode k =>
        if Vector.sub (#attrParent tree, k) < 0 then n
        else {tree = tree, id = MainNode 0}
    | NsNode k =>
        if Vector.sub (#nsParent tree, k) < 0 then n
        else {tree = tree, id = MainNode 0}

  fun children ({tree, id} : node) : node list =
    case id of
      MainNode i =>
        if Vector.sub (#subtreeSize tree, i) <= 1 then []
        else
          let
            val nexts = #nextSibling tree
            fun walk (c, acc) =
              if c < 0 then List.rev acc
              else walk (Vector.sub (nexts, c), {tree = tree, id = MainNode c} :: acc)
          in
            walk (i + 1, [])
          end
    | _ => []

  fun attributes ({tree, id} : node) : node list =
    case id of
      MainNode i =>
        let
          val start = Vector.sub (#attrStart tree, i)
          val cnt = Vector.sub (#attrCount tree, i)
        in
          List.tabulate (cnt, fn k => {tree = tree, id = AttrNode (start + k)})
        end
    | _ => []

  fun namespaces ({tree, id} : node) : (string option * string) list =
    case id of
      MainNode i =>
        let
          val start = Vector.sub (#nsStart tree, i)
          val cnt = Vector.sub (#nsCount tree, i)
          val prefs = #nsPrefix tree
          val uris = #nsUri tree
        in
          List.tabulate (cnt, fn k => (Vector.sub (prefs, start + k), Vector.sub (uris, start + k)))
        end
    | _ => []

  fun namespaceNodes ({tree, id} : node) : node list =
    case id of
      MainNode i =>
        let
          val start = Vector.sub (#nsStart tree, i)
          val cnt = Vector.sub (#nsCount tree, i)
        in
          List.tabulate (cnt, fn k => {tree = tree, id = NsNode (start + k)})
        end
    | _ => []

  fun ancestorIndices (tree : tree_data, startParent : int) : int list =
    let
      val parents = #parent tree
      fun walk (p, acc) =
        if p < 0 then acc
        else walk (Vector.sub (parents, p), p :: acc)
    in
      walk (startParent, [])
    end

  fun ancestors ({tree, id} : node) : node list =
    let
      val startP =
        case id of
          MainNode i => Vector.sub (#parent tree, i)
        | AttrNode k => Vector.sub (#attrParent tree, k)
        | NsNode k => Vector.sub (#nsParent tree, k)
    in
      List.map (fn p => {tree = tree, id = MainNode p}) (ancestorIndices (tree, startP))
    end

  fun descendants ({tree, id} : node) : node list =
    case id of
      MainNode i =>
        let
          val cnt = Vector.sub (#subtreeSize tree, i) - 1
        in
          if cnt <= 0 then []
          else List.tabulate (cnt, fn k => {tree = tree, id = MainNode (i + 1 + k)})
        end
    | _ => []

  fun precedingSiblings ({tree, id} : node) : node list =
    case id of
      MainNode i =>
        let val p = Vector.sub (#parent tree, i)
        in
          if p < 0 then []
          else
            let
              val nexts = #nextSibling tree
              fun walk (c, acc) =
                if c < 0 orelse c = i then List.rev acc
                else walk (Vector.sub (nexts, c), {tree = tree, id = MainNode c} :: acc)
            in
              walk (p + 1, [])
            end
        end
    | _ => []

  fun followingSiblings ({tree, id} : node) : node list =
    case id of
      MainNode i =>
        let
          val nexts = #nextSibling tree
          fun walk (c, acc) =
            if c < 0 then List.rev acc
            else walk (Vector.sub (nexts, c), {tree = tree, id = MainNode c} :: acc)
        in
          walk (Vector.sub (nexts, i), [])
        end
    | _ => []

  fun preceding ({tree, id} : node) : node list =
    let
      val (limit, ancs) =
        case id of
          MainNode i => (i, ancestorIndices (tree, Vector.sub (#parent tree, i)))
        | AttrNode k =>
            let val p = Vector.sub (#attrParent tree, k)
            in if p < 0 then (0, []) else (p, ancestorIndices (tree, Vector.sub (#parent tree, p))) end
        | NsNode k =>
            let val p = Vector.sub (#nsParent tree, k)
            in if p < 0 then (0, []) else (p, ancestorIndices (tree, Vector.sub (#parent tree, p))) end
      fun scan (j, skipList, acc) =
        if j >= limit then List.rev acc
        else
          case skipList of
            a :: rest =>
              if j = a then scan (j + 1, rest, acc)
              else scan (j + 1, skipList, {tree = tree, id = MainNode j} :: acc)
          | [] => scan (j + 1, [], {tree = tree, id = MainNode j} :: acc)
    in
      scan (0, ancs, [])
    end

  fun following ({tree, id} : node) : node list =
    let
      val total = Vector.length (#kind tree)
      val start =
        case id of
          MainNode i => i + Vector.sub (#subtreeSize tree, i)
        | AttrNode k =>
            let val p = Vector.sub (#attrParent tree, k)
            in if p < 0 then total else p + 1 end
        | NsNode k =>
            let val p = Vector.sub (#nsParent tree, k)
            in if p < 0 then total else p + 1 end
      val cnt = total - start
    in
      if cnt <= 0 then []
      else List.tabulate (cnt, fn k => {tree = tree, id = MainNode (start + k)})
    end

  (* ---- Conversion to Xml.document / Xml.node ---- *)

  fun buildXmlElement (tree : tree_data, i : int) : Xml.element =
    let
      val qn = valOf (Vector.sub (#qname tree, i))
      val dStart = Vector.sub (#declNsStart tree, i)
      val dCount = Vector.sub (#declNsCount tree, i)
      val decls =
        List.tabulate (dCount, fn k => Vector.sub (#declNs tree, dStart + k))
      val aStart = Vector.sub (#attrStart tree, i)
      val aCount = Vector.sub (#attrCount tree, i)
      val attrs =
        List.tabulate (aCount, fn k =>
          let val idx = aStart + k
          in
            {name = Vector.sub (#attrName tree, idx),
             value = Vector.sub (#attrValue tree, idx),
             attrType = Vector.sub (#attrType tree, idx),
             specified = true}
          end)
      val chs =
        List.mapPartial
          (fn ch =>
            case #id ch of
              MainNode ci =>
                (case Vector.sub (#kind tree, ci) of
                   ElementNode => SOME (Xml.Element (buildXmlElement (tree, ci)))
                 | TextNode => SOME (Xml.Text (Vector.sub (#text tree, ci)))
                 | CommentNode => SOME (Xml.Comment (Vector.sub (#text tree, ci)))
                 | PINode =>
                     SOME (Xml.PI {target = #localName (valOf (Vector.sub (#qname tree, ci))),
                                   data = Vector.sub (#text tree, ci)})
                 | _ => NONE)
            | _ => NONE)
          (children {tree = tree, id = MainNode i})
    in
      {name = qn, namespaces = decls, attributes = attrs, children = chs}
    end

  fun toXmlNode ({tree, id} : node) : Xml.node option =
    case id of
      MainNode i =>
        (case Vector.sub (#kind tree, i) of
           ElementNode => SOME (Xml.Element (buildXmlElement (tree, i)))
         | TextNode => SOME (Xml.Text (Vector.sub (#text tree, i)))
         | CommentNode => SOME (Xml.Comment (Vector.sub (#text tree, i)))
         | PINode =>
             SOME (Xml.PI {target = #localName (valOf (Vector.sub (#qname tree, i))),
                           data = Vector.sub (#text tree, i)})
         | _ => NONE)
    | _ => NONE

  fun toXmlDocument (n as {tree, id} : node) : Xml.document =
    case id of
      MainNode i =>
        (case Vector.sub (#kind tree, i) of
           ElementNode =>
             {version = #xmlVersion tree,
              encoding = NONE,
              standalone = #standalone tree,
              baseUri = Option.map Uri.toString (baseUri n),
              prolog = [],
              doctype = NONE,
              root = buildXmlElement (tree, i),
              epilog = []}
         | DocumentNode =>
             let
               val chs = children n
               fun split ([], proRev, rootOpt, epiRev) =
                     (List.rev proRev, rootOpt, List.rev epiRev)
                 | split (c :: rest, proRev, rootOpt, epiRev) =
                     case (nodeKind c, rootOpt) of
                       (ElementNode, NONE) =>
                         (case #id c of
                            MainNode ci => split (rest, proRev, SOME (buildXmlElement (tree, ci)), epiRev)
                          | _ => raise Domain)
                     | (ElementNode, SOME _) => raise Domain
                     | (CommentNode, NONE) =>
                         split (rest, Xml.PrologComment (stringValue c) :: proRev, NONE, epiRev)
                     | (CommentNode, SOME _) =>
                         split (rest, proRev, rootOpt, Xml.PrologComment (stringValue c) :: epiRev)
                     | (PINode, NONE) =>
                         split (rest, Xml.PrologPI {target = valOf (piTarget c), data = stringValue c} :: proRev,
                                NONE, epiRev)
                     | (PINode, SOME _) =>
                         split (rest, proRev, rootOpt,
                                Xml.PrologPI {target = valOf (piTarget c), data = stringValue c} :: epiRev)
                     | _ => split (rest, proRev, rootOpt, epiRev)
               val (prolog, rootOpt, epilog) = split (chs, [], NONE, [])
             in
               case rootOpt of
                 NONE => raise Domain
               | SOME rootEl =>
                   {version = #xmlVersion tree,
                    encoding = NONE,
                    standalone = #standalone tree,
                    baseUri = Option.map Uri.toString (#docUri tree),
                    prolog = prolog,
                    doctype = #doctype tree,
                    root = rootEl,
                    epilog = epilog}
             end
         | _ => raise Domain)
    | _ => raise Domain

  (* ---- Constructive node builders, copySubtree and withPsvi ---- *)

  fun computeDeclNs (parentScope : (string option * string) list,
                     effScope : (string option * string) list) : XmlStream.ns_decl list =
    let
      fun findP (p, []) = NONE
        | findP (p, (p', u) :: rest) = if p = p' then SOME u else findP (p, rest)
      val addedOrChanged =
        List.mapPartial
          (fn (p, u) =>
            if p = SOME "xml" then NONE
            else if findP (p, parentScope) = SOME u then NONE
            else SOME {prefix = p, uri = u})
          effScope
      val undeclaredDef =
        case (findP (NONE, parentScope), findP (NONE, effScope)) of
          (SOME _, NONE) => [{prefix = NONE, uri = ""}]
        | _ => []
    in
      undeclaredDef @ addedOrChanged
    end

  fun copyNodeIntoBuilder (b : tree_builder,
                           parIdx : int,
                           parPrev : int ref,
                           parScope : (string option * string) list,
                           parBase : Uri.t option,
                           src : node) : unit =
    let
      fun link idx =
        let val p = !parPrev
        in
          if p >= 0 then bufUpdate (#nextSibling b, p, idx) else ();
          parPrev := idx
        end
    in
      case nodeKind src of
        DocumentNode =>
          List.app (fn ch => copyNodeIntoBuilder (b, parIdx, parPrev, parScope, parBase, ch)) (children src)
      | TextNode =>
          let val s = stringValue src
          in
            if size s = 0 then ()
            else
              let val idx = addMainNode (b, TextNode, parIdx, NONE, s, 0, 0, 0, 0, 0, 0, NONE, parBase, NONE)
              in link idx end
          end
      | CommentNode =>
          let val idx = addMainNode (b, CommentNode, parIdx, NONE, stringValue src, 0, 0, 0, 0, 0, 0, NONE, parBase, NONE)
          in link idx end
      | PINode =>
          let
            val qn = {uri = NONE, localName = valOf (piTarget src), prefix = NONE}
            val idx = addMainNode (b, PINode, parIdx, SOME qn, stringValue src, 0, 0, 0, 0, 0, 0, NONE, parBase, NONE)
          in link idx end
      | ElementNode =>
          let
            val elemIdx = bufLen (#kind b)
            val srcNs = namespaces src
            val isUnnamespacedDefault =
              case nodeName src of
                SOME {prefix = NONE, uri = NONE, ...} => true
              | _ => false
            (* Inherit parent namespaces not shadowed by srcNs, without overriding
               an unnamespaced default-prefix element's no-namespace binding. *)
            val mergedScope =
              let
                fun merge ([], acc) = sortNsScope acc
                  | merge ((p, u) :: rest, acc) =
                      if p = NONE andalso isUnnamespacedDefault then merge (rest, acc)
                      else if List.exists (fn (p', _) => p' = p) acc then merge (rest, acc)
                      else merge (rest, (p, u) :: acc)
              in
                merge (parScope, srcNs)
              end
            val decls = computeDeclNs (parScope, mergedScope)
            val nsStart = bufLen (#nsParent b)
            val () = List.app (fn (p, u) => ignore (addNsEntry (b, elemIdx, p, u))) mergedScope
            val nsCount = bufLen (#nsParent b) - nsStart
            val dStart = bufLen (#declNs b)
            val () = List.app (fn d => ignore (bufPush (#declNs b, d))) decls
            val dCount = bufLen (#declNs b) - dStart
            val srcAttrs = attributes src
            val xmlAttrs =
              List.map
                (fn a =>
                  case #id a of
                    AttrNode ak =>
                      {name = Vector.sub (#attrName (#tree a), ak),
                       value = Vector.sub (#attrValue (#tree a), ak),
                       attrType = Vector.sub (#attrType (#tree a), ak),
                       specified = true}
                  | _ => raise Domain)
                srcAttrs
            val aStart = bufLen (#attrParent b)
            val () =
              List.app
                (fn a =>
                  case #id a of
                    AttrNode ak =>
                      ignore (addAttrEntry (b, elemIdx,
                        Vector.sub (#attrName (#tree a), ak),
                        Vector.sub (#attrValue (#tree a), ak),
                        Vector.sub (#attrType (#tree a), ak),
                        psviOf a))
                  | _ => raise Domain)
                srcAttrs
            val aCount = bufLen (#attrParent b) - aStart
            val effBase =
              case baseUri src of
                SOME u => SOME u
              | NONE => resolveChildBase (parBase, xmlAttrs)
            val idx =
              addMainNode (b, ElementNode, parIdx, nodeName src, "",
                           aStart, aCount, nsStart, nsCount, dStart, dCount,
                           NONE, effBase, psviOf src)
            val () = link idx
            val myPrev = ref ~1
            val pendingText = ref ([] : string list)
            fun flushText () =
              case !pendingText of
                [] => ()
              | parts =>
                  let val s = String.concat (List.rev parts)
                  in
                    pendingText := [];
                    if size s = 0 then ()
                    else
                      let val tid = addMainNode (b, TextNode, idx, NONE, s, 0, 0, 0, 0, 0, 0, NONE, effBase, NONE)
                      in
                        if !myPrev >= 0 then bufUpdate (#nextSibling b, !myPrev, tid) else ();
                        myPrev := tid
                      end
                  end
            fun emitChild ch =
              case nodeKind ch of
                TextNode =>
                  let val s = stringValue ch
                  in if size s > 0 then pendingText := s :: !pendingText else () end
              | DocumentNode => List.app emitChild (children ch)
              | AttributeNode => raise Domain
              | NamespaceNode => raise Domain
              | _ => (flushText (); copyNodeIntoBuilder (b, idx, myPrev, mergedScope, effBase, ch))
            val () = List.app emitChild (children src)
            val () = flushText ()
            val () = bufUpdate (#subtreeSize b, idx, bufLen (#kind b) - idx)
          in
            ()
          end
      | AttributeNode => raise Domain
      | NamespaceNode => raise Domain
    end

  fun makeDocument {baseUri : Uri.t option, children : node list} : node =
    let
      val b = mkBuilder false
      val docIdx = addMainNode (b, DocumentNode, ~1, NONE, "", 0, 0, 0, 0, 0, 0, NONE, baseUri, NONE)
      val prevRef = ref ~1
      val pendingText = ref ([] : string list)
      fun flushText () =
        case !pendingText of
          [] => ()
        | parts =>
            let val s = String.concat (List.rev parts)
            in
              pendingText := [];
              if size s = 0 then ()
              else
                let val tid = addMainNode (b, TextNode, docIdx, NONE, s, 0, 0, 0, 0, 0, 0, NONE, baseUri, NONE)
                in
                  if !prevRef >= 0 then bufUpdate (#nextSibling b, !prevRef, tid) else ();
                  prevRef := tid
                end
            end
      fun emitChild ch =
        case nodeKind ch of
          TextNode =>
            let val s = stringValue ch
            in if size s > 0 then pendingText := s :: !pendingText else () end
        | DocumentNode => List.app emitChild (Xdm_children ch)
        | AttributeNode => raise Domain
        | NamespaceNode => raise Domain
        | _ => (flushText (); copyNodeIntoBuilder (b, docIdx, prevRef, initialNsScope, baseUri, ch))
      and Xdm_children n =
        case #id n of
          MainNode _ =>
            let
              val tree = #tree n
              val i = case #id n of MainNode k => k | _ => 0
            in
              if Vector.sub (#subtreeSize tree, i) <= 1 then []
              else
                let
                  val nexts = #nextSibling tree
                  fun walk (c, acc) =
                    if c < 0 then List.rev acc
                    else walk (Vector.sub (nexts, c), {tree = tree, id = MainNode c} :: acc)
                in walk (i + 1, []) end
            end
        | _ => []
      val () = List.app emitChild children
      val () = flushText ()
      val () = bufUpdate (#subtreeSize b, docIdx, bufLen (#kind b))
      val td = freezeBuilder (b, baseUri, [], XmlName.V1_0, NONE, NONE)
    in
      {tree = td, id = MainNode docIdx}
    end

  fun ensureQNameNs (q : XmlName.qname, isAttr : bool, scope : (string option * string) list)
      : (string option * string) list =
    case (#prefix q, #uri q) of
      (SOME "xml", _) => scope
    | (SOME p, SOME u) =>
        if size u = 0 then scope
        else if List.exists (fn (p', _) => p' = SOME p) scope then scope
        else (SOME p, u) :: scope
    | (NONE, SOME u) =>
        if isAttr orelse size u = 0 then scope
        else if List.exists (fn (p', _) => p' = NONE) scope then scope
        else (NONE, u) :: scope
    | _ => scope

  fun makeElement {name : XmlName.qname,
                   attributes : node list,
                   namespaces : (string option * string) list,
                   children : node list,
                   baseUri : Uri.t option} : node =
    let
      val b = mkBuilder false
      val rawDecls = List.map (fn (p, u) => {prefix = p, uri = u}) namespaces
      val scope0 = applyNsDecls (initialNsScope, rawDecls)
      val scope1 = ensureQNameNs (name, false, scope0)
      val attrData =
        List.map
          (fn a =>
            case #id a of
              AttrNode ak =>
                let val t = #tree a
                in
                  (Vector.sub (#attrName t, ak),
                   Vector.sub (#attrValue t, ak),
                   Vector.sub (#attrType t, ak),
                   psviOf a)
                end
            | _ => raise Domain)
          attributes
      val scope2 =
        sortNsScope (List.foldl (fn ((qn, _, _, _), sc) => ensureQNameNs (qn, true, sc)) scope1 attrData)
      val decls = computeDeclNs (initialNsScope, scope2)
      val elemIdx = 0
      val nsStart = bufLen (#nsParent b)
      val () = List.app (fn (p, u) => ignore (addNsEntry (b, elemIdx, p, u))) scope2
      val nsCount = bufLen (#nsParent b) - nsStart
      val dStart = bufLen (#declNs b)
      val () = List.app (fn d => ignore (bufPush (#declNs b, d))) decls
      val dCount = bufLen (#declNs b) - dStart
      val aStart = bufLen (#attrParent b)
      val () =
        List.app
          (fn (qn, v, at, ps) => ignore (addAttrEntry (b, elemIdx, qn, v, at, ps)))
          attrData
      val aCount = bufLen (#attrParent b) - aStart
      val xmlAttrs =
        List.map (fn (qn, v, at, _) => {name = qn, value = v, attrType = at, specified = true}) attrData
      val effBase = resolveChildBase (baseUri, xmlAttrs)
      val idx =
        addMainNode (b, ElementNode, ~1, SOME name, "",
                     aStart, aCount, nsStart, nsCount, dStart, dCount,
                     NONE, effBase, NONE)
      val myPrev = ref ~1
      val pendingText = ref ([] : string list)
      fun flushText () =
        case !pendingText of
          [] => ()
        | parts =>
            let val s = String.concat (List.rev parts)
            in
              pendingText := [];
              if size s = 0 then ()
              else
                let val tid = addMainNode (b, TextNode, idx, NONE, s, 0, 0, 0, 0, 0, 0, NONE, effBase, NONE)
                in
                  if !myPrev >= 0 then bufUpdate (#nextSibling b, !myPrev, tid) else ();
                  myPrev := tid
                end
            end
      fun emitChild ch =
        case nodeKind ch of
          TextNode =>
            let val s = stringValue ch
            in if size s > 0 then pendingText := s :: !pendingText else () end
        | DocumentNode => List.app emitChild (childrenOfNode ch)
        | AttributeNode => raise Domain
        | NamespaceNode => raise Domain
        | _ => (flushText (); copyNodeIntoBuilder (b, idx, myPrev, scope2, effBase, ch))
      and childrenOfNode n =
        case #id n of
          MainNode k =>
            let val t = #tree n
            in
              if Vector.sub (#subtreeSize t, k) <= 1 then []
              else
                let
                  val nexts = #nextSibling t
                  fun walk (c, acc) =
                    if c < 0 then List.rev acc
                    else walk (Vector.sub (nexts, c), {tree = t, id = MainNode c} :: acc)
                in walk (k + 1, []) end
            end
        | _ => []
      val () = List.app emitChild children
      val () = flushText ()
      val () = bufUpdate (#subtreeSize b, idx, bufLen (#kind b))
      val td = freezeBuilder (b, NONE, [], XmlName.V1_0, NONE, NONE)
    in
      {tree = td, id = MainNode idx}
    end

  fun makeAttribute {name : XmlName.qname, value : string} : node =
    let
      val b = mkBuilder false
      val at =
        if #uri name = SOME XmlName.xmlNamespace andalso #localName name = "id"
        then XmlDtd.Id else XmlDtd.CData
      val k = addAttrEntry (b, ~1, name, value, at, NONE)
      val td = freezeBuilder (b, NONE, [], XmlName.V1_0, NONE, NONE)
    in
      {tree = td, id = AttrNode k}
    end

  fun makeNamespace {prefix : string option, uri : string} : node =
    let
      val b = mkBuilder false
      val k = addNsEntry (b, ~1, prefix, uri)
      val td = freezeBuilder (b, NONE, [], XmlName.V1_0, NONE, NONE)
    in
      {tree = td, id = NsNode k}
    end

  fun makeText (s : string) : node =
    let
      val b = mkBuilder false
      val idx = addMainNode (b, TextNode, ~1, NONE, s, 0, 0, 0, 0, 0, 0, NONE, NONE, NONE)
      val td = freezeBuilder (b, NONE, [], XmlName.V1_0, NONE, NONE)
    in
      {tree = td, id = MainNode idx}
    end

  fun makeComment (s : string) : node =
    let
      val b = mkBuilder false
      val idx = addMainNode (b, CommentNode, ~1, NONE, s, 0, 0, 0, 0, 0, 0, NONE, NONE, NONE)
      val td = freezeBuilder (b, NONE, [], XmlName.V1_0, NONE, NONE)
    in
      {tree = td, id = MainNode idx}
    end

  fun makePI {target : string, data : string} : node =
    let
      val b = mkBuilder false
      val qn = {uri = NONE, localName = target, prefix = NONE}
      val idx = addMainNode (b, PINode, ~1, SOME qn, data, 0, 0, 0, 0, 0, 0, NONE, NONE, NONE)
      val td = freezeBuilder (b, NONE, [], XmlName.V1_0, NONE, NONE)
    in
      {tree = td, id = MainNode idx}
    end

  fun copySubtree (n as {tree, id} : node) : node =
    case id of
      AttrNode k =>
        let
          val b = mkBuilder false
          val ak =
            addAttrEntry (b, ~1, Vector.sub (#attrName tree, k),
                          Vector.sub (#attrValue tree, k),
                          Vector.sub (#attrType tree, k),
                          psviOf n)
          val td = freezeBuilder (b, NONE, [], XmlName.V1_0, NONE, NONE)
        in
          {tree = td, id = AttrNode ak}
        end
    | NsNode k =>
        makeNamespace {prefix = Vector.sub (#nsPrefix tree, k), uri = Vector.sub (#nsUri tree, k)}
    | MainNode i =>
        (case Vector.sub (#kind tree, i) of
           DocumentNode =>
             let
               val b = mkBuilder false
               val docIdx = addMainNode (b, DocumentNode, ~1, NONE, "", 0, 0, 0, 0, 0, 0, NONE, #docUri tree, NONE)
               val prev = ref ~1
               val () = List.app (fn ch => copyNodeIntoBuilder (b, docIdx, prev, initialNsScope, #docUri tree, ch)) (children n)
               val () = bufUpdate (#subtreeSize b, docIdx, bufLen (#kind b))
               val td = freezeBuilder (b, #docUri tree, #unparsedEntities tree, #xmlVersion tree, #standalone tree, #doctype tree)
             in
               {tree = td, id = MainNode docIdx}
             end
         | TextNode => makeText (stringValue n)
         | CommentNode => makeComment (stringValue n)
         | PINode => makePI {target = valOf (piTarget n), data = stringValue n}
         | _ =>
             let
               val b = mkBuilder false
               val prev = ref ~1
               val () = copyNodeIntoBuilder (b, ~1, prev, initialNsScope, NONE, n)
               val td = freezeBuilder (b, NONE, [], #xmlVersion tree, NONE, NONE)
             in
               {tree = td, id = MainNode 0}
             end)

  fun withPsvi (annotate : node -> psvi_annotation option) ({tree, id} : node) : node =
    let
      val nMain = Vector.length (#kind tree)
      val nAttr = Vector.length (#attrName tree)
      val newPsvi =
        Vector.tabulate (nMain, fn i =>
          case Vector.sub (#kind tree, i) of
            ElementNode => annotate {tree = tree, id = MainNode i}
          | _ => NONE)
      val newAttrPsvi =
        Vector.tabulate (nAttr, fn k => annotate {tree = tree, id = AttrNode k})
      val newTree : tree_data = {
        treeId = freshTreeId (),
        kind = #kind tree,
        parent = #parent tree,
        nextSibling = #nextSibling tree,
        subtreeSize = #subtreeSize tree,
        qname = #qname tree,
        text = #text tree,
        attrStart = #attrStart tree,
        attrCount = #attrCount tree,
        nsStart = #nsStart tree,
        nsCount = #nsCount tree,
        declNsStart = #declNsStart tree,
        declNsCount = #declNsCount tree,
        declNs = #declNs tree,
        span = #span tree,
        baseUri = #baseUri tree,
        psvi = newPsvi,
        attrParent = #attrParent tree,
        attrName = #attrName tree,
        attrValue = #attrValue tree,
        attrType = #attrType tree,
        attrPsvi = newAttrPsvi,
        nsParent = #nsParent tree,
        nsPrefix = #nsPrefix tree,
        nsUri = #nsUri tree,
        docUri = #docUri tree,
        unparsedEntities = #unparsedEntities tree,
        xmlVersion = #xmlVersion tree,
        standalone = #standalone tree,
        doctype = #doctype tree
      }
    in
      {tree = newTree, id = id}
    end

  (* ---- Persistent AVL Map (keyed by XdmAtomic.compareSameKey) ---- *)

  val mapEmpty : xdm_map = MEmpty

  fun mapHeight MEmpty = 0
    | mapHeight (MNode r) = #height r

  fun mapSize MEmpty = 0
    | mapSize (MNode r) = #count r

  fun mkMNode (k, v, l, r) =
    MNode {
      height = 1 + Int.max (mapHeight l, mapHeight r),
      count = 1 + mapSize l + mapSize r,
      key = k,
      value = v,
      left = l,
      right = r
    }

  fun rotRight (MNode {key, value, left = MNode l, right, ...}) =
        mkMNode (#key l, #value l, #left l, mkMNode (key, value, #right l, right))
    | rotRight m = m

  fun rotLeft (MNode {key, value, left, right = MNode r, ...}) =
        mkMNode (#key r, #value r, mkMNode (key, value, left, #left r), #right r)
    | rotLeft m = m

  fun balanceM (k, v, l, r) =
    let val bf = mapHeight l - mapHeight r
    in
      if bf > 1 then
        case l of
          MNode lr =>
            if mapHeight (#left lr) < mapHeight (#right lr) then
              rotRight (mkMNode (k, v, rotLeft l, r))
            else rotRight (mkMNode (k, v, l, r))
        | MEmpty => mkMNode (k, v, l, r)
      else if bf < ~1 then
        case r of
          MNode rr =>
            if mapHeight (#right rr) < mapHeight (#left rr) then
              rotLeft (mkMNode (k, v, l, rotRight r))
            else rotLeft (mkMNode (k, v, l, r))
        | MEmpty => mkMNode (k, v, l, r)
      else mkMNode (k, v, l, r)
    end

  fun mapGet (m : xdm_map, k : XdmAtomic.atomic) : seq option =
    case m of
      MEmpty => NONE
    | MNode {key, value, left, right, ...} =>
        (case XdmAtomic.compareSameKey (k, key) of
           EQUAL => SOME value
         | LESS => mapGet (left, k)
         | GREATER => mapGet (right, k))

  fun mapContains (m : xdm_map, k : XdmAtomic.atomic) : bool =
    isSome (mapGet (m, k))

  fun mapPut (m : xdm_map, k : XdmAtomic.atomic, v : seq) : xdm_map =
    case m of
      MEmpty => mkMNode (k, v, MEmpty, MEmpty)
    | MNode {key, value, left, right, ...} =>
        (case XdmAtomic.compareSameKey (k, key) of
           EQUAL => mkMNode (k, v, left, right)
         | LESS => balanceM (key, value, mapPut (left, k, v), right)
         | GREATER => balanceM (key, value, left, mapPut (right, k, v)))

  fun deleteMinM (MNode {key, value, left = MEmpty, right, ...}) = (key, value, right)
    | deleteMinM (MNode {key, value, left, right, ...}) =
        let val (mk, mv, l') = deleteMinM left
        in (mk, mv, balanceM (key, value, l', right)) end
    | deleteMinM MEmpty = raise Domain

  fun mapRemove (m : xdm_map, k : XdmAtomic.atomic) : xdm_map =
    case m of
      MEmpty => MEmpty
    | MNode {key, value, left, right, ...} =>
        (case XdmAtomic.compareSameKey (k, key) of
           LESS => balanceM (key, value, mapRemove (left, k), right)
         | GREATER => balanceM (key, value, left, mapRemove (right, k))
         | EQUAL =>
             (case (left, right) of
                (MEmpty, _) => right
              | (_, MEmpty) => left
              | _ =>
                  let val (mk, mv, r') = deleteMinM right
                  in balanceM (mk, mv, left, r') end))

  fun mapEntries (m : xdm_map) : (XdmAtomic.atomic * seq) list =
    let
      fun walk (MEmpty, acc) = acc
        | walk (MNode {key, value, left, right, ...}, acc) =
            walk (left, (key, value) :: walk (right, acc))
    in
      walk (m, [])
    end

  fun mapKeys (m : xdm_map) : XdmAtomic.atomic list =
    let
      fun walk (MEmpty, acc) = acc
        | walk (MNode {key, left, right, ...}, acc) =
            walk (left, key :: walk (right, acc))
    in
      walk (m, [])
    end

  (* ---- Persistent 16-way Radix Vector Array (1-based) ---- *)

  val arrayEmpty : xdm_array =
    XArr {size = 0, shift = 0, root = ALeaf (Vector.fromList [])}

  fun arraySize (XArr {size, ...}) = size

  fun slotOf (idx0 : int, level : int) : int =
    Word.toInt (Word.andb (Word.>> (Word.fromInt idx0, Word.fromInt level), 0w15))

  fun vecAppend (v : 'a vector, x : 'a) : 'a vector =
    let val n = Vector.length v
    in Vector.tabulate (n + 1, fn i => if i < n then Vector.sub (v, i) else x) end

  fun vecUpdate (v : 'a vector, idx : int, x : 'a) : 'a vector =
    Vector.tabulate (Vector.length v, fn i => if i = idx then x else Vector.sub (v, i))

  fun newArrPath (level : int, x : seq) : arr_node =
    if level = 0 then ALeaf (Vector.fromList [x])
    else ABranch (Vector.fromList [newArrPath (level - 4, x)])

  fun arrAppendRec (level : int, idx0 : int, node : arr_node, x : seq) : arr_node =
    case node of
      ALeaf v => ALeaf (vecAppend (v, x))
    | ABranch ch =>
        let val s = slotOf (idx0, level)
        in
          if s < Vector.length ch then
            ABranch (vecUpdate (ch, s, arrAppendRec (level - 4, idx0, Vector.sub (ch, s), x)))
          else
            ABranch (vecAppend (ch, newArrPath (level - 4, x)))
        end

  fun arrayAppend (XArr {size, shift, root}, x : seq) : xdm_array =
    let
      val cap = Word.toInt (Word.<< (0w16, Word.fromInt shift))
    in
      if size >= cap then
        XArr {
          size = size + 1,
          shift = shift + 4,
          root = ABranch (Vector.fromList [root, newArrPath (shift, x)])
        }
      else
        XArr {
          size = size + 1,
          shift = shift,
          root = arrAppendRec (shift, size, root, x)
        }
    end

  fun arrayFromList (xs : seq list) : xdm_array =
    List.foldl (fn (x, acc) => arrayAppend (acc, x)) arrayEmpty xs

  fun arrayGet (XArr {size, shift, root}, idx1 : int) : seq =
    if idx1 < 1 orelse idx1 > size then raise Subscript
    else
      let
        val idx0 = idx1 - 1
        fun go (level, node) =
          case node of
            ALeaf v => Vector.sub (v, slotOf (idx0, 0))
          | ABranch ch => go (level - 4, Vector.sub (ch, slotOf (idx0, level)))
      in
        go (shift, root)
      end

  fun arrayPut (XArr {size, shift, root}, idx1 : int, x : seq) : xdm_array =
    if idx1 < 1 orelse idx1 > size then raise Subscript
    else
      let
        val idx0 = idx1 - 1
        fun go (level, node) =
          case node of
            ALeaf v => ALeaf (vecUpdate (v, slotOf (idx0, 0), x))
          | ABranch ch =>
              let val s = slotOf (idx0, level)
              in ABranch (vecUpdate (ch, s, go (level - 4, Vector.sub (ch, s)))) end
      in
        XArr {size = size, shift = shift, root = go (shift, root)}
      end

  fun arrayToList (XArr {root, ...}) : seq list =
    let
      fun collect (ALeaf v, acc) =
            Vector.foldr (fn (x, a) => x :: a) acc v
        | collect (ABranch ch, acc) =
            Vector.foldr (fn (sub, a) => collect (sub, a)) acc ch
    in
      collect (root, [])
    end

  fun arraySubarray (arr as XArr {size, ...}, start1 : int, len : int) : xdm_array =
    if start1 < 1 orelse len < 0 orelse start1 - 1 + len > size then raise Subscript
    else
      let
        fun loop (i, acc) =
          if i >= len then acc
          else loop (i + 1, arrayAppend (acc, arrayGet (arr, start1 + i)))
      in
        loop (0, arrayEmpty)
      end

  (* ---- Function items ---- *)

  fun makeFunc (spec : {name : XmlName.qname option, arity : int, call : seq list -> seq}) : func_item =
    XFunc spec

  fun funcName (XFunc r) = #name r
  fun funcArity (XFunc r) = #arity r

  fun callFunc (XFunc {arity, call, ...}, args : seq list) : seq =
    if List.length args <> arity then raise Domain
    else call args
end
