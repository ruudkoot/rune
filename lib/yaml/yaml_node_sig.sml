(* Cycle-safe YAML 1.2.2 Representation Graph preserving tags, anchors,
   explicit aliases, presentation styles, directives, and source spans.

   All types in `YAML_NODE` admit SML '97 polymorphic equality (`=`). Because
   aliases remain explicit `Alias` nodes, cyclic YAML graphs (`&a [*a]`) and
   alias-heavy documents are represented in O(input size) memory without
   exponential expansion.

   Area: Data formats *)
signature YAML_NODE =
sig
  (* A YAML scalar node with full presentation metadata and source span. *)
  type scalar_data = {
    anchor : string option,
    tag : string option,
    value : string,
    style : YamlSchema.scalar_style,
    chomp : YamlSchema.chomp,
    plainImplicit : bool,
    quotedImplicit : bool,
    span : YamlPos.span
  }

  (* Parameterized mapping entry (`withtype` is forbidden in SML '97 signatures). *)
  type 'node map_entry_data = {
    key : 'node,
    value : 'node
  }

  (* Parameterized sequence node payload. *)
  type 'node seq_data = {
    anchor : string option,
    tag : string option,
    style : YamlSchema.collection_style,
    items : 'node list,
    span : YamlPos.span
  }

  (* Parameterized mapping node payload preserving source entry order. *)
  type 'node map_data = {
    anchor : string option,
    tag : string option,
    style : YamlSchema.collection_style,
    entries : 'node map_entry_data list,
    span : YamlPos.span
  }

  (* A YAML representation node (pure `eqtype`). *)
  datatype node =
      Scalar of scalar_data
    | Seq of node seq_data
    | Map of node map_data
    | Alias of {name : string, span : YamlPos.span}

  (* Instantiated mapping entry type (`node map_entry_data`). *)
  type map_entry = node map_entry_data

  (* Instantiated sequence node payload (`node seq_data`). *)
  type seq_node = node seq_data

  (* Instantiated mapping node payload (`node map_data`). *)
  type map_node = node map_data

  (* A single YAML document within a stream. *)
  type document = {
    version : YamlStream.version option,
    tags : YamlStream.tag_directive list,
    explicitStart : bool,
    explicitEnd : bool,
    root : node,
    span : YamlPos.span
  }

  (* A complete multi-document YAML stream. *)
  type stream = {
    encoding : Encoding.scheme,
    documents : document list
  }

  (* `parse s` parses the first YAML document from `s` using `YamlConfig.default`.

     Raises: `YamlPos.YamlError` on syntax, anchor, or multi-document errors. *)
  val parse : string -> document

  (* `parseWith cfg s` parses a single YAML document from `s` under `cfg`. *)
  val parseWith : YamlConfig.config -> string -> document

  (* `parseStream s` parses all documents in `s` using `YamlConfig.default`. *)
  val parseStream : string -> stream

  (* `parseStreamWith cfg s` parses all documents in `s` under `cfg`. *)
  val parseStreamWith : YamlConfig.config -> string -> stream

  (* `parseBytes cfg bytes` parses all documents in raw `bytes` under `cfg`. *)
  val parseBytes : YamlConfig.config -> Word8Vector.vector -> stream

  (* `parseFile cfg path` parses all documents from file `path` under `cfg`. *)
  val parseFile : YamlConfig.config -> string -> stream

  (* `fromEvents evs` composes a `stream` directly from a `YamlStream` event list. *)
  val fromEvents : (YamlStream.event * YamlPos.span) list -> stream

  (* `toEvents strm` serializes `strm` back into a `YamlStream.event` list. *)
  val toEvents : stream -> YamlStream.event list

  (* `encode opts strm` emits `strm` as a UTF-8 YAML string honoring node styles,
     tags, anchors, and aliases. *)
  val encode : YamlConfig.emit_config -> stream -> string

  (* `encodeDoc opts doc` emits a single `document` as a UTF-8 YAML string. *)
  val encodeDoc : YamlConfig.emit_config -> document -> string

  (* `anchorOf n` returns the anchor name attached to `n`, or `NONE`. *)
  val anchorOf : node -> string option

  (* `tagOf n` returns the resolved tag URI attached to `n`, or `NONE`. *)
  val tagOf : node -> string option

  (* `spanOf n` returns the source span of `n`. *)
  val spanOf : node -> YamlPos.span

  (* `anchorsOf doc` returns all `(name, node)` anchor definitions in `doc`
     in document order. *)
  val anchorsOf : document -> (string * node) list

  (* `hasCycles doc` is `true` iff alias references in `doc` form a cycle
     (detected via `lib/collections`'s `DigraphOrder`). *)
  val hasCycles : document -> bool
end
