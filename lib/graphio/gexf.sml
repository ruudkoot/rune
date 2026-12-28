(* Gephi GEXF 1.2/1.3 reader, writer, dynamic temporal interval extractor,
   compound hierarchy builder, and `viz:*` extension preservation.

   Implements: GEXF *)
structure Gexf :> GEXF =
struct
  type ext_attr = {
    uri : string option,
    prefix : string option,
    localName : string,
    value : string
  }

  datatype ext_node =
      ExtElem of {
        uri : string option,
        prefix : string option,
        localName : string,
        attrs : ext_attr list,
        children : ext_node list
      }
    | ExtText of string

  type ext_elem = {
    uri : string option,
    prefix : string option,
    localName : string,
    attrs : ext_attr list,
    children : ext_node list
  }

  datatype mode =
      ModeStatic
    | ModeDynamic

  datatype default_edge_type =
      Directed
    | Undirected
    | Mutual

  datatype time_format =
      TimeInteger
    | TimeDouble
    | TimeFloat
    | TimeDate
    | TimeDateTime

  datatype time_repr =
      ReprInterval
    | ReprTimestamp

  datatype attr_class =
      ClassNode
    | ClassEdge

  datatype attr_type =
      AttrInteger
    | AttrLong
    | AttrDouble
    | AttrFloat
    | AttrBoolean
    | AttrString
    | AttrListString
    | AttrAnyUri

  type spell = {
    startTime : string option,
    endTime : string option,
    timestamp : string option,
    startOpen : bool,
    endOpen : bool
  }

  type att_value = {
    attrFor : string,
    value : string,
    startTime : string option,
    endTime : string option,
    timestamp : string option
  }

  type attr_def = {
    id : string,
    title : string,
    attrType : attr_type,
    defaultVal : string option,
    options : string option
  }

  type attr_set = {
    attrClass : attr_class,
    mode : mode,
    attrs : attr_def list
  }

  type meta = {
    creator : string option,
    description : string option,
    keywords : string option,
    lastModifiedDate : string option
  }

  type edge_def = {
    id : string option,
    source : string,
    target : string,
    edgeType : default_edge_type option,
    label : string option,
    weight : real option,
    startTime : string option,
    endTime : string option,
    timestamp : string option,
    spells : spell list,
    attvalues : att_value list,
    extensions : ext_elem list
  }

  datatype node_def = GexfNode of {
    id : string,
    label : string option,
    pid : string option,
    parents : string list,
    startTime : string option,
    endTime : string option,
    timestamp : string option,
    spells : spell list,
    attvalues : att_value list,
    children : node_def list,
    edges : edge_def list,
    extensions : ext_elem list
  }

  type graph_def = {
    mode : mode,
    defaultEdgeType : default_edge_type,
    timeFormat : time_format,
    timeRepr : time_repr,
    startTime : string option,
    endTime : string option,
    attributeSets : attr_set list,
    nodes : node_def list,
    edges : edge_def list
  }

  type document = {
    version : string,
    meta : meta option,
    graph : graph_def
  }

  type node_payload = {
    gexfId : string,
    label : string option,
    attvalues : att_value list,
    extensions : ext_elem list
  }

  type edge_payload = {
    gexfId : string option,
    label : string option,
    weight : real,
    attvalues : att_value list,
    extensions : ext_elem list
  }

  val gexfNs13 = "http://gexf.net/1.3"
  val gexfNs12 = "http://www.gexf.net/1.2draft"
  val vizNs13 = "http://gexf.net/1.3/viz"

  fun failSyn msg = GraphIoError.fail (GraphIoError.SyntaxError, "GEXF", msg)
  fun failVal msg = GraphIoError.fail (GraphIoError.ValidationError, "GEXF", msg)

  fun trimWS (s : string) : string =
    let
      val n = size s
      fun isWS c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
      fun lo i = if i >= n orelse not (isWS (String.sub (s, i))) then i else lo (i + 1)
      fun hi i = if i <= 0 orelse not (isWS (String.sub (s, i - 1))) then i else hi (i - 1)
      val a = lo 0
      val b = hi n
    in
      if b <= a then "" else String.substring (s, a, b - a)
    end

  fun isStrictIntLexeme (s : string) : bool =
    let val n = size s
    in
      if n = 0 orelse n > 1024 then false
      else
        let
          val c0 = String.sub (s, 0)
          val i0 = if c0 = #"+" orelse c0 = #"-" then 1 else 0
          fun allDigits i =
            if i >= n then true
            else Char.isDigit (String.sub (s, i)) andalso allDigits (i + 1)
        in
          i0 < n andalso allDigits i0
        end
    end

  fun isStrictRealLexeme (s : string) : bool =
    let val n = size s
    in
      if n = 0 orelse n > 1024 then false
      else
        let
          val c0 = String.sub (s, 0)
          val i0 = if c0 = #"+" orelse c0 = #"-" then 1 else 0
          fun skipDigits i =
            if i < n andalso Char.isDigit (String.sub (s, i)) then skipDigits (i + 1) else i
          val i1 = skipDigits i0
          val hasIntDigits = i1 > i0
          val (i2, hasFracDigits) =
            if i1 < n andalso String.sub (s, i1) = #"." then
              let val j = skipDigits (i1 + 1)
              in (j, j > i1 + 1) end
            else (i1, false)
        in
          if not (hasIntDigits orelse hasFracDigits) then false
          else if i2 = n then true
          else
            let val ce = String.sub (s, i2)
            in
              if ce = #"e" orelse ce = #"E" then
                let
                  val e0 = i2 + 1
                  val e1 =
                    if e0 < n andalso (String.sub (s, e0) = #"+" orelse String.sub (s, e0) = #"-") then e0 + 1
                    else e0
                  val e2 = skipDigits e1
                in
                  e2 > e1 andalso e2 = n
                end
              else false
            end
        end
    end

  fun normRealForSml (s : string) : string =
    let
      val n = size s
      val buf = CharBuf.new (n + 2)
      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (s, i)
          in
            (if c = #"-" then CharBuf.pushChar (buf, #"~")
             else if c = #"+" then ()
             else CharBuf.pushChar (buf, c));
            loop (i + 1)
          end
    in
      loop 0;
      CharBuf.toString buf
    end

  fun parseRealVal (what : string, raw : string) : real =
    let val s = trimWS raw
    in
      if not (isStrictRealLexeme s) then failVal ("invalid " ^ what ^ ": " ^ raw)
      else
        case Real.fromString (normRealForSml s) of
          SOME w => if Real.isFinite w then w else failVal ("non-finite " ^ what ^ ": " ^ raw)
        | NONE => failVal ("invalid " ^ what ^ ": " ^ raw)
    end

  fun fmtReal (x : real) : string =
    if not (Real.isFinite x) then failVal "cannot serialize non-finite real in GEXF"
    else if Real.== (x, 0.0) then "0.0"
    else String.translate (fn #"~" => "-" | c => String.str c) (Real.toString x)

  fun mapXmlExn (XmlPos.XmlError err) =
        let
          val code =
            case #category err of
              XmlPos.Limit => GraphIoError.LimitExceeded
            | XmlPos.ExternalEntity => GraphIoError.ValidationError
            | _ => GraphIoError.SyntaxError
        in
          raise GraphIoError.GraphIoError {
            code = code,
            format = "GEXF",
            message = XmlPos.formatError err,
            pos = SOME (#startPos (#span err))
          }
        end
    | mapXmlExn (IO.Io {name, ...}) =
        GraphIoError.fail (GraphIoError.IoError, "GEXF", "I/O error on " ^ name)
    | mapXmlExn ex = raise ex

  fun localOf (e : Xml.element) = #localName (#name e)

  fun isGexfNs NONE = true
    | isGexfNs (SOME u) =
        u = "" orelse u = gexfNs13 orelse u = gexfNs12
        orelse u = "http://gexf.net/1.2" orelse u = "http://www.gexf.net/1.3"

  fun isGexfElem (e : Xml.element, expected : string) =
    localOf e = expected andalso isGexfNs (#uri (#name e))

  fun getAttr (e : Xml.element, name : string) : string option =
    case Xml.attrVal (e, name) of
      SOME v => SOME v
    | NONE =>
        (case List.find (fn (a : Xml.attribute) => #localName (#name a) = name) (#attributes e) of
           SOME a => SOME (#value a)
         | NONE => NONE)

  fun reqAttr (e : Xml.element, elemName : string, attrName : string) : string =
    case getAttr (e, attrName) of
      SOME v => v
    | NONE => failSyn ("<" ^ elemName ^ "> missing required attribute '" ^ attrName ^ "'")

  fun parseMode (SOME "dynamic") = ModeDynamic
    | parseMode (SOME "static") = ModeStatic
    | parseMode NONE = ModeStatic
    | parseMode (SOME s) = failVal ("unknown GEXF mode: " ^ s)

  fun modeToString ModeStatic = "static"
    | modeToString ModeDynamic = "dynamic"

  fun parseEdgeType (SOME "directed") = Directed
    | parseEdgeType (SOME "undirected") = Undirected
    | parseEdgeType (SOME "mutual") = Mutual
    | parseEdgeType NONE = Undirected
    | parseEdgeType (SOME s) = failVal ("unknown GEXF edge type: " ^ s)

  fun edgeTypeToString Directed = "directed"
    | edgeTypeToString Undirected = "undirected"
    | edgeTypeToString Mutual = "mutual"

  fun parseTimeFormat (SOME "integer") = TimeInteger
    | parseTimeFormat (SOME "double") = TimeDouble
    | parseTimeFormat (SOME "float") = TimeFloat
    | parseTimeFormat (SOME "date") = TimeDate
    | parseTimeFormat (SOME "dateTime") = TimeDateTime
    | parseTimeFormat (SOME "datetime") = TimeDateTime
    | parseTimeFormat NONE = TimeDouble
    | parseTimeFormat (SOME s) = failVal ("unknown GEXF timeformat: " ^ s)

  fun timeFormatToString TimeInteger = "integer"
    | timeFormatToString TimeDouble = "double"
    | timeFormatToString TimeFloat = "float"
    | timeFormatToString TimeDate = "date"
    | timeFormatToString TimeDateTime = "dateTime"

  fun parseTimeRepr (SOME "interval") = ReprInterval
    | parseTimeRepr (SOME "timestamp") = ReprTimestamp
    | parseTimeRepr NONE = ReprInterval
    | parseTimeRepr (SOME s) = failVal ("unknown GEXF timerepresentation: " ^ s)

  fun timeReprToString ReprInterval = "interval"
    | timeReprToString ReprTimestamp = "timestamp"

  fun parseAttrClass (SOME "node") = ClassNode
    | parseAttrClass (SOME "edge") = ClassEdge
    | parseAttrClass (SOME s) = failVal ("unknown GEXF attributes class: " ^ s)
    | parseAttrClass NONE = failSyn "<attributes> missing 'class'"

  fun parseAttrType (SOME "integer") = AttrInteger
    | parseAttrType (SOME "long") = AttrLong
    | parseAttrType (SOME "double") = AttrDouble
    | parseAttrType (SOME "float") = AttrFloat
    | parseAttrType (SOME "boolean") = AttrBoolean
    | parseAttrType (SOME "string") = AttrString
    | parseAttrType (SOME "liststring") = AttrListString
    | parseAttrType (SOME "anyURI") = AttrAnyUri
    | parseAttrType NONE = AttrString
    | parseAttrType (SOME s) = failVal ("unknown GEXF attribute type: " ^ s)

  fun attrTypeToString AttrInteger = "integer"
    | attrTypeToString AttrLong = "long"
    | attrTypeToString AttrDouble = "double"
    | attrTypeToString AttrFloat = "float"
    | attrTypeToString AttrBoolean = "boolean"
    | attrTypeToString AttrString = "string"
    | attrTypeToString AttrListString = "liststring"
    | attrTypeToString AttrAnyUri = "anyURI"

  fun parseBoolDefault (SOME s, def) =
        let val low = String.map Char.toLower s
        in
          if low = "true" orelse low = "1" then true
          else if low = "false" orelse low = "0" then false
          else failVal ("invalid boolean attribute: " ^ s)
        end
    | parseBoolDefault (NONE, def) = def

  fun xmlAttrToExt (a : Xml.attribute) : ext_attr =
    {
      uri = #uri (#name a),
      prefix = #prefix (#name a),
      localName = #localName (#name a),
      value = #value a
    }

  fun xmlNodesToExt (lim : GraphIoLimits.limits, depth : int, nodes : Xml.node list) : ext_node list =
    let
      val () = GraphIoLimits.checkDepth (lim, depth)
      fun cvt (Xml.Text s) = SOME (ExtText s)
        | cvt (Xml.Element el) =
            let
              val attrs = map xmlAttrToExt (#attributes el)
              val nsAttrs =
                List.mapPartial (fn (ns : XmlStream.ns_decl) =>
                  case #prefix ns of
                    NONE => SOME {uri = SOME XmlName.xmlnsNamespace, prefix = NONE, localName = "xmlns", value = #uri ns}
                  | SOME p => SOME {uri = SOME XmlName.xmlnsNamespace, prefix = SOME "xmlns", localName = p, value = #uri ns})
                  (#namespaces el)
              val children = xmlNodesToExt (lim, depth + 1, #children el)
            in
              SOME (ExtElem {
                uri = #uri (#name el),
                prefix = #prefix (#name el),
                localName = #localName (#name el),
                attrs = nsAttrs @ attrs,
                children = children
              })
            end
        | cvt (Xml.Comment _) = NONE
        | cvt (Xml.PI _) = NONE
        | cvt (Xml.UnexpandedEntity s) = SOME (ExtText ("&" ^ s ^ ";"))
    in
      List.mapPartial cvt nodes
    end

  fun xmlElemToExt (lim : GraphIoLimits.limits, depth : int, el : Xml.element) : ext_elem =
    let
      val attrs = map xmlAttrToExt (#attributes el)
      val nsAttrs =
        List.mapPartial (fn (ns : XmlStream.ns_decl) =>
          case #prefix ns of
            NONE => SOME {uri = SOME XmlName.xmlnsNamespace, prefix = NONE, localName = "xmlns", value = #uri ns}
          | SOME p => SOME {uri = SOME XmlName.xmlnsNamespace, prefix = SOME "xmlns", localName = p, value = #uri ns})
          (#namespaces el)
    in
      {
        uri = #uri (#name el),
        prefix = #prefix (#name el),
        localName = #localName (#name el),
        attrs = nsAttrs @ attrs,
        children = xmlNodesToExt (lim, depth + 1, #children el)
      }
    end

  fun parseMeta (el : Xml.element) : meta =
    let
      val lastMod = getAttr (el, "lastmodifieddate")
      val creatorRef = ref NONE
      val descRef = ref NONE
      val kwRef = ref NONE
      fun step (Xml.Element ch) =
            if isGexfElem (ch, "creator") then creatorRef := SOME (Xml.textContent ch)
            else if isGexfElem (ch, "description") then descRef := SOME (Xml.textContent ch)
            else if isGexfElem (ch, "keywords") then kwRef := SOME (Xml.textContent ch)
            else ()
        | step _ = ()
    in
      List.app step (#children el);
      {
        creator = !creatorRef,
        description = !descRef,
        keywords = !kwRef,
        lastModifiedDate = lastMod
      }
    end

  fun parseAttrDef (el : Xml.element) : attr_def =
    let
      val id = reqAttr (el, "attribute", "id")
      val title = case getAttr (el, "title") of SOME s => s | NONE => id
      val attrType = parseAttrType (getAttr (el, "type"))
      val defRef = ref NONE
      val optRef = ref NONE
      fun step (Xml.Element ch) =
            if isGexfElem (ch, "default") then defRef := SOME (Xml.textContent ch)
            else if isGexfElem (ch, "options") then optRef := SOME (Xml.textContent ch)
            else ()
        | step _ = ()
    in
      List.app step (#children el);
      {
        id = id,
        title = title,
        attrType = attrType,
        defaultVal = !defRef,
        options = !optRef
      }
    end

  fun parseAttrSet (lim : GraphIoLimits.limits, el : Xml.element, attrCount : int ref) : attr_set =
    let
      val attrClass = parseAttrClass (getAttr (el, "class"))
      val mode = parseMode (getAttr (el, "mode"))
      val attrsAcc = ref ([] : attr_def list)
      fun step (Xml.Element ch) =
            if isGexfElem (ch, "attribute") then
              (attrCount := !attrCount + 1;
               GraphIoLimits.checkAttrs (lim, !attrCount);
               attrsAcc := parseAttrDef ch :: !attrsAcc)
            else ()
        | step _ = ()
    in
      List.app step (#children el);
      {attrClass = attrClass, mode = mode, attrs = List.rev (!attrsAcc)}
    end

  fun parseSpell (el : Xml.element) : spell =
    {
      startTime = getAttr (el, "start"),
      endTime = getAttr (el, "end"),
      timestamp = getAttr (el, "timestamp"),
      startOpen = parseBoolDefault (getAttr (el, "startopen"), false),
      endOpen = parseBoolDefault (getAttr (el, "endopen"), false)
    }

  fun parseSpellsElem (el : Xml.element) : spell list =
    List.mapPartial (fn Xml.Element ch =>
      if isGexfElem (ch, "spell") then SOME (parseSpell ch) else NONE
    | _ => NONE) (#children el)

  fun parseAttValuesElem (lim : GraphIoLimits.limits, el : Xml.element, attrCount : int ref) : att_value list =
    List.mapPartial (fn Xml.Element ch =>
      if isGexfElem (ch, "attvalue") then
        let
          val () = (attrCount := !attrCount + 1; GraphIoLimits.checkAttrs (lim, !attrCount))
          val attrFor =
            case getAttr (ch, "for") of
              SOME s => s
            | NONE => reqAttr (ch, "attvalue", "id")
          val value = reqAttr (ch, "attvalue", "value")
        in
          SOME {
            attrFor = attrFor,
            value = value,
            startTime = getAttr (ch, "start"),
            endTime = getAttr (ch, "end"),
            timestamp = getAttr (ch, "timestamp")
          }
        end
      else NONE
    | _ => NONE) (#children el)

  fun parseParentsElem (el : Xml.element) : string list =
    List.mapPartial (fn Xml.Element ch =>
      if isGexfElem (ch, "parent") then SOME (reqAttr (ch, "parent", "for")) else NONE
    | _ => NONE) (#children el)

  fun parseEdge (lim : GraphIoLimits.limits, depth : int, el : Xml.element,
                 edgeCount : int ref, attrCount : int ref) : edge_def =
    let
      val () = (edgeCount := !edgeCount + 1; GraphIoLimits.checkEdges (lim, !edgeCount))
      val id = getAttr (el, "id")
      val source = reqAttr (el, "edge", "source")
      val target = reqAttr (el, "edge", "target")
      val edgeType =
        case getAttr (el, "type") of
          SOME s => SOME (parseEdgeType (SOME s))
        | NONE => NONE
      val label = getAttr (el, "label")
      val weight =
        case getAttr (el, "weight") of
          NONE => NONE
        | SOME s => SOME (parseRealVal ("edge weight", s))
      val spellsAcc = ref ([] : spell list)
      val attAcc = ref ([] : att_value list)
      val extAcc = ref ([] : ext_elem list)
      fun step (Xml.Element ch) =
            if isGexfElem (ch, "spells") then
              spellsAcc := List.revAppend (parseSpellsElem ch, !spellsAcc)
            else if isGexfElem (ch, "attvalues") then
              attAcc := List.revAppend (parseAttValuesElem (lim, ch, attrCount), !attAcc)
            else
              extAcc := xmlElemToExt (lim, depth + 1, ch) :: !extAcc
        | step _ = ()
    in
      List.app step (#children el);
      {
        id = id,
        source = source,
        target = target,
        edgeType = edgeType,
        label = label,
        weight = weight,
        startTime = getAttr (el, "start"),
        endTime = getAttr (el, "end"),
        timestamp = getAttr (el, "timestamp"),
        spells = List.rev (!spellsAcc),
        attvalues = List.rev (!attAcc),
        extensions = List.rev (!extAcc)
      }
    end

  fun parseNode (lim : GraphIoLimits.limits, depth : int, el : Xml.element,
                 nodeCount : int ref, edgeCount : int ref, attrCount : int ref) : node_def =
    let
      val () = GraphIoLimits.checkDepth (lim, depth)
      val () = (nodeCount := !nodeCount + 1; GraphIoLimits.checkNodes (lim, !nodeCount))
      val id = reqAttr (el, "node", "id")
      val label = getAttr (el, "label")
      val pid = getAttr (el, "pid")
      val parentsAcc = ref ([] : string list)
      val spellsAcc = ref ([] : spell list)
      val attAcc = ref ([] : att_value list)
      val childrenAcc = ref ([] : node_def list)
      val edgesAcc = ref ([] : edge_def list)
      val extAcc = ref ([] : ext_elem list)
      fun step (Xml.Element ch) =
            if isGexfElem (ch, "parents") then
              parentsAcc := List.revAppend (parseParentsElem ch, !parentsAcc)
            else if isGexfElem (ch, "spells") then
              spellsAcc := List.revAppend (parseSpellsElem ch, !spellsAcc)
            else if isGexfElem (ch, "attvalues") then
              attAcc := List.revAppend (parseAttValuesElem (lim, ch, attrCount), !attAcc)
            else if isGexfElem (ch, "nodes") then
              List.app (fn Xml.Element nEl =>
                if isGexfElem (nEl, "node") then
                  childrenAcc := parseNode (lim, depth + 1, nEl, nodeCount, edgeCount, attrCount) :: !childrenAcc
                else ()
              | _ => ()) (#children ch)
            else if isGexfElem (ch, "edges") then
              List.app (fn Xml.Element eEl =>
                if isGexfElem (eEl, "edge") then
                  edgesAcc := parseEdge (lim, depth + 1, eEl, edgeCount, attrCount) :: !edgesAcc
                else ()
              | _ => ()) (#children ch)
            else
              extAcc := xmlElemToExt (lim, depth + 1, ch) :: !extAcc
        | step _ = ()
    in
      List.app step (#children el);
      GexfNode {
        id = id,
        label = label,
        pid = pid,
        parents = List.rev (!parentsAcc),
        startTime = getAttr (el, "start"),
        endTime = getAttr (el, "end"),
        timestamp = getAttr (el, "timestamp"),
        spells = List.rev (!spellsAcc),
        attvalues = List.rev (!attAcc),
        children = List.rev (!childrenAcc),
        edges = List.rev (!edgesAcc),
        extensions = List.rev (!extAcc)
      }
    end

  fun parseGraph (lim : GraphIoLimits.limits, el : Xml.element) : graph_def =
    let
      val mode = parseMode (getAttr (el, "mode"))
      val defaultEdgeType = parseEdgeType (getAttr (el, "defaultedgetype"))
      val timeFormat = parseTimeFormat (getAttr (el, "timeformat"))
      val timeRepr = parseTimeRepr (getAttr (el, "timerepresentation"))
      val startTime = getAttr (el, "start")
      val endTime = getAttr (el, "end")
      val nodeCount = ref 0
      val edgeCount = ref 0
      val attrCount = ref 0
      val attrSetsAcc = ref ([] : attr_set list)
      val nodesAcc = ref ([] : node_def list)
      val edgesAcc = ref ([] : edge_def list)
      fun step (Xml.Element ch) =
            if isGexfElem (ch, "attributes") then
              attrSetsAcc := parseAttrSet (lim, ch, attrCount) :: !attrSetsAcc
            else if isGexfElem (ch, "nodes") then
              List.app (fn Xml.Element nEl =>
                if isGexfElem (nEl, "node") then
                  nodesAcc := parseNode (lim, 2, nEl, nodeCount, edgeCount, attrCount) :: !nodesAcc
                else ()
              | _ => ()) (#children ch)
            else if isGexfElem (ch, "edges") then
              List.app (fn Xml.Element eEl =>
                if isGexfElem (eEl, "edge") then
                  edgesAcc := parseEdge (lim, 2, eEl, edgeCount, attrCount) :: !edgesAcc
                else ()
              | _ => ()) (#children ch)
            else ()
        | step _ = ()
    in
      List.app step (#children el);
      {
        mode = mode,
        defaultEdgeType = defaultEdgeType,
        timeFormat = timeFormat,
        timeRepr = timeRepr,
        startTime = startTime,
        endTime = endTime,
        attributeSets = List.rev (!attrSetsAcc),
        nodes = List.rev (!nodesAcc),
        edges = List.rev (!edgesAcc)
      }
    end

  fun fromXmlDoc (lim : GraphIoLimits.limits, doc : Xml.document) : document =
    let
      val root = #root doc
      val () =
        if isGexfElem (root, "gexf") then ()
        else failSyn ("expected root element <gexf>, got <" ^ localOf root ^ ">")
      val version = case getAttr (root, "version") of SOME v => v | NONE => "1.3"
      val metaRef = ref (NONE : meta option)
      val graphRef = ref (NONE : graph_def option)
      fun step (Xml.Element ch) =
            if isGexfElem (ch, "meta") then metaRef := SOME (parseMeta ch)
            else if isGexfElem (ch, "graph") then graphRef := SOME (parseGraph (lim, ch))
            else ()
        | step _ = ()
    in
      List.app step (#children root);
      case !graphRef of
        NONE => failSyn "<gexf> missing required <graph> element"
      | SOME g => {version = version, meta = !metaRef, graph = g}
    end

  fun decodeWith (lim : GraphIoLimits.limits) (text : string) : document =
    let
      val () = GraphIoLimits.validate lim
      val () = GraphIoLimits.checkBytes (lim, size text)
      val cfg = GraphIoLimits.toXmlConfig lim
      val xmlDoc = Xml.parseWith cfg text handle ex => mapXmlExn ex
    in
      fromXmlDoc (lim, xmlDoc)
    end

  fun decode text = decodeWith GraphIoLimits.defaultLimits text

  fun decodeFile (lim : GraphIoLimits.limits) (path : string) : document =
    let
      val () = GraphIoLimits.validate lim
      val cfg = GraphIoLimits.toXmlConfig lim
      val xmlDoc = Xml.parseFile cfg path handle ex => mapXmlExn ex
    in
      fromXmlDoc (lim, xmlDoc)
    end

  (* ---- Encoding to XML ---- *)

  fun extNodesToXmlWithNs (inScope : (string option * string) list, nodes : ext_node list) : Xml.node list =
    let
      fun hasBinding (pOpt, u) [] = false
        | hasBinding (pOpt, u) ((p0, u0) :: rest) =
            (pOpt = p0 andalso u = u0) orelse hasBinding (pOpt, u) rest
      fun cvt (ExtText s) = XmlBuild.txt s
        | cvt (ExtElem {uri, prefix, localName, attrs, children}) =
            let
              val q = XmlBuild.qname {uri = uri, prefix = prefix, localName = localName}
              fun splitAttr ({uri = au, prefix = ap, localName = al, value}, (nsAcc, scopeAcc, attrAcc)) =
                if al = "xmlns" andalso ap = NONE then
                  (XmlBuild.xmlns value :: nsAcc, (NONE, value) :: scopeAcc, attrAcc)
                else if ap = SOME "xmlns" then
                  (XmlBuild.xmlnsPrefix (al, value) :: nsAcc, (SOME al, value) :: scopeAcc, attrAcc)
                else
                  let
                    val aq = XmlBuild.qname {uri = au, prefix = ap, localName = al}
                    val (nsAcc1, scopeAcc1) =
                      case (ap, au) of
                        (SOME p, SOME u) =>
                          if hasBinding (SOME p, u) scopeAcc then (nsAcc, scopeAcc)
                          else (XmlBuild.xmlnsPrefix (p, u) :: nsAcc, (SOME p, u) :: scopeAcc)
                      | _ => (nsAcc, scopeAcc)
                  in
                    (nsAcc1, scopeAcc1, XmlBuild.attrQ (aq, value) :: attrAcc)
                  end
              val (nsList0, scope1, attrList) = List.foldl splitAttr ([], inScope, []) attrs
              val (nsList1, scope2) =
                case (prefix, uri) of
                  (SOME p, SOME u) =>
                    if hasBinding (SOME p, u) scope1 then (nsList0, scope1)
                    else (XmlBuild.xmlnsPrefix (p, u) :: nsList0, (SOME p, u) :: scope1)
                | (NONE, SOME u) =>
                    if u = "" orelse hasBinding (NONE, u) scope1 then (nsList0, scope1)
                    else (XmlBuild.xmlns u :: nsList0, (NONE, u) :: scope1)
                | _ => (nsList0, scope1)
              val el =
                XmlBuild.elQ q (List.rev nsList1 @ List.rev attrList)
                  (extNodesToXmlWithNs (scope2, children))
            in
              XmlBuild.node el
            end
    in
      map cvt nodes
    end

  fun extElemToXmlNode ({uri, prefix, localName, attrs, children} : ext_elem) : Xml.node =
    case extNodesToXmlWithNs ([(NONE, gexfNs13), (SOME "viz", vizNs13)],
           [ExtElem {uri = uri, prefix = prefix, localName = localName, attrs = attrs, children = children}]) of
      [n] => n
    | _ => XmlBuild.txt ""

  fun optAttr (k, NONE) = []
    | optAttr (k, SOME v) = [XmlBuild.attr (k, v)]

  fun encodeMeta (m : meta) : Xml.node =
    let
      val attrs = optAttr ("lastmodifieddate", #lastModifiedDate m)
      fun optEl (tag, NONE) = []
        | optEl (tag, SOME s) = [XmlBuild.node (XmlBuild.el tag [] [XmlBuild.txt s])]
      val children =
        optEl ("creator", #creator m)
        @ optEl ("description", #description m)
        @ optEl ("keywords", #keywords m)
    in
      XmlBuild.node (XmlBuild.el "meta" attrs children)
    end

  fun encodeAttrSet (aset : attr_set) : Xml.node =
    let
      val clsStr = case #attrClass aset of ClassNode => "node" | ClassEdge => "edge"
      val attrs = [XmlBuild.attr ("class", clsStr), XmlBuild.attr ("mode", modeToString (#mode aset))]
      fun encAttr (a : attr_def) =
        let
          val aa =
            [XmlBuild.attr ("id", #id a),
             XmlBuild.attr ("title", #title a),
             XmlBuild.attr ("type", attrTypeToString (#attrType a))]
          val ch =
            (case #defaultVal a of NONE => [] | SOME s => [XmlBuild.node (XmlBuild.el "default" [] [XmlBuild.txt s])])
            @ (case #options a of NONE => [] | SOME s => [XmlBuild.node (XmlBuild.el "options" [] [XmlBuild.txt s])])
        in
          XmlBuild.node (XmlBuild.el "attribute" aa ch)
        end
    in
      XmlBuild.node (XmlBuild.el "attributes" attrs (map encAttr (#attrs aset)))
    end

  fun encodeSpells [] = []
    | encodeSpells sp =
        let
          fun encSpell (s : spell) =
            let
              val attrs =
                optAttr ("start", #startTime s)
                @ optAttr ("end", #endTime s)
                @ optAttr ("timestamp", #timestamp s)
                @ (if #startOpen s then [XmlBuild.attr ("startopen", "true")] else [])
                @ (if #endOpen s then [XmlBuild.attr ("endopen", "true")] else [])
            in
              XmlBuild.node (XmlBuild.el "spell" attrs [])
            end
        in
          [XmlBuild.node (XmlBuild.el "spells" [] (map encSpell sp))]
        end

  fun encodeAttValues [] = []
    | encodeAttValues avs =
        let
          fun encAv (av : att_value) =
            let
              val attrs =
                [XmlBuild.attr ("for", #attrFor av), XmlBuild.attr ("value", #value av)]
                @ optAttr ("start", #startTime av)
                @ optAttr ("end", #endTime av)
                @ optAttr ("timestamp", #timestamp av)
            in
              XmlBuild.node (XmlBuild.el "attvalue" attrs [])
            end
        in
          [XmlBuild.node (XmlBuild.el "attvalues" [] (map encAv avs))]
        end

  fun encodeEdge (e : edge_def) : Xml.node =
    let
      val attrs =
        optAttr ("id", #id e)
        @ [XmlBuild.attr ("source", #source e), XmlBuild.attr ("target", #target e)]
        @ optAttr ("type", Option.map edgeTypeToString (#edgeType e))
        @ optAttr ("label", #label e)
        @ optAttr ("weight", Option.map fmtReal (#weight e))
        @ optAttr ("start", #startTime e)
        @ optAttr ("end", #endTime e)
        @ optAttr ("timestamp", #timestamp e)
      val children =
        encodeSpells (#spells e)
        @ encodeAttValues (#attvalues e)
        @ map extElemToXmlNode (#extensions e)
    in
      XmlBuild.node (XmlBuild.el "edge" attrs children)
    end

  fun encodeNode (GexfNode n) : Xml.node =
    let
      val attrs =
        [XmlBuild.attr ("id", #id n)]
        @ optAttr ("label", #label n)
        @ optAttr ("pid", #pid n)
        @ optAttr ("start", #startTime n)
        @ optAttr ("end", #endTime n)
        @ optAttr ("timestamp", #timestamp n)
      val parentsEl =
        case #parents n of
          [] => []
        | ps => [XmlBuild.node (XmlBuild.el "parents" []
                  (map (fn p => XmlBuild.node (XmlBuild.el "parent" [XmlBuild.attr ("for", p)] [])) ps))]
      val childrenEl =
        case #children n of
          [] => []
        | cs => [XmlBuild.node (XmlBuild.el "nodes" [] (map encodeNode cs))]
      val edgesEl =
        case #edges n of
          [] => []
        | es => [XmlBuild.node (XmlBuild.el "edges" [] (map encodeEdge es))]
      val children =
        parentsEl
        @ encodeSpells (#spells n)
        @ encodeAttValues (#attvalues n)
        @ childrenEl
        @ edgesEl
        @ map extElemToXmlNode (#extensions n)
    in
      XmlBuild.node (XmlBuild.el "node" attrs children)
    end

  fun toXmlDoc (doc : document) : Xml.document =
    let
      val g = #graph doc
      val gAttrs =
        [XmlBuild.attr ("mode", modeToString (#mode g)),
         XmlBuild.attr ("defaultedgetype", edgeTypeToString (#defaultEdgeType g)),
         XmlBuild.attr ("timeformat", timeFormatToString (#timeFormat g)),
         XmlBuild.attr ("timerepresentation", timeReprToString (#timeRepr g))]
        @ optAttr ("start", #startTime g)
        @ optAttr ("end", #endTime g)
      val gChildren =
        map encodeAttrSet (#attributeSets g)
        @ [XmlBuild.node (XmlBuild.el "nodes" [] (map encodeNode (#nodes g)))]
        @ [XmlBuild.node (XmlBuild.el "edges" [] (map encodeEdge (#edges g)))]
      val graphEl = XmlBuild.node (XmlBuild.el "graph" gAttrs gChildren)
      val rootChildren =
        (case #meta doc of NONE => [] | SOME m => [encodeMeta m]) @ [graphEl]
      val rootEl =
        XmlBuild.el "gexf"
          [XmlBuild.xmlns gexfNs13,
           XmlBuild.xmlnsPrefix ("viz", vizNs13),
           XmlBuild.attr ("version", #version doc)]
          rootChildren
    in
      XmlBuild.doc rootEl
    end

  fun encode doc =
    Xml.write {writeXmlDecl = true, emptyElementSyntax = true, escapeNonAscii = false} (toXmlDoc doc)
    handle ex => mapXmlExn ex

  fun encodePretty width doc =
    Xml.prettyWith {indent = 2, writeXmlDecl = true, emptyElementSyntax = true, trimIgnorableWhitespace = true}
      width (toXmlDoc doc)
    handle ex => mapXmlExn ex

  fun encodeFile path doc =
    FileIo.writeTextAtomic (path, encode doc)
    handle IO.Io {name, ...} =>
      GraphIoError.fail (GraphIoError.IoError, "GEXF", "failed to write " ^ name)

  (* ---- Temporal Parsing & Filtering ---- *)

  fun parseDigits (s, i, len) =
    if i + len > size s then NONE
    else
      let
        fun loop (j, acc) =
          if j >= i + len then SOME acc
          else
            let val c = String.sub (s, j)
            in
              if Char.isDigit c then loop (j + 1, acc * 10 + (Char.ord c - Char.ord #"0"))
              else NONE
            end
      in
        loop (i, 0)
      end

  (* Civil days since 1970-01-01 (Howard Hinnant algorithm, 31-bit safe via IntInf). *)
  fun daysFromCivil (y0 : int, m0 : int, d0 : int) : real =
    let
      val y = IntInf.fromInt (if m0 <= 2 then y0 - 1 else y0)
      val era = IntInf.div (if y >= IntInf.fromInt 0 then y else y - IntInf.fromInt 399, IntInf.fromInt 400)
      val yoe = y - era * IntInf.fromInt 400
      val m = IntInf.fromInt m0
      val d = IntInf.fromInt d0
      val doy = IntInf.div (IntInf.fromInt 153 * (m + (if m > IntInf.fromInt 2 then IntInf.fromInt (~3) else IntInf.fromInt 9)) + IntInf.fromInt 2, IntInf.fromInt 5) + d - IntInf.fromInt 1
      val doe = yoe * IntInf.fromInt 365 + IntInf.div (yoe, IntInf.fromInt 4) - IntInf.div (yoe, IntInf.fromInt 100) + doy
      val totalDays = era * IntInf.fromInt 146097 + doe - IntInf.fromInt 719468
    in
      Real.fromLargeInt totalDays
    end

  fun isLeapYear (y : int) : bool =
    (y mod 4 = 0 andalso y mod 100 <> 0) orelse y mod 400 = 0

  fun daysInMonth (y : int, m : int) : int =
    case m of
      1 => 31
    | 2 => if isLeapYear y then 29 else 28
    | 3 => 31
    | 4 => 30
    | 5 => 31
    | 6 => 30
    | 7 => 31
    | 8 => 31
    | 9 => 30
    | 10 => 31
    | 11 => 30
    | 12 => 31
    | _ => 0

  fun parseIsoDatePrefix (s : string) : real option =
    if size s < 10 then NONE
    else if String.sub (s, 4) <> #"-" orelse String.sub (s, 7) <> #"-" then NONE
    else
      case (parseDigits (s, 0, 4), parseDigits (s, 5, 2), parseDigits (s, 8, 2)) of
        (SOME y, SOME m, SOME d) =>
          if m >= 1 andalso m <= 12 andalso d >= 1 andalso d <= daysInMonth (y, m) then
            SOME (daysFromCivil (y, m, d))
          else NONE
      | _ => NONE

  fun parseTime (fmt : time_format) (raw : string) : real =
    let val s = trimWS raw
    in
      case fmt of
        TimeInteger =>
          if not (isStrictIntLexeme s) then failVal ("invalid integer timestamp: " ^ raw)
          else
            let
              val sml =
                if String.sub (s, 0) = #"+" then String.extract (s, 1, NONE)
                else if String.sub (s, 0) = #"-" then "~" ^ String.extract (s, 1, NONE)
                else s
            in
              case IntInf.fromString sml of
                SOME i =>
                  let val r = Real.fromLargeInt i
                  in if Real.isFinite r then r else failVal ("non-finite integer timestamp: " ^ raw) end
              | NONE => failVal ("invalid integer timestamp: " ^ raw)
            end
      | TimeDouble => parseRealVal ("double timestamp", s)
      | TimeFloat => parseRealVal ("float timestamp", s)
      | TimeDate =>
          if size s <> 10 then failVal ("invalid ISO date timestamp: " ^ raw)
          else
            (case parseIsoDatePrefix s of
               SOME d => d
             | NONE => failVal ("invalid ISO date timestamp: " ^ raw))
      | TimeDateTime =>
          (case parseIsoDatePrefix s of
             NONE => failVal ("invalid ISO dateTime timestamp: " ^ raw)
           | SOME days =>
               let val n = size s
               in
                 if n = 10 then days * 86400.0
                 else if n >= 19 andalso (String.sub (s, 10) = #"T" orelse String.sub (s, 10) = #" ")
                         andalso String.sub (s, 13) = #":" andalso String.sub (s, 16) = #":" then
                   case (parseDigits (s, 11, 2), parseDigits (s, 14, 2), parseDigits (s, 17, 2)) of
                     (SOME hh, SOME mm, SOME ss) =>
                       if hh > 23 orelse mm > 59 orelse ss > 59 then
                         failVal ("out-of-range ISO dateTime clock: " ^ raw)
                       else
                         let
                           (* Optional fractional seconds .ddd *)
                           val (afterFrac, fracSec) =
                             if 19 < n andalso String.sub (s, 19) = #"." then
                               let
                                 fun scanFrac (i, scale, acc) =
                                   if i < n andalso Char.isDigit (String.sub (s, i)) then
                                     let val d = Real.fromInt (Char.ord (String.sub (s, i)) - Char.ord #"0")
                                     in scanFrac (i + 1, scale * 0.1, acc + d * scale) end
                                   else (i, acc)
                                 val (j, frac) = scanFrac (20, 0.1, 0.0)
                               in
                                 if j = 20 then failVal ("invalid fractional seconds in ISO dateTime: " ^ raw)
                                 else (j, frac)
                               end
                             else (19, 0.0)
                           (* Optional timezone suffix: Z or [+-]HH:MM *)
                           val tzOffsetSec =
                             if afterFrac = n then 0.0
                             else if afterFrac + 1 = n andalso
                                     (String.sub (s, afterFrac) = #"Z" orelse String.sub (s, afterFrac) = #"z") then
                               0.0
                             else if afterFrac + 6 = n
                                     andalso (String.sub (s, afterFrac) = #"+" orelse String.sub (s, afterFrac) = #"-")
                                     andalso String.sub (s, afterFrac + 3) = #":" then
                               case (parseDigits (s, afterFrac + 1, 2), parseDigits (s, afterFrac + 4, 2)) of
                                 (SOME tzh, SOME tzm) =>
                                   if tzh > 23 orelse tzm > 59 then
                                     failVal ("out-of-range ISO dateTime timezone: " ^ raw)
                                   else
                                     let val mag = Real.fromInt (tzh * 3600 + tzm * 60)
                                     in if String.sub (s, afterFrac) = #"+" then mag else ~mag end
                               | _ => failVal ("invalid ISO dateTime timezone: " ^ raw)
                             else failVal ("invalid ISO dateTime suffix: " ^ raw)
                         in
                           days * 86400.0 + Real.fromInt (hh * 3600 + mm * 60 + ss) + fracSec - tzOffsetSec
                         end
                   | _ => failVal ("invalid ISO dateTime clock: " ^ raw)
                 else failVal ("invalid ISO dateTime timestamp: " ^ raw)
               end)
    end

  fun intervalMatches (fmt : time_format, t : real, st : string option, en : string option, ts : string option) : bool =
    case ts of
      SOME s => Real.== (parseTime fmt s, t)
    | NONE =>
        let
          val loOk = case st of NONE => true | SOME s => parseTime fmt s <= t
          val hiOk = case en of NONE => true | SOME s => t <= parseTime fmt s
        in
          loOk andalso hiOk
        end

  fun attvaluesAt (fmt : time_format) (t : real) (vals : att_value list) : att_value list =
    List.filter (fn (av : att_value) =>
      intervalMatches (fmt, t, #startTime av, #endTime av, #timestamp av)) vals

  (* ---- Graph & Dynamic Conversion ---- *)

  fun collectDoc (lim : GraphIoLimits.limits, doc : document) =
    let
      val () = GraphIoLimits.validate lim
      val g = #graph doc
      val nodeIndex : int StringTable.table = StringTable.new 64
      val nodesArr = DynArray.new (32, {gexfId = "", label = NONE, attvalues = [], extensions = []} : node_payload)
      val nodeRawArr = DynArray.new (32, {
        gexfId = "", pid = NONE, parents = [], startTime = NONE, endTime = NONE, timestamp = NONE, spells = [] : spell list
      })
      val allEdgesAcc = DynArray.new (32, ({id = NONE, source = "", target = "", edgeType = NONE, label = NONE, weight = NONE, startTime = NONE, endTime = NONE, timestamp = NONE, spells = [], attvalues = [], extensions = []} : edge_def))

      (* Collect all nodes iteratively/depth-checked and record structural nesting. *)
      fun walkNode (depth : int, parentIdOpt : string option, GexfNode n) =
        let
          val () = GraphIoLimits.checkDepth (lim, depth)
          val gid = #id n
          val () =
            case StringTable.find (nodeIndex, gid) of
              SOME _ => failVal ("duplicate GEXF node id: " ^ gid)
            | NONE => ()
          val uid = DynArray.length nodesArr
          val () = GraphIoLimits.checkNodes (lim, uid + 1)
          val () = StringTable.insert (nodeIndex, gid, uid)
          val payload : node_payload = {
            gexfId = gid,
            label = #label n,
            attvalues = #attvalues n,
            extensions = #extensions n
          }
          val effPid =
            case #pid n of
              SOME p => SOME p
            | NONE =>
                (case #parents n of
                   p :: _ => SOME p
                 | [] => parentIdOpt)
          val () = DynArray.push (nodesArr, payload)
          val () = DynArray.push (nodeRawArr, {
            gexfId = gid,
            pid = effPid,
            parents = #parents n,
            startTime = #startTime n,
            endTime = #endTime n,
            timestamp = #timestamp n,
            spells = #spells n
          })
        in
          List.app (fn ch => walkNode (depth + 1, SOME gid, ch)) (#children n);
          List.app (fn e =>
            (GraphIoLimits.checkEdges (lim, DynArray.length allEdgesAcc + 1);
             DynArray.push (allEdgesAcc, e))) (#edges n)
        end

      val () = List.app (fn n => walkNode (1, NONE, n)) (#nodes g)
      val () = List.app (fn e =>
        (GraphIoLimits.checkEdges (lim, DynArray.length allEdgesAcc + 1);
         DynArray.push (allEdgesAcc, e))) (#edges g)

      (* Build GraphHierarchy: cluster 0 is root; any node referenced as parent becomes a cluster. *)
      val nCount = DynArray.length nodesArr
      val parentClusterMap : int IntTable.table = IntTable.new 16
      val parentClusterPairs = DynArray.new (8, (0, 0))
      val clusterParents = DynArray.new (8, NONE : int option)
      val () = DynArray.push (clusterParents, NONE) (* cluster 0 = root *)

      (* Determine parent vertex for each vertex *)
      val parentNodeArr = Array.tabulate (nCount, fn u =>
        case #pid (DynArray.sub (nodeRawArr, u)) of
          NONE => NONE
        | SOME pidStr =>
            (case StringTable.find (nodeIndex, pidStr) of
               SOME pUid => SOME pUid
             | NONE => failVal ("node '" ^ #gexfId (DynArray.sub (nodeRawArr, u)) ^ "' references unknown parent '" ^ pidStr ^ "'")))

      (* O(V) 3-color cycle detection over all parentNodeArr links (catches self-, 2-, and k-cycles). *)
      val () =
        let
          val state = Array.array (nCount, 0) (* 0 = unvisited, 1 = visiting, 2 = done *)
          fun checkFrom u =
            let
              fun walk (cur, path) =
                case Array.sub (state, cur) of
                  2 => List.app (fn v => Array.update (state, v, 2)) path
                | 1 => failVal "cycle detected in GEXF node parent hierarchy"
                | _ =>
                    (Array.update (state, cur, 1);
                     case Array.sub (parentNodeArr, cur) of
                       NONE => List.app (fn v => Array.update (state, v, 2)) (cur :: path)
                     | SOME anc => walk (anc, cur :: path))
            in
              if Array.sub (state, u) = 0 then walk (u, []) else ()
            end
          fun loop u = if u >= nCount then () else (checkFrom u; loop (u + 1))
        in
          loop 0
        end

      (* Ensure each vertex that acts as a parent has an allocated cluster id *)
      fun ensureClusterForNode (pUid : int) : int =
        case IntTable.find (parentClusterMap, pUid) of
          SOME cid => cid
        | NONE =>
            let
              val cid = DynArray.length clusterParents
              val () = DynArray.push (clusterParents, SOME 0) (* fixed below *)
              val () = IntTable.insert (parentClusterMap, pUid, cid)
              val () = DynArray.push (parentClusterPairs, (pUid, cid))
            in
              cid
            end

      val () = Array.app (fn SOME pUid => ignore (ensureClusterForNode pUid) | NONE => ()) parentNodeArr

      (* Update cluster parent links (acyclic guaranteed by 3-color check above). *)
      val () =
        DynArray.app (fn (pUid, cid) =>
          let
            val pCid =
              case Array.sub (parentNodeArr, pUid) of
                NONE => 0
              | SOME anc =>
                  (case IntTable.find (parentClusterMap, anc) of
                     SOME ancCid => ancCid
                   | NONE => 0)
          in
            DynArray.update (clusterParents, cid, SOME pCid)
          end) parentClusterPairs

      (* Assign each vertex to its cluster: if it's a parent cluster owner itself, place in its own cluster; else parent's cluster or 0 *)
      val nodeClusters = Vector.tabulate (nCount, fn u =>
        case IntTable.find (parentClusterMap, u) of
          SOME ownCid => ownCid
        | NONE =>
            (case Array.sub (parentNodeArr, u) of
               SOME pUid => (case IntTable.find (parentClusterMap, pUid) of SOME c => c | NONE => 0)
             | NONE => 0))

      val hierarchy =
        if nCount = 0 then GraphHierarchy.empty ()
        else
          GraphHierarchy.fromParentArray {
            clusterCount = DynArray.length clusterParents,
            clusterParents = DynArray.toVector clusterParents,
            nodeClusters = nodeClusters
          }

      val defDir =
        case #defaultEdgeType g of
          Undirected => false
        | Directed => true
        | Mutual => false

      val seenDir = ref false
      val seenUndir = ref false
      val resolvedEdges = DynArray.new (32, (0, 0, true, {gexfId = NONE, label = NONE, weight = 1.0, attvalues = [], extensions = []} : edge_payload, {startTime = NONE : string option, endTime = NONE : string option, timestamp = NONE : string option, spells = [] : spell list}))

      val () =
        DynArray.app (fn (e : edge_def) =>
          let
            val u =
              case StringTable.find (nodeIndex, #source e) of
                SOME uid => uid
              | NONE => failVal ("edge references unknown source node: " ^ #source e)
            val v =
              case StringTable.find (nodeIndex, #target e) of
                SOME vid => vid
              | NONE => failVal ("edge references unknown target node: " ^ #target e)
            val dir =
              case #edgeType e of
                NONE => defDir
              | SOME Directed => true
              | SOME Undirected => false
              | SOME Mutual => false
            val () = if dir then seenDir := true else seenUndir := true
            val w = case #weight e of SOME x => x | NONE => 1.0
            val payload : edge_payload = {
              gexfId = #id e,
              label = #label e,
              weight = w,
              attvalues = #attvalues e,
              extensions = #extensions e
            }
            val tInfo = {
              startTime = #startTime e,
              endTime = #endTime e,
              timestamp = #timestamp e,
              spells = #spells e
            }
          in
            DynArray.push (resolvedEdges, (u, v, dir, payload, tInfo))
          end) allEdgesAcc

      val dirMode =
        if !seenDir andalso !seenUndir then GraphCsr.Mixed
        else if !seenUndir then GraphCsr.Undirected
        else if !seenDir then GraphCsr.Directed
        else if defDir then GraphCsr.Directed
        else GraphCsr.Undirected

      val nodeIds =
        List.tabulate (nCount, fn u => (#gexfId (DynArray.sub (nodesArr, u)), u))
    in
      {
        dirMode = dirMode,
        timeFormat = #timeFormat g,
        nodesArr = nodesArr,
        nodeRawArr = nodeRawArr,
        resolvedEdges = resolvedEdges,
        hierarchy = hierarchy,
        nodeIds = nodeIds
      }
    end

  fun toGraphWithLimits (lim : GraphIoLimits.limits) (doc : document) =
    let
      val info = collectDoc (lim, doc)
      val gLim = GraphIoLimits.toGraphLimits lim
      val nList = DynArray.toList (#nodesArr info)
      val dirMode = #dirMode info
      val graph =
        if dirMode = GraphCsr.Mixed then
          let
            val b = GraphBuilder.newWithLimits gLim GraphCsr.Mixed
            val () = List.app (fn nl => ignore (GraphBuilder.addNode (b, nl))) nList
            val () =
              DynArray.app (fn (u, v, dir, ed, _) =>
                ignore (if dir then GraphBuilder.addDirectedEdge (b, {src = u, dst = v, data = ed})
                        else GraphBuilder.addUndirectedEdge (b, {src = u, dst = v, data = ed}))) (#resolvedEdges info)
          in
            GraphBuilder.freeze b
          end
        else
          let
            val eList = DynArray.foldr (fn ((u, v, _, ed, _), acc) => (u, v, ed) :: acc) [] (#resolvedEdges info)
          in
            Graph.fromEdgesWithLimits gLim dirMode {nodes = nList, edges = eList}
          end
    in
      {
        graph = graph,
        hierarchy = #hierarchy info,
        nodeIds = #nodeIds info
      }
    end

  fun toGraph doc = toGraphWithLimits GraphIoLimits.defaultLimits doc

  fun spellsToIntervals (fmt : time_format, st : string option, en : string option, ts : string option, spells : spell list) : GraphDynamic.interval list =
    let
      fun one (stOpt, enOpt, tsOpt) : GraphDynamic.interval =
        case tsOpt of
          SOME s =>
            let val t = parseTime fmt s
            in {tStart = t, tEnd = t} end
        | NONE =>
            let
              val t0 = case stOpt of SOME s => parseTime fmt s | NONE => Real.negInf
              val t1 = case enOpt of SOME s => parseTime fmt s | NONE => Real.posInf
            in
              if t0 > t1 then failVal "GEXF temporal interval has start > end"
              else {tStart = t0, tEnd = t1}
            end
    in
      case spells of
        _ :: _ => map (fn (sp : spell) => one (#startTime sp, #endTime sp, #timestamp sp)) spells
      | [] => [one (st, en, ts)]
    end

  fun toDynamicWithLimits (lim : GraphIoLimits.limits) (doc : document) : (node_payload, edge_payload) GraphDynamic.t =
    let
      val info = collectDoc (lim, doc)
      val fmt = #timeFormat info
      val nCount = DynArray.length (#nodesArr info)
      val nodeSpecs =
        List.tabulate (nCount, fn u =>
          let
            val data = DynArray.sub (#nodesArr info, u)
            val raw = DynArray.sub (#nodeRawArr info, u)
            val ivs = spellsToIntervals (fmt, #startTime raw, #endTime raw, #timestamp raw, #spells raw)
          in
            {id = u, data = data, intervals = ivs}
          end)
      val edgeSpecs =
        DynArray.foldli (fn (eid, (u, v, dir, payload, tInfo), acc) =>
          let
            val ivs = spellsToIntervals (fmt, #startTime tInfo, #endTime tInfo, #timestamp tInfo, #spells tInfo)
          in
            {id = eid, src = u, dst = v, data = payload, directed = dir, intervals = ivs} :: acc
          end) [] (#resolvedEdges info)
    in
      GraphDynamic.fromIntervals (#dirMode info) {
        nodes = nodeSpecs,
        edges = List.rev edgeSpecs
      }
    end

  fun toDynamic doc = toDynamicWithLimits GraphIoLimits.defaultLimits doc

  fun fromGraph {meta, attributeSets, graph, hierarchy} : document =
    let
      val defEdgeType =
        case Graph.direction graph of
          GraphCsr.Undirected => Undirected
        | _ => Directed
      val nodes =
        List.rev (Graph.foldNodes (fn (u, nl : node_payload, acc) =>
          let
            val pidOpt =
              case hierarchy of
                NONE => NONE
              | SOME h =>
                  if u < GraphHierarchy.nodeCount h then
                    let
                      val rootC = GraphHierarchy.root h
                      val c = GraphHierarchy.nodeCluster (h, u)
                    in
                      if c = rootC then NONE
                      else
                        case GraphHierarchy.directNodes (h, c) of
                          owner :: _ =>
                            if owner <> u then SOME (#gexfId (Graph.nodeLabel (graph, owner)))
                            else
                              (case GraphHierarchy.parent (h, c) of
                                 NONE => NONE
                               | SOME pc =>
                                   if pc = rootC then NONE
                                   else
                                     (case GraphHierarchy.directNodes (h, pc) of
                                        p :: _ => SOME (#gexfId (Graph.nodeLabel (graph, p)))
                                      | [] => NONE))
                        | [] => NONE
                    end
                  else NONE
          in
            GexfNode {
              id = #gexfId nl,
              label = #label nl,
              pid = pidOpt,
              parents = [],
              startTime = NONE,
              endTime = NONE,
              timestamp = NONE,
              spells = [],
              attvalues = #attvalues nl,
              children = [],
              edges = [],
              extensions = #extensions nl
            } :: acc
          end) [] graph)
      val edges =
        List.rev (Graph.foldEdges (fn (_, info, acc) =>
          let
            val srcLbl = Graph.nodeLabel (graph, #src info)
            val dstLbl = Graph.nodeLabel (graph, #dst info)
            val ed = #data info
            val etOpt =
              case Graph.direction graph of
                GraphCsr.Mixed => SOME (if #directed info then Directed else Undirected)
              | _ => NONE
          in
            {
              id = #gexfId ed,
              source = #gexfId srcLbl,
              target = #gexfId dstLbl,
              edgeType = etOpt,
              label = #label ed,
              weight = SOME (#weight ed),
              startTime = NONE,
              endTime = NONE,
              timestamp = NONE,
              spells = [],
              attvalues = #attvalues ed,
              extensions = #extensions ed
            } :: acc
          end) [] graph)
    in
      {
        version = "1.3",
        meta = meta,
        graph = {
          mode = ModeStatic,
          defaultEdgeType = defEdgeType,
          timeFormat = TimeDouble,
          timeRepr = ReprInterval,
          startTime = NONE,
          endTime = NONE,
          attributeSets = attributeSets,
          nodes = nodes,
          edges = edges
        }
      }
    end

  fun fromDynamic {meta, attributeSets, dynamic} : document =
    let
      val dir = GraphDynamic.direction dynamic
      val defEdgeType =
        case dir of
          GraphCsr.Undirected => Undirected
        | _ => Directed
      val boundsOpt = GraphDynamic.timeBounds dynamic
      fun fmtOpt x = if Real.isFinite x then SOME (fmtReal x) else NONE
      val (startOpt, endOpt) =
        case boundsOpt of
          SOME (tMin, tMax) => (fmtOpt tMin, fmtOpt tMax)
        | NONE => (NONE, NONE)
      val gFull = GraphDynamic.window (Real.negInf, Real.posInf) dynamic
      val evs = GraphDynamic.events dynamic
      fun mkSpell (t0, t1Opt, endOpen) : spell =
        {
          startTime = fmtOpt t0,
          endTime = case t1Opt of SOME t1 => fmtOpt t1 | NONE => NONE,
          timestamp = NONE,
          startOpen = false,
          endOpen = endOpen
        }
      val (nodes, edges) =
        if null evs then
          let
            val doc0 = fromGraph {meta = meta, attributeSets = attributeSets, graph = gFull, hierarchy = NONE}
          in
            (#nodes (#graph doc0), #edges (#graph doc0))
          end
        else
          let
            val openN : real IntMap.map ref = ref IntMap.empty
            val spellsN : (spell list) IntMap.map ref = ref IntMap.empty
            val openE : {src : int, dst : int, data : edge_payload, directed : bool, tStart : real} IntMap.map ref = ref IntMap.empty
            val spellsE : {src : int, dst : int, data : edge_payload, directed : bool, spells : spell list} IntMap.map ref = ref IntMap.empty
            fun addNSpell (id, sp) =
              let val cur = case IntMap.find (!spellsN, id) of SOME xs => xs | NONE => []
              in spellsN := IntMap.insert (!spellsN, id, sp :: cur) end
            fun addESpell (id, src, dst, data, directed, sp) =
              let
                val cur =
                  case IntMap.find (!spellsE, id) of
                    SOME r => #spells r
                  | NONE => []
              in
                spellsE := IntMap.insert (!spellsE, id,
                  {src = src, dst = dst, data = data, directed = directed, spells = sp :: cur})
              end
            val () =
              List.app (fn ev =>
                case ev of
                  GraphDynamic.AddNode {time, id, ...} =>
                    (case IntMap.find (!openN, id) of
                       SOME t0 => if t0 < time then addNSpell (id, mkSpell (t0, SOME time, true)) else ()
                     | NONE => ();
                     openN := IntMap.insert (!openN, id, time))
                | GraphDynamic.DelNode {time, id} =>
                    (case IntMap.find (!openN, id) of
                       SOME t0 =>
                         (openN := IntMap.remove (!openN, id);
                          if t0 < time then addNSpell (id, mkSpell (t0, SOME time, true)) else ())
                     | NONE => ())
                | GraphDynamic.AddEdge {time, id, src, dst, data, directed} =>
                    (case IntMap.find (!openE, id) of
                       SOME prev =>
                         if #tStart prev < time then
                           addESpell (id, #src prev, #dst prev, #data prev, #directed prev,
                                      mkSpell (#tStart prev, SOME time, true))
                         else ()
                     | NONE => ();
                     openE := IntMap.insert (!openE, id, {src = src, dst = dst, data = data, directed = directed, tStart = time}))
                | GraphDynamic.DelEdge {time, id} =>
                    (case IntMap.find (!openE, id) of
                       SOME prev =>
                         (openE := IntMap.remove (!openE, id);
                          if #tStart prev < time then
                            addESpell (id, #src prev, #dst prev, #data prev, #directed prev,
                                       mkSpell (#tStart prev, SOME time, true))
                          else ())
                     | NONE => ())
                | GraphDynamic.SetWeight {time, id, data} =>
                    (case IntMap.find (!openE, id) of
                       SOME prev =>
                         (if #tStart prev < time then
                            addESpell (id, #src prev, #dst prev, #data prev, #directed prev,
                                       mkSpell (#tStart prev, SOME time, true))
                          else ();
                          openE := IntMap.insert (!openE, id,
                            {src = #src prev, dst = #dst prev, data = data, directed = #directed prev, tStart = time}))
                     | NONE => ())) evs
            val () =
              IntMap.appi (fn (id, t0) => addNSpell (id, mkSpell (t0, NONE, false))) (!openN)
            val () =
              IntMap.appi (fn (id, prev) =>
                addESpell (id, #src prev, #dst prev, #data prev, #directed prev,
                           mkSpell (#tStart prev, NONE, false))) (!openE)
            val nodeIdStr : string IntMap.map ref = ref IntMap.empty
            val nodesOut =
              List.rev (Graph.foldNodes (fn (u, nl : node_payload, acc) =>
                let
                  val () = nodeIdStr := IntMap.insert (!nodeIdStr, u, #gexfId nl)
                  val sps = case IntMap.find (!spellsN, u) of SOME xs => List.rev xs | NONE => []
                in
                  GexfNode {
                    id = #gexfId nl,
                    label = #label nl,
                    pid = NONE,
                    parents = [],
                    startTime = NONE,
                    endTime = NONE,
                    timestamp = NONE,
                    spells = sps,
                    attvalues = #attvalues nl,
                    children = [],
                    edges = [],
                    extensions = #extensions nl
                  } :: acc
                end) [] gFull)
            val edgesOut =
              List.rev (IntMap.foldli (fn (_, {src, dst, data, directed, spells}, acc) =>
                case (IntMap.find (!nodeIdStr, src), IntMap.find (!nodeIdStr, dst)) of
                  (SOME sId, SOME dId) =>
                    let
                      val etOpt =
                        case dir of
                          GraphCsr.Mixed => SOME (if directed then Directed else Undirected)
                        | _ => NONE
                    in
                      {
                        id = #gexfId data,
                        source = sId,
                        target = dId,
                        edgeType = etOpt,
                        label = #label data,
                        weight = SOME (#weight data),
                        startTime = NONE,
                        endTime = NONE,
                        timestamp = NONE,
                        spells = List.rev spells,
                        attvalues = #attvalues data,
                        extensions = #extensions data
                      } :: acc
                    end
                | _ => acc) [] (!spellsE))
          in
            (nodesOut, edgesOut)
          end
    in
      {
        version = "1.3",
        meta = meta,
        graph = {
          mode = ModeDynamic,
          defaultEdgeType = defEdgeType,
          timeFormat = TimeDouble,
          timeRepr = ReprInterval,
          startTime = startOpt,
          endTime = endOpt,
          attributeSets = attributeSets,
          nodes = nodes,
          edges = edges
        }
      }
    end
end
