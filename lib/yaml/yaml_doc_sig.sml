(* Lossless span-preserving Concrete Syntax Tree (CST) for minimal-diff updates
   of single- and multi-document YAML files.

   Untouched subtrees and sibling documents preserve their exact original source
   bytes -- comments (header, inline, footer, standalone), blank lines,
   directives, `---`/`...` markers, quote styles, block chomping indicators,
   indentation, line endings, and `&anchor`/`*alias` references. Modified nodes
   re-render cleanly matching surrounding indentation and style.

   Area: Data formats *)
signature YAML_DOC =
sig
  (* An immutable lossless CST for a single YAML document. *)
  type doc

  (* An immutable lossless CST for a multi-document YAML stream (including
     leading/trailing stream comments, BOM, and document separators). *)
  type stream

  (* Policy governing edits that touch an anchored node or an `*alias` node. *)
  datatype anchor_policy =
      UpdateAnchorInPlace    (* Edit anchored definition; aliases see new value; detach if editing an alias directly. *)
    | DetachAlias            (* Replace a targeted `*alias` with a concrete node without mutating its anchor. *)
    | RejectDanglingAnchor   (* Reject deleting an anchored node that still has live `*alias` references. *)
    | InlineBeforeDelete     (* Promote/inline live `*alias` references before deleting an anchored node. *)

  (* Diff summary reporting how much of the original source stayed verbatim. *)
  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenNodes : int,
    insertedNodes : int,
    deletedNodes : int
  }

  (* ---- Parsing & construction ---- *)

  (* `parse s` parses a single-document lossless CST from `s` under `YamlConfig.default`.

     Satisfies the exact round-trip identity `toString (parse s) = s` on zero edits.

     Raises: `YamlPos.YamlError` on syntax, encoding, or multi-document errors.

     Example: `let val s = "# keep\na: 1  # inline\n" in YamlDoc.toString (YamlDoc.parse s) = s end` *)
  val parse : string -> doc

  (* `parseWith cfg s` parses a single-document lossless CST under `cfg`. *)
  val parseWith : YamlConfig.config -> string -> doc

  (* `parseStream s` parses a multi-document lossless CST stream under `YamlConfig.default`. *)
  val parseStream : string -> stream

  (* `parseStreamWith cfg s` parses a multi-document lossless CST stream under `cfg`. *)
  val parseStreamWith : YamlConfig.config -> string -> stream

  (* `parseBytes cfg bytes` parses a lossless CST stream from raw `bytes`
     preserving its original `Encoding.scheme` and BOM. *)
  val parseBytes : YamlConfig.config -> Word8Vector.vector -> stream

  (* `parseFile cfg path` reads and parses a lossless CST stream from `path`. *)
  val parseFile : YamlConfig.config -> string -> stream

  (* `fromValue opts v` constructs a fresh `doc` formatted according to `opts`. *)
  val fromValue : YamlConfig.emit_config -> Yaml.value -> doc

  (* `fromNode opts n` constructs a fresh `doc` from a styled `YamlNode.document`. *)
  val fromNode : YamlConfig.emit_config -> YamlNode.document -> doc

  (* ---- Multi-document stream access & updates ---- *)

  (* `documentCount strm` returns the number of documents in `strm`. *)
  val documentCount : stream -> int

  (* `documentAt (strm, idx)` returns document `idx` (0-based) of `strm`.

     Raises: `Subscript` if `idx` is out of range. *)
  val documentAt : stream * int -> doc

  (* `documents strm` returns all documents in `strm` in order. *)
  val documents : stream -> doc list

  (* `mapDocumentAt (strm, idx, f)` replaces document `idx` with `f doc`, leaving
     all other documents in `strm` byte-for-byte untouched. *)
  val mapDocumentAt : stream * int * (doc -> doc) -> stream

  (* `appendDocument (strm, d)` appends `d` to `strm` with a `---` separator. *)
  val appendDocument : stream * doc -> stream

  (* `insertDocumentAt (strm, idx, d)` inserts `d` at index `idx` of `strm`. *)
  val insertDocumentAt : stream * int * doc -> stream

  (* `deleteDocumentAt (strm, idx)` removes document `idx` from `strm`. *)
  val deleteDocumentAt : stream * int -> stream

  (* ---- Projection & querying ---- *)

  (* `toValue cfg d` resolves `d` into a `Yaml.value` under `cfg`. *)
  val toValue : YamlConfig.config -> doc -> Yaml.value

  (* `toNode d` projects `d` into a `YamlNode.document`. *)
  val toNode : doc -> YamlNode.document

  (* `get (d, p)` returns the resolved `Yaml.value` at concrete path `p`, or `NONE`. *)
  val get : doc * YamlPath.path -> Yaml.value option

  (* `getNode (d, p)` returns the `YamlNode.node` at concrete path `p`, or `NONE`. *)
  val getNode : doc * YamlPath.path -> YamlNode.node option

  (* `exists (d, p)` is `true` iff `p` resolves to a node in `d`. *)
  val exists : doc * YamlPath.path -> bool

  (* `keys (d, p)` returns the mapping keys at `p` in source order. *)
  val keys : doc * YamlPath.path -> Yaml.value list

  (* ---- Surgical minimal-diff value & structure updates ---- *)

  (* `set (d, p, v)` updates or inserts value `v` at concrete path `p`,
     preserving untouched bytes, sibling comments, and the target's inline comment.

     Raises: `YamlPos.YamlError` (`Path`, `Patch`, or `Anchor`) on invalid target. *)
  val set : doc * YamlPath.path * Yaml.value -> doc

  (* `setWithPolicy (d, policy, p, v)` is `set` under explicit anchor policy `policy`. *)
  val setWithPolicy : doc * anchor_policy * YamlPath.path * Yaml.value -> doc

  (* `setNode (d, p, n)` updates or inserts styled `YamlNode.node` `n` at `p`. *)
  val setNode : doc * YamlPath.path * YamlNode.node -> doc

  (* `modify (d, p, f)` replaces the existing value `v` at `p` with `f v`. *)
  val modify : doc * YamlPath.path * (Yaml.value -> Yaml.value) -> doc

  (* `delete (d, p)` deletes the entry or element at `p` (rejecting dangling
     anchors by default). *)
  val delete : doc * YamlPath.path -> doc

  (* `deleteWithPolicy (d, policy, p)` deletes the target at `p` under `policy`. *)
  val deleteWithPolicy : doc * anchor_policy * YamlPath.path -> doc

  (* `insertMapBefore (d, mapPath, existingKey, newKey, v)` inserts `(newKey, v)`
     directly before `existingKey` inside the mapping at `mapPath`. *)
  val insertMapBefore : doc * YamlPath.path * string * string * Yaml.value -> doc

  (* `insertMapAfter (d, mapPath, existingKey, newKey, v)` inserts `(newKey, v)`
     directly after `existingKey` inside the mapping at `mapPath`. *)
  val insertMapAfter : doc * YamlPath.path * string * string * Yaml.value -> doc

  (* `renameKey (d, mapPath, oldKey, newKey)` renames mapping key `oldKey` to
     `newKey` in place without disturbing its value, indentation, or comments. *)
  val renameKey : doc * YamlPath.path * string * string -> doc

  (* `mergeMap (d, mapPath, entries)` updates existing keys in place and appends
     new keys at the end of the mapping at `mapPath`. *)
  val mergeMap : doc * YamlPath.path * (string * Yaml.value) list -> doc

  (* `appendSeq (d, seqPath, v)` appends `v` to the sequence at `seqPath`. *)
  val appendSeq : doc * YamlPath.path * Yaml.value -> doc

  (* `prependSeq (d, seqPath, v)` prepends `v` to the sequence at `seqPath`. *)
  val prependSeq : doc * YamlPath.path * Yaml.value -> doc

  (* `insertSeqAt (d, seqPath, idx, v)` inserts `v` at index `idx` of `seqPath`. *)
  val insertSeqAt : doc * YamlPath.path * int * Yaml.value -> doc

  (* ---- Comment, style, tag, and anchor updates ---- *)

  (* `headerComment (d, p)` returns the comment block immediately preceding `p`. *)
  val headerComment : doc * YamlPath.path -> string option

  (* `setHeaderComment (d, p, c)` sets or removes the header comment above `p`. *)
  val setHeaderComment : doc * YamlPath.path * string option -> doc

  (* `inlineComment (d, p)` returns the trailing `# ...` comment on the line of `p`. *)
  val inlineComment : doc * YamlPath.path -> string option

  (* `setInlineComment (d, p, c)` sets or removes the inline comment at `p`. *)
  val setInlineComment : doc * YamlPath.path * string option -> doc

  (* `footerComment (d, p)` returns the footer comment following `p`. *)
  val footerComment : doc * YamlPath.path -> string option

  (* `setFooterComment (d, p, c)` sets or removes the footer comment after `p`. *)
  val setFooterComment : doc * YamlPath.path * string option -> doc

  (* `setScalarStyle (d, p, style)` changes the scalar presentation style at `p`. *)
  val setScalarStyle : doc * YamlPath.path * YamlSchema.scalar_style -> doc

  (* `setCollectionStyle (d, p, style)` switches a sequence or mapping at `p`
     between `Block` and `Flow` style. *)
  val setCollectionStyle : doc * YamlPath.path * YamlSchema.collection_style -> doc

  (* `setAnchor (d, p, nameOpt)` attaches or removes an `&anchor` at `p`. *)
  val setAnchor : doc * YamlPath.path * string option -> doc

  (* `setTag (d, p, tagOpt)` attaches or removes an explicit tag at `p`. *)
  val setTag : doc * YamlPath.path * string option -> doc

  (* ---- Rendering & atomic file persistence ---- *)

  (* `toString d` renders `d` as UTF-8 YAML, copying untouched source spans verbatim. *)
  val toString : doc -> string

  (* `streamToString strm` renders multi-document `strm` verbatim for untouched docs. *)
  val streamToString : stream -> string

  (* `streamToBytes strm` encodes `strm` back in its original `Encoding.scheme` and BOM. *)
  val streamToBytes : stream -> Word8Vector.vector

  (* `diffStats strm` reports preserved-vs-rewritten byte and node counts for `strm`. *)
  val diffStats : stream -> diff_stats

  (* `writeFile path strm` atomically writes `strm` to `path` via sibling temp
     file and atomic rename (`FileIo.writeBytesAtomic`). *)
  val writeFile : string -> stream -> unit

  (* `updateFile cfg path f` parses `path` under `cfg`, applies pure edit `f`,
     and atomically writes back only if modified. *)
  val updateFile : YamlConfig.config -> string -> (stream -> stream) -> diff_stats
end
