(* W3C GraphML 1.0/1.1 reader, writer, typed key resolver, compound hierarchy
   extractor, and lossless extension preservation (e.g. yFiles).

   Implements: GRAPH_ML *)
structure GraphMl :> GRAPH_ML =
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

  datatype key_domain =
      ForAll
    | ForGraphMl
    | ForGraph
    | ForNode
    | ForEdge
    | ForHyperedge
    | ForPort
    | ForEndpoint

  datatype attr_type =
      AttrBoolean
    | AttrInt
    | AttrLong
    | AttrFloat
    | AttrDouble
    | AttrString

  datatype data_value =
      DataText of string
    | DataXml of ext_node list

  type key_def = {
    id : string,
    domain : key_domain,
    attrName : string,
    attrType : attr_type,
    defaultVal : data_value option,
    yfilesType : string option
  }

  type data_entry = {
    key : string,
    value : data_value
  }

  type port_def = {
    name : string,
    desc : string option,
    data : data_entry list
  }

  type endpoint_def = {
    id : string option,
    node : string,
    port : string option,
    epType : string option,
    desc : string option
  }

  datatype edge_dir =
      DefaultDir
    | Directed
    | Undirected

  type edge_def = {
    id : string option,
    source : string,
    target : string,
    sourcePort : string option,
    targetPort : string option,
    directed : bool option,
    desc : string option,
    data : data_entry list
  }

  type hyperedge_def = {
    id : string option,
    desc : string option,
    endpoints : endpoint_def list,
    data : data_entry list
  }

  datatype graph_def = GraphDef of {
    id : string option,
    edgeDefault : edge_dir,
    desc : string option,
    data : data_entry list,
    nodes : node_def list,
    edges : edge_def list,
    hyperedges : hyperedge_def list
  }
  and node_def = NodeDef of {
    id : string,
    desc : string option,
    data : data_entry list,
    ports : port_def list,
    subgraph : graph_def option
  }

  type document = {
    keys : key_def list,
    data : data_entry list,
    desc : string option,
    graphs : graph_def list
  }

  type node_payload = {
    mlId : string,
    desc : string option,
    data : data_entry list,
    ports : port_def list
  }

  type edge_payload = {
    mlId : string option,
    desc : string option,
    srcPort : string option,
    dstPort : string option,
    data : data_entry list
  }

  type hyperedge_payload = {
    mlId : string option,
    desc : string option,
    endpoints : endpoint_def list,
    data : data_entry list
  }

  val graphmlNs = "http://graphml.graphdrawing.org/xmlns"

  fun failSyn msg = GraphIoError.fail (GraphIoError.SyntaxError, "GraphML", msg)
  fun failVal msg = GraphIoError.fail (GraphIoError.ValidationError, "GraphML", msg)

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
            format = "GraphML",
            message = XmlPos.formatError err,
            pos = SOME (#startPos (#span err))
          }
        end
    | mapXmlExn (IO.Io {name, ...}) =
        GraphIoError.fail (GraphIoError.IoError, "GraphML", "I/O error on " ^ name)
    | mapXmlExn ex = raise ex

  fun localOf (e : Xml.element) = #localName (#name e)

  fun isGraphmlElem (e : Xml.element, expected : string) =
    localOf e = expected andalso
    (case #uri (#name e) of
       NONE => true
     | SOME u => u = graphmlNs orelse u = "")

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

  fun parseDomain (SOME "all") = ForAll
    | parseDomain (SOME "graphml") = ForGraphMl
    | parseDomain (SOME "graph") = ForGraph
    | parseDomain (SOME "node") = ForNode
    | parseDomain (SOME "edge") = ForEdge
    | parseDomain (SOME "hyperedge") = ForHyperedge
    | parseDomain (SOME "port") = ForPort
    | parseDomain (SOME "endpoint") = ForEndpoint
    | parseDomain NONE = ForAll
    | parseDomain (SOME s) = failVal ("unknown GraphML key 'for' domain: " ^ s)

  fun domainToString ForAll = "all"
    | domainToString ForGraphMl = "graphml"
    | domainToString ForGraph = "graph"
    | domainToString ForNode = "node"
    | domainToString ForEdge = "edge"
    | domainToString ForHyperedge = "hyperedge"
    | domainToString ForPort = "port"
    | domainToString ForEndpoint = "endpoint"

  fun parseAttrType (SOME "boolean") = AttrBoolean
    | parseAttrType (SOME "int") = AttrInt
    | parseAttrType (SOME "long") = AttrLong
    | parseAttrType (SOME "float") = AttrFloat
    | parseAttrType (SOME "double") = AttrDouble
    | parseAttrType (SOME "string") = AttrString
    | parseAttrType NONE = AttrString
    | parseAttrType (SOME s) = failVal ("unknown GraphML key attr.type: " ^ s)

  fun attrTypeToString AttrBoolean = "boolean"
    | attrTypeToString AttrInt = "int"
    | attrTypeToString AttrLong = "long"
    | attrTypeToString AttrFloat = "float"
    | attrTypeToString AttrDouble = "double"
    | attrTypeToString AttrString = "string"

  fun parseEdgeDir (SOME "directed") = Directed
    | parseEdgeDir (SOME "undirected") = Undirected
    | parseEdgeDir NONE = DefaultDir
    | parseEdgeDir (SOME s) = failVal ("invalid edgedefault value: " ^ s)

  fun parseBoolOpt (SOME "true") = SOME true
    | parseBoolOpt (SOME "false") = SOME false
    | parseBoolOpt (SOME "1") = SOME true
    | parseBoolOpt (SOME "0") = SOME false
    | parseBoolOpt NONE = NONE
    | parseBoolOpt (SOME s) = failVal ("invalid boolean attribute: " ^ s)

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
      fun cvtNode (Xml.Text t) = SOME (ExtText t)
        | cvtNode (Xml.Element el) =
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
        | cvtNode (Xml.Comment _) = NONE
        | cvtNode (Xml.PI _) = NONE
        | cvtNode (Xml.UnexpandedEntity s) = SOME (ExtText ("&" ^ s ^ ";"))
    in
      List.mapPartial cvtNode nodes
    end

  fun parseDataValue (lim : GraphIoLimits.limits, depth : int, el : Xml.element) : data_value =
    let
      val children = #children el
      val hasElem = List.exists (fn Xml.Element _ => true | _ => false) children
    in
      if hasElem then DataXml (xmlNodesToExt (lim, depth + 1, children))
      else DataText (Xml.textContent el)
    end

  fun parseKey (lim : GraphIoLimits.limits, el : Xml.element) : key_def =
    let
      val id = reqAttr (el, "key", "id")
      val domain = parseDomain (getAttr (el, "for"))
      val attrName = case getAttr (el, "attr.name") of SOME s => s | NONE => id
      val attrType = parseAttrType (getAttr (el, "attr.type"))
      val yfilesType = getAttr (el, "yfiles.type")
      val defVal =
        case List.find (fn Xml.Element c => isGraphmlElem (c, "default") | _ => false) (#children el) of
          SOME (Xml.Element dEl) => SOME (parseDataValue (lim, 2, dEl))
        | _ => NONE
    in
      {
        id = id,
        domain = domain,
        attrName = attrName,
        attrType = attrType,
        defaultVal = defVal,
        yfilesType = yfilesType
      }
    end

  fun parseDataElem (lim : GraphIoLimits.limits, depth : int, el : Xml.element) : data_entry =
    let val k = reqAttr (el, "data", "key")
    in {key = k, value = parseDataValue (lim, depth, el)} end

  fun parsePort (lim : GraphIoLimits.limits, depth : int, el : Xml.element, attrCount : int ref) : port_def =
    let
      val name = reqAttr (el, "port", "name")
      val descRef = ref NONE
      val dataAcc = ref ([] : data_entry list)
      fun step (Xml.Element ch) =
            if isGraphmlElem (ch, "desc") then descRef := SOME (Xml.textContent ch)
            else if isGraphmlElem (ch, "data") then
              (attrCount := !attrCount + 1;
               GraphIoLimits.checkAttrs (lim, !attrCount);
               dataAcc := parseDataElem (lim, depth + 1, ch) :: !dataAcc)
            else ()
        | step _ = ()
    in
      List.app step (#children el);
      {name = name, desc = !descRef, data = List.rev (!dataAcc)}
    end

  fun parseEndpoint (el : Xml.element) : endpoint_def =
    let
      val id = getAttr (el, "id")
      val node = reqAttr (el, "endpoint", "node")
      val port = getAttr (el, "port")
      val epType = getAttr (el, "type")
      val desc =
        case List.find (fn Xml.Element c => isGraphmlElem (c, "desc") | _ => false) (#children el) of
          SOME (Xml.Element dEl) => SOME (Xml.textContent dEl)
        | _ => NONE
    in
      {id = id, node = node, port = port, epType = epType, desc = desc}
    end

  fun parseEdge (lim : GraphIoLimits.limits, depth : int, el : Xml.element, edgeCount : int ref, attrCount : int ref) : edge_def =
    let
      val () = (edgeCount := !edgeCount + 1; GraphIoLimits.checkEdges (lim, !edgeCount))
      val id = getAttr (el, "id")
      val source = reqAttr (el, "edge", "source")
      val target = reqAttr (el, "edge", "target")
      val sourcePort = getAttr (el, "sourceport")
      val targetPort = getAttr (el, "targetport")
      val directed = parseBoolOpt (getAttr (el, "directed"))
      val descRef = ref NONE
      val dataAcc = ref ([] : data_entry list)
      fun step (Xml.Element ch) =
            if isGraphmlElem (ch, "desc") then descRef := SOME (Xml.textContent ch)
            else if isGraphmlElem (ch, "data") then
              (attrCount := !attrCount + 1;
               GraphIoLimits.checkAttrs (lim, !attrCount);
               dataAcc := parseDataElem (lim, depth + 1, ch) :: !dataAcc)
            else ()
        | step _ = ()
    in
      List.app step (#children el);
      {
        id = id,
        source = source,
        target = target,
        sourcePort = sourcePort,
        targetPort = targetPort,
        directed = directed,
        desc = !descRef,
        data = List.rev (!dataAcc)
      }
    end

  fun parseHyperedge (lim : GraphIoLimits.limits, depth : int, el : Xml.element, edgeCount : int ref, attrCount : int ref) : hyperedge_def =
    let
      val () = (edgeCount := !edgeCount + 1; GraphIoLimits.checkEdges (lim, !edgeCount))
      val id = getAttr (el, "id")
      val descRef = ref NONE
      val epAcc = ref ([] : endpoint_def list)
      val dataAcc = ref ([] : data_entry list)
      fun step (Xml.Element ch) =
            if isGraphmlElem (ch, "desc") then descRef := SOME (Xml.textContent ch)
            else if isGraphmlElem (ch, "endpoint") then epAcc := parseEndpoint ch :: !epAcc
            else if isGraphmlElem (ch, "data") then
              (attrCount := !attrCount + 1;
               GraphIoLimits.checkAttrs (lim, !attrCount);
               dataAcc := parseDataElem (lim, depth + 1, ch) :: !dataAcc)
            else ()
        | step _ = ()
    in
      List.app step (#children el);
      {
        id = id,
        desc = !descRef,
        endpoints = List.rev (!epAcc),
        data = List.rev (!dataAcc)
      }
    end

  fun parseGraph (lim : GraphIoLimits.limits, depth : int, el : Xml.element,
                  nodeCount : int ref, edgeCount : int ref, attrCount : int ref) : graph_def =
    let
      val () = GraphIoLimits.checkDepth (lim, depth)
      val id = getAttr (el, "id")
      val edgeDefault = parseEdgeDir (getAttr (el, "edgedefault"))
      val descRef = ref NONE
      val dataAcc = ref ([] : data_entry list)
      val nodesAcc = ref ([] : node_def list)
      val edgesAcc = ref ([] : edge_def list)
      val hyperAcc = ref ([] : hyperedge_def list)
      fun step (Xml.Element ch) =
            if isGraphmlElem (ch, "desc") then descRef := SOME (Xml.textContent ch)
            else if isGraphmlElem (ch, "data") then
              (attrCount := !attrCount + 1;
               GraphIoLimits.checkAttrs (lim, !attrCount);
               dataAcc := parseDataElem (lim, depth + 1, ch) :: !dataAcc)
            else if isGraphmlElem (ch, "node") then
              nodesAcc := parseNode (lim, depth + 1, ch, nodeCount, edgeCount, attrCount) :: !nodesAcc
            else if isGraphmlElem (ch, "edge") then
              edgesAcc := parseEdge (lim, depth + 1, ch, edgeCount, attrCount) :: !edgesAcc
            else if isGraphmlElem (ch, "hyperedge") then
              hyperAcc := parseHyperedge (lim, depth + 1, ch, edgeCount, attrCount) :: !hyperAcc
            else ()
        | step _ = ()
    in
      List.app step (#children el);
      GraphDef {
        id = id,
        edgeDefault = edgeDefault,
        desc = !descRef,
        data = List.rev (!dataAcc),
        nodes = List.rev (!nodesAcc),
        edges = List.rev (!edgesAcc),
        hyperedges = List.rev (!hyperAcc)
      }
    end
  and parseNode (lim : GraphIoLimits.limits, depth : int, el : Xml.element,
                 nodeCount : int ref, edgeCount : int ref, attrCount : int ref) : node_def =
    let
      val () = GraphIoLimits.checkDepth (lim, depth)
      val () = (nodeCount := !nodeCount + 1; GraphIoLimits.checkNodes (lim, !nodeCount))
      val id = reqAttr (el, "node", "id")
      val descRef = ref NONE
      val dataAcc = ref ([] : data_entry list)
      val portsAcc = ref ([] : port_def list)
      val subRef = ref (NONE : graph_def option)
      fun step (Xml.Element ch) =
            if isGraphmlElem (ch, "desc") then descRef := SOME (Xml.textContent ch)
            else if isGraphmlElem (ch, "data") then
              (attrCount := !attrCount + 1;
               GraphIoLimits.checkAttrs (lim, !attrCount);
               dataAcc := parseDataElem (lim, depth + 1, ch) :: !dataAcc)
            else if isGraphmlElem (ch, "port") then
              portsAcc := parsePort (lim, depth + 1, ch, attrCount) :: !portsAcc
            else if isGraphmlElem (ch, "graph") then
              (case !subRef of
                 NONE => subRef := SOME (parseGraph (lim, depth + 1, ch, nodeCount, edgeCount, attrCount))
               | SOME _ => failSyn ("node '" ^ id ^ "' has multiple nested <graph> elements"))
            else ()
        | step _ = ()
    in
      List.app step (#children el);
      NodeDef {
        id = id,
        desc = !descRef,
        data = List.rev (!dataAcc),
        ports = List.rev (!portsAcc),
        subgraph = !subRef
      }
    end

  fun fromXmlDoc (lim : GraphIoLimits.limits, doc : Xml.document) : document =
    let
      val root = #root doc
      val () =
        if isGraphmlElem (root, "graphml") then ()
        else failSyn ("expected root element <graphml>, got <" ^ localOf root ^ ">")
      val nodeCount = ref 0
      val edgeCount = ref 0
      val attrCount = ref 0
      val keysAcc = ref ([] : key_def list)
      val dataAcc = ref ([] : data_entry list)
      val descRef = ref NONE
      val graphsAcc = ref ([] : graph_def list)
      fun step (Xml.Element ch) =
            if isGraphmlElem (ch, "key") then
              (attrCount := !attrCount + 1;
               GraphIoLimits.checkAttrs (lim, !attrCount);
               keysAcc := parseKey (lim, ch) :: !keysAcc)
            else if isGraphmlElem (ch, "data") then
              (attrCount := !attrCount + 1;
               GraphIoLimits.checkAttrs (lim, !attrCount);
               dataAcc := parseDataElem (lim, 1, ch) :: !dataAcc)
            else if isGraphmlElem (ch, "desc") then
              descRef := SOME (Xml.textContent ch)
            else if isGraphmlElem (ch, "graph") then
              graphsAcc := parseGraph (lim, 1, ch, nodeCount, edgeCount, attrCount) :: !graphsAcc
            else ()
        | step _ = ()
    in
      List.app step (#children root);
      {
        keys = List.rev (!keysAcc),
        data = List.rev (!dataAcc),
        desc = !descRef,
        graphs = List.rev (!graphsAcc)
      }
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
              val xmlEl =
                XmlBuild.elQ q (List.rev nsList1 @ List.rev attrList)
                  (extNodesToXmlWithNs (scope2, children))
            in
              XmlBuild.node xmlEl
            end
    in
      map cvt nodes
    end

  fun extNodesToXml (nodes : ext_node list) : Xml.node list =
    extNodesToXmlWithNs ([(NONE, graphmlNs)], nodes)

  fun dataValueToXml (DataText s) = [XmlBuild.txt s]
    | dataValueToXml (DataXml ns) = extNodesToXml ns

  fun optAttr (k, NONE) = []
    | optAttr (k, SOME v) = [XmlBuild.attr (k, v)]

  fun encodeData ({key, value} : data_entry) : Xml.node =
    XmlBuild.node (XmlBuild.el "data" [XmlBuild.attr ("key", key)] (dataValueToXml value))

  fun encodeDesc NONE = []
    | encodeDesc (SOME s) = [XmlBuild.node (XmlBuild.el "desc" [] [XmlBuild.txt s])]

  fun encodeKey (k : key_def) : Xml.node =
    let
      val attrs =
        [XmlBuild.attr ("id", #id k),
         XmlBuild.attr ("for", domainToString (#domain k)),
         XmlBuild.attr ("attr.name", #attrName k),
         XmlBuild.attr ("attr.type", attrTypeToString (#attrType k))]
        @ optAttr ("yfiles.type", #yfilesType k)
      val children =
        case #defaultVal k of
          NONE => []
        | SOME dv => [XmlBuild.node (XmlBuild.el "default" [] (dataValueToXml dv))]
    in
      XmlBuild.node (XmlBuild.el "key" attrs children)
    end

  fun encodePort (p : port_def) : Xml.node =
    XmlBuild.node (XmlBuild.el "port" [XmlBuild.attr ("name", #name p)]
      (encodeDesc (#desc p) @ map encodeData (#data p)))

  fun encodeEndpoint (ep : endpoint_def) : Xml.node =
    let
      val attrs =
        optAttr ("id", #id ep)
        @ [XmlBuild.attr ("node", #node ep)]
        @ optAttr ("port", #port ep)
        @ optAttr ("type", #epType ep)
    in
      XmlBuild.node (XmlBuild.el "endpoint" attrs (encodeDesc (#desc ep)))
    end

  fun encodeEdge (e : edge_def) : Xml.node =
    let
      val dirAttr =
        case #directed e of
          NONE => []
        | SOME true => [XmlBuild.attr ("directed", "true")]
        | SOME false => [XmlBuild.attr ("directed", "false")]
      val attrs =
        optAttr ("id", #id e)
        @ [XmlBuild.attr ("source", #source e), XmlBuild.attr ("target", #target e)]
        @ optAttr ("sourceport", #sourcePort e)
        @ optAttr ("targetport", #targetPort e)
        @ dirAttr
    in
      XmlBuild.node (XmlBuild.el "edge" attrs (encodeDesc (#desc e) @ map encodeData (#data e)))
    end

  fun encodeHyperedge (he : hyperedge_def) : Xml.node =
    let
      val attrs = optAttr ("id", #id he)
      val children = encodeDesc (#desc he) @ map encodeEndpoint (#endpoints he) @ map encodeData (#data he)
    in
      XmlBuild.node (XmlBuild.el "hyperedge" attrs children)
    end

  fun encodeGraph (GraphDef g) : Xml.node =
    let
      val dirStr =
        case #edgeDefault g of
          Directed => "directed"
        | Undirected => "undirected"
        | DefaultDir => "directed"
      val attrs = optAttr ("id", #id g) @ [XmlBuild.attr ("edgedefault", dirStr)]
      val children =
        encodeDesc (#desc g)
        @ map encodeData (#data g)
        @ map encodeNode (#nodes g)
        @ map encodeEdge (#edges g)
        @ map encodeHyperedge (#hyperedges g)
    in
      XmlBuild.node (XmlBuild.el "graph" attrs children)
    end
  and encodeNode (NodeDef n) : Xml.node =
    let
      val attrs = [XmlBuild.attr ("id", #id n)]
      val sub = case #subgraph n of NONE => [] | SOME sg => [encodeGraph sg]
      val children =
        encodeDesc (#desc n)
        @ map encodeData (#data n)
        @ map encodePort (#ports n)
        @ sub
    in
      XmlBuild.node (XmlBuild.el "node" attrs children)
    end

  fun toXmlDoc (doc : document) : Xml.document =
    let
      val rootChildren =
        encodeDesc (#desc doc)
        @ map encodeKey (#keys doc)
        @ map encodeData (#data doc)
        @ map encodeGraph (#graphs doc)
      val rootEl = XmlBuild.el "graphml" [XmlBuild.xmlns graphmlNs] rootChildren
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
      GraphIoError.fail (GraphIoError.IoError, "GraphML", "failed to write " ^ name)

  (* ---- Key Resolution ---- *)

  fun resolveData (keys : key_def list) (entries : data_entry list) (keyId : string) : data_value option =
    case List.find (fn e => #key e = keyId) entries of
      SOME e => SOME (#value e)
    | NONE =>
        (case List.find (fn (k : key_def) => #id k = keyId) keys of
           SOME k => #defaultVal k
         | NONE => NONE)

  fun getString keys entries keyId =
    case resolveData keys entries keyId of
      SOME (DataText s) => SOME s
    | _ => NONE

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

  fun getInt keys entries keyId =
    case getString keys entries keyId of
      SOME raw =>
        let val s = trimWS raw
        in
          if not (isStrictIntLexeme s) then NONE
          else
            let
              val sml =
                if String.sub (s, 0) = #"+" then String.extract (s, 1, NONE)
                else if String.sub (s, 0) = #"-" then "~" ^ String.extract (s, 1, NONE)
                else s
            in
              (case IntInf.fromString sml of
                 SOME v => (SOME (IntInf.toInt v) handle Overflow => NONE)
               | NONE => NONE)
            end
        end
    | NONE => NONE

  fun getReal keys entries keyId =
    case getString keys entries keyId of
      SOME raw =>
        let val s = trimWS raw
        in
          if not (isStrictRealLexeme s) then NONE
          else
            (case Real.fromString (normRealForSml s) of
               SOME x => if Real.isFinite x then SOME x else NONE
             | NONE => NONE)
        end
    | NONE => NONE

  fun getBool keys entries keyId =
    case getString keys entries keyId of
      SOME raw =>
        let val low = String.map Char.toLower (trimWS raw)
        in
          if low = "true" orelse low = "1" then SOME true
          else if low = "false" orelse low = "0" then SOME false
          else NONE
        end
    | NONE => NONE

  (* ---- Graph Conversion ---- *)

  fun toGraphWithLimits (lim : GraphIoLimits.limits) (doc : document) =
    let
      val () = GraphIoLimits.validate lim
      val nodeMap : (int * int) StringTable.table = StringTable.new 64
      val nodesAcc = DynArray.new (32, {mlId = "", desc = NONE, data = [], ports = []} : node_payload)
      val nodeClusterAcc = DynArray.new (32, 0)
      val clusterParents = DynArray.new (8, NONE : int option)
      val clusterIds = DynArray.new (8, NONE : string option)
      val rootCluster = 0
      val () = DynArray.push (clusterParents, NONE)
      val () = DynArray.push (clusterIds, case #graphs doc of (GraphDef g) :: _ => #id g | [] => NONE)

      val rawEdgesAcc = DynArray.new (32, ({id = NONE, source = "", target = "", sourcePort = NONE, targetPort = NONE, directed = NONE, desc = NONE, data = []} : edge_def, true))
      val hyperAcc = DynArray.new (8, {id = NONE, desc = NONE, endpoints = [], data = []} : hyperedge_def)
      val seenDir = ref false
      val seenUndir = ref false
      val seenDefaultDir = ref false
      val seenDefaultUndir = ref false

      fun collectGraph (depth : int, parentCluster : int, GraphDef g) =
        let
          val () = GraphIoLimits.checkDepth (lim, depth)
          val defDir =
            case #edgeDefault g of
              Undirected => (seenDefaultUndir := true; false)
            | Directed => (seenDefaultDir := true; true)
            | DefaultDir => (seenDefaultDir := true; true)
          fun collectNode (NodeDef n) =
            let
              val mlId = #id n
              val () =
                case StringTable.find (nodeMap, mlId) of
                  SOME _ => failVal ("duplicate node id: " ^ mlId)
                | NONE => ()
              val nid = DynArray.length nodesAcc
              val () = GraphIoLimits.checkNodes (lim, nid + 1)
              val () = StringTable.insert (nodeMap, mlId, (nid, parentCluster))
              val payload : node_payload = {
                mlId = mlId,
                desc = #desc n,
                data = #data n,
                ports = #ports n
              }
              val () = DynArray.push (nodesAcc, payload)
              val () = DynArray.push (nodeClusterAcc, parentCluster)
            in
              case #subgraph n of
                NONE => ()
              | SOME (GraphDef sg) =>
                  let
                    val cid = DynArray.length clusterParents
                    val () = DynArray.push (clusterParents, SOME parentCluster)
                    val () = DynArray.push (clusterIds, SOME mlId)
                  in
                    collectGraph (depth + 1, cid, GraphDef sg)
                  end
            end
          val () = List.app collectNode (#nodes g)
          val () = List.app (fn he => DynArray.push (hyperAcc, he)) (#hyperedges g)
          val () =
            List.app (fn (e : edge_def) =>
              (GraphIoLimits.checkEdges (lim, DynArray.length rawEdgesAcc + 1);
               DynArray.push (rawEdgesAcc, (e, defDir)))) (#edges g)
        in
          ()
        end

      val () =
        case #graphs doc of
          [] => ()
        | [g0] => collectGraph (1, rootCluster, g0)
        | gs =>
            List.app (fn (GraphDef g) =>
              let
                val cid = DynArray.length clusterParents
                val () = DynArray.push (clusterParents, SOME rootCluster)
                val () = DynArray.push (clusterIds, #id g)
              in
                collectGraph (2, cid, GraphDef g)
              end) gs

      (* Pass 2: resolve edge endpoints after all nodes across all nested/sibling graphs are registered. *)
      val edgesAcc = DynArray.new (32, (0, 0, true, {mlId = NONE, desc = NONE, srcPort = NONE, dstPort = NONE, data = []} : edge_payload))
      val () =
        DynArray.app (fn (e : edge_def, defDir : bool) =>
          let
            val dir = case #directed e of SOME d => d | NONE => defDir
          in
            if dir then seenDir := true else seenUndir := true;
            case (StringTable.find (nodeMap, #source e), StringTable.find (nodeMap, #target e)) of
              (SOME (u, _), SOME (v, _)) =>
                let
                  val payload : edge_payload = {
                    mlId = #id e,
                    desc = #desc e,
                    srcPort = #sourcePort e,
                    dstPort = #targetPort e,
                    data = #data e
                  }
                in
                  DynArray.push (edgesAcc, (u, v, dir, payload))
                end
            | (NONE, _) => failVal ("edge references unknown source node: " ^ #source e)
            | (_, NONE) => failVal ("edge references unknown target node: " ^ #target e)
          end) rawEdgesAcc

      val dirMode =
        if !seenDir andalso !seenUndir then GraphCsr.Mixed
        else if !seenUndir then GraphCsr.Undirected
        else if !seenDir then GraphCsr.Directed
        else if !seenDefaultUndir andalso not (!seenDefaultDir) then GraphCsr.Undirected
        else GraphCsr.Directed

      val gLim = GraphIoLimits.toGraphLimits lim
      val nList = DynArray.toList nodesAcc
      val graph =
        if dirMode = GraphCsr.Mixed then
          let
            val b = GraphBuilder.newWithLimits gLim GraphCsr.Mixed
            val () = List.app (fn nl => ignore (GraphBuilder.addNode (b, nl))) nList
            val () =
              DynArray.app (fn (u, v, d, ed) =>
                ignore (if d then GraphBuilder.addDirectedEdge (b, {src = u, dst = v, data = ed})
                        else GraphBuilder.addUndirectedEdge (b, {src = u, dst = v, data = ed}))) edgesAcc
          in
            GraphBuilder.freeze b
          end
        else
          let
            val eList = DynArray.foldr (fn ((u, v, _, ed), acc) => (u, v, ed) :: acc) [] edgesAcc
          in
            Graph.fromEdgesWithLimits gLim dirMode {nodes = nList, edges = eList}
          end

      val hierarchy =
        if DynArray.length nodesAcc = 0 andalso DynArray.length clusterParents <= 1 then
          GraphHierarchy.empty ()
        else
          GraphHierarchy.fromParentArray {
            clusterCount = DynArray.length clusterParents,
            clusterParents = DynArray.toVector clusterParents,
            nodeClusters = DynArray.toVector nodeClusterAcc
          }

      val cMap =
        List.tabulate (DynArray.length clusterIds, fn c => (c, DynArray.sub (clusterIds, c)))
    in
      {
        graph = graph,
        hierarchy = hierarchy,
        clusterMap = cMap,
        hyperedges = DynArray.toList hyperAcc,
        keys = #keys doc
      }
    end

  fun toGraph doc = toGraphWithLimits GraphIoLimits.defaultLimits doc

  fun toHypergraph (doc : document) : (node_payload, hyperedge_payload) GraphHyper.t =
    let
      val {graph, hyperedges, ...} = toGraph doc
      val nodeIndex : int StringTable.table = StringTable.new 64
      val nodesList =
        Graph.foldNodes (fn (u, lbl : node_payload, acc) =>
          (StringTable.insert (nodeIndex, #mlId lbl, u); lbl :: acc)) [] graph
      val hDir =
        if Graph.direction graph = GraphCsr.Undirected then GraphHyper.Undirected
        else GraphHyper.Directed
      fun lookupNode s =
        case StringTable.find (nodeIndex, s) of
          SOME u => u
        | NONE => failVal ("hyperedge endpoint references unknown node: " ^ s)
      val heSpecs =
        map (fn (he : hyperedge_def) =>
          let
            fun splitEp ([], srcs, dsts) = (List.rev srcs, List.rev dsts)
              | splitEp ((ep : endpoint_def) :: rest, srcs, dsts) =
                  let val uid = lookupNode (#node ep)
                  in
                    case #epType ep of
                      SOME "out" => splitEp (rest, srcs, uid :: dsts)
                    | SOME "in" => splitEp (rest, uid :: srcs, dsts)
                    | _ =>
                        if hDir = GraphHyper.Undirected then splitEp (rest, uid :: srcs, dsts)
                        else splitEp (rest, uid :: srcs, uid :: dsts)
                  end
            val (srcs, dsts) = splitEp (#endpoints he, [], [])
            val payload : hyperedge_payload = {
              mlId = #id he,
              desc = #desc he,
              endpoints = #endpoints he,
              data = #data he
            }
          in
            {sources = srcs, targets = dsts, data = payload}
          end) hyperedges
    in
      GraphHyper.fromHyperedges hDir {nodes = List.rev nodesList, hyperedges = heSpecs}
    end

  fun fromGraph {id, keys, graph, hierarchy} : document =
    let
      val edgeDefault =
        case Graph.direction graph of
          GraphCsr.Undirected => Undirected
        | _ => Directed
      val edgesOut =
        Graph.foldEdges (fn (_, info, acc) =>
          let
            val srcLbl = Graph.nodeLabel (graph, #src info)
            val dstLbl = Graph.nodeLabel (graph, #dst info)
            val d = #data info
            val dirOpt =
              case Graph.direction graph of
                GraphCsr.Mixed => SOME (#directed info)
              | _ => NONE
          in
            {
              id = #mlId d,
              source = #mlId srcLbl,
              target = #mlId dstLbl,
              sourcePort = #srcPort d,
              targetPort = #dstPort d,
              directed = dirOpt,
              desc = #desc d,
              data = #data d
            } :: acc
          end) [] graph
      fun mkLeafNode (u : Graph.node_id) : node_def =
        let val nl = Graph.nodeLabel (graph, u)
        in
          NodeDef {
            id = #mlId nl,
            desc = #desc nl,
            data = #data nl,
            ports = #ports nl,
            subgraph = NONE
          }
        end
      val rootGraph =
        case hierarchy of
          NONE =>
            GraphDef {
              id = id,
              edgeDefault = edgeDefault,
              desc = NONE,
              data = [],
              nodes = List.rev (Graph.foldNodes (fn (u, _, acc) => mkLeafNode u :: acc) [] graph),
              edges = List.rev edgesOut,
              hyperedges = []
            }
        | SOME h =>
            if GraphHierarchy.clusterCount h <= 1 then
              GraphDef {
                id = id,
                edgeDefault = edgeDefault,
                desc = NONE,
                data = [],
                nodes = List.rev (Graph.foldNodes (fn (u, _, acc) => mkLeafNode u :: acc) [] graph),
                edges = List.rev edgesOut,
                hyperedges = []
              }
            else
              let
                val usedIds : unit StringTable.table = StringTable.new 64
                val () =
                  Graph.foldNodes (fn (_, nl : node_payload, ()) =>
                    StringTable.insert (usedIds, #mlId nl, ())) () graph
                fun freshClusterId (ch : int) : string =
                  let
                    val base = "cluster_" ^ Int.toString ch
                    fun pick k =
                      let val cand = if k = 0 then base else base ^ "_" ^ Int.toString k
                      in
                        case StringTable.find (usedIds, cand) of
                          NONE => (StringTable.insert (usedIds, cand, ()); cand)
                        | SOME () => pick (k + 1)
                      end
                  in
                    pick 0
                  end
                fun buildCluster (c : GraphHierarchy.cluster_id) : node_def list =
                  let
                    val direct =
                      List.mapPartial (fn u =>
                        if Graph.hasNode (graph, u) then SOME (mkLeafNode u) else NONE)
                        (GraphHierarchy.directNodes (h, c))
                    val subClusters =
                      map (fn ch =>
                        let
                          val cidStr = freshClusterId ch
                          val sg = GraphDef {
                            id = SOME cidStr,
                            edgeDefault = edgeDefault,
                            desc = NONE,
                            data = [],
                            nodes = buildCluster ch,
                            edges = [],
                            hyperedges = []
                          }
                        in
                          NodeDef {
                            id = cidStr,
                            desc = NONE,
                            data = [],
                            ports = [],
                            subgraph = SOME sg
                          }
                        end) (GraphHierarchy.children (h, c))
                  in
                    direct @ subClusters
                  end
                val r = GraphHierarchy.root h
              in
                GraphDef {
                  id = id,
                  edgeDefault = edgeDefault,
                  desc = NONE,
                  data = [],
                  nodes = buildCluster r,
                  edges = List.rev edgesOut,
                  hyperedges = []
                }
              end
    in
      {keys = keys, data = [], desc = NONE, graphs = [rootGraph]}
    end
end
