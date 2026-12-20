(* Gephi GEXF 1.2/1.3 reader, writer, dynamic temporal interval extractor,
   compound hierarchy builder, and `viz:*` extension preservation.

   Area: Data formats *)
signature GEXF =
sig
  (* Attribute inside a preserved GEXF-native XML extension element. *)
  type ext_attr = {
    uri : string option,
    prefix : string option,
    localName : string,
    value : string
  }

  (* GEXF-native XML extension node preserving `<viz:*>` and custom foreign elements. *)
  datatype ext_node =
      ExtElem of {
        uri : string option,
        prefix : string option,
        localName : string,
        attrs : ext_attr list,
        children : ext_node list
      }
    | ExtText of string

  (* Record representation of a preserved GEXF-native extension element. *)
  type ext_elem = {
    uri : string option,
    prefix : string option,
    localName : string,
    attrs : ext_attr list,
    children : ext_node list
  }

  (* GEXF `<graph mode="...">` and `<attributes mode="...">` temporal mode. *)
  datatype mode =
      ModeStatic
    | ModeDynamic

  (* GEXF edge directionality. *)
  datatype default_edge_type =
      Directed
    | Undirected
    | Mutual

  (* GEXF `timeformat` coordinate encoding. *)
  datatype time_format =
      TimeInteger
    | TimeDouble
    | TimeFloat
    | TimeDate
    | TimeDateTime

  (* GEXF 1.3 `timerepresentation` mode. *)
  datatype time_repr =
      ReprInterval
    | ReprTimestamp

  (* Target class for a GEXF `<attributes>` block. *)
  datatype attr_class =
      ClassNode
    | ClassEdge

  (* GEXF `<attribute type="...">` scalar type. *)
  datatype attr_type =
      AttrInteger
    | AttrLong
    | AttrDouble
    | AttrFloat
    | AttrBoolean
    | AttrString
    | AttrListString
    | AttrAnyUri

  (* GEXF `<spell>` temporal validity interval or timestamp. *)
  type spell = {
    startTime : string option,
    endTime : string option,
    timestamp : string option,
    startOpen : bool,
    endOpen : bool
  }

  (* GEXF `<attvalue>` entry, optionally scoped to a temporal interval or timestamp. *)
  type att_value = {
    attrFor : string,
    value : string,
    startTime : string option,
    endTime : string option,
    timestamp : string option
  }

  (* GEXF `<attribute>` schema definition. *)
  type attr_def = {
    id : string,
    title : string,
    attrType : attr_type,
    defaultVal : string option,
    options : string option
  }

  (* GEXF `<attributes>` schema group. *)
  type attr_set = {
    attrClass : attr_class,
    mode : mode,
    attrs : attr_def list
  }

  (* GEXF `<meta>` header block. *)
  type meta = {
    creator : string option,
    description : string option,
    keywords : string option,
    lastModifiedDate : string option
  }

  (* GEXF `<edge>` element with optional temporal spells and preserved extensions. *)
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

  (* GEXF `<node>` element supporting nested child `<nodes>`, `<parents>`, spells, and extensions. *)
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

  (* GEXF `<graph>` body. *)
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

  (* Parsed GEXF document. *)
  type document = {
    version : string,
    meta : meta option,
    graph : graph_def
  }

  (* Node payload extracted by `toGraph` and `toDynamic`. *)
  type node_payload = {
    gexfId : string,
    label : string option,
    attvalues : att_value list,
    extensions : ext_elem list
  }

  (* Edge payload extracted by `toGraph` and `toDynamic`. *)
  type edge_payload = {
    gexfId : string option,
    label : string option,
    weight : real,
    attvalues : att_value list,
    extensions : ext_elem list
  }

  (* ---- Decoding & Encoding ---- *)

  (* `decode text` parses a GEXF 1.2/1.3 XML string using `GraphIoLimits.defaultLimits`.

     Raises: `GraphIoError.GraphIoError` on malformed XML/GEXF or resource limit violations.

     Example: `length (#nodes (#graph (decode "<gexf version=\"1.3\"><graph><nodes><node id=\"0\" label=\"a\"/></nodes></graph></gexf>"))) = 1` *)
  val decode : string -> document

  (* `decodeWith lim text` parses a GEXF XML string enforcing `lim`.

     Raises: `GraphIoError.GraphIoError` on malformed XML/GEXF or limit violations. *)
  val decodeWith : GraphIoLimits.limits -> string -> document

  (* `decodeFile lim path` reads and parses a GEXF file from `path` enforcing `lim`.

     Raises: `GraphIoError.GraphIoError` on I/O, syntax, validation, or limit errors. *)
  val decodeFile : GraphIoLimits.limits -> string -> document

  (* `encode doc` serializes `doc` as compact GEXF 1.3 XML. *)
  val encode : document -> string

  (* `encodePretty width doc` serializes `doc` as pretty-printed GEXF 1.3 XML at width `width`. *)
  val encodePretty : int -> document -> string

  (* `encodeFile path doc` atomically writes `encode doc` to `path`.

     Raises: `GraphIoError.GraphIoError` on I/O failure. *)
  val encodeFile : string -> document -> unit

  (* ---- Temporal & Attribute Helpers ---- *)

  (* `parseTime fmt s` converts a GEXF time literal `s` under `fmt` to a monotonic finite real timestamp.

     Raises: `GraphIoError.GraphIoError` with `ValidationError` if `s` is malformed under `fmt`.

     Example: `Real.== (parseTime TimeDouble "12.5", 12.5)` *)
  val parseTime : time_format -> string -> real

  (* `attvaluesAt fmt t vals` returns the `att_value` entries active at instant `t`. *)
  val attvaluesAt : time_format -> real -> att_value list -> att_value list

  (* ---- Graph & Dynamic Conversion ---- *)

  (* `toGraph doc` extracts the static topology, hierarchy, and node-id mapping from `doc`.

     Raises: `GraphIoError.GraphIoError` on missing node references, duplicate ids, or limit overflow. *)
  val toGraph : document -> {
    graph : (node_payload, edge_payload) Graph.t,
    hierarchy : GraphHierarchy.t,
    nodeIds : (string * Graph.node_id) list
  }

  (* `toGraphWithLimits lim doc` extracts the static topology and hierarchy enforcing `lim`.

     Raises: `GraphIoError.GraphIoError` on invalid references or limit overflow. *)
  val toGraphWithLimits : GraphIoLimits.limits -> document -> {
    graph : (node_payload, edge_payload) Graph.t,
    hierarchy : GraphHierarchy.t,
    nodeIds : (string * Graph.node_id) list
  }

  (* `toDynamic doc` converts a GEXF document (spells, timestamps, and dynamic attributes) into `GraphDynamic.t`.

     Raises: `GraphIoError.GraphIoError` on malformed time literals, missing endpoints, or limit overflow. *)
  val toDynamic : document -> (node_payload, edge_payload) GraphDynamic.t

  (* `toDynamicWithLimits lim doc` converts `doc` into `GraphDynamic.t` enforcing `lim`.

     Raises: `GraphIoError.GraphIoError` on malformed time literals, missing endpoints, or limit overflow. *)
  val toDynamicWithLimits : GraphIoLimits.limits -> document -> (node_payload, edge_payload) GraphDynamic.t

  (* `fromGraph spec` constructs a static GEXF 1.3 `document` from a `Graph.t` and optional `GraphHierarchy.t`. *)
  val fromGraph : {
    meta : meta option,
    attributeSets : attr_set list,
    graph : (node_payload, edge_payload) Graph.t,
    hierarchy : GraphHierarchy.t option
  } -> document

  (* `fromDynamic spec` constructs a dynamic GEXF 1.3 `document` from a `GraphDynamic.t`. *)
  val fromDynamic : {
    meta : meta option,
    attributeSets : attr_set list,
    dynamic : (node_payload, edge_payload) GraphDynamic.t
  } -> document
end
