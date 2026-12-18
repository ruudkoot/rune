(* Lossless span-preserving CST minimal-diff YAML document & stream editor
   (docs/plans/lib/yaml.md, M6/M7). *)

(* Implements: YAML_DOC *)
structure YamlDoc :> YAML_DOC =
struct
  type doc = YamlCst.cst_doc
  type stream = YamlCst.cst_stream

  datatype anchor_policy = datatype YamlCst.anchor_policy
  type diff_stats = YamlCst.diff_stats

  fun docError (cat, code, msg) =
    raise YamlPos.YamlError {
      category = cat,
      code = code,
      message = msg,
      span = YamlPos.emptySpan,
      context = NONE
    }

  (* ---- Parsing & construction ---- *)

  fun parseStreamWith (cfg : YamlConfig.config) (s : string) : stream =
    let
      val () = YamlInput.validateUtf8 (YamlConfig.sourceNameOf cfg, s)
      val (bomOpt, text) =
        if String.size s >= 3
           andalso Char.ord (String.sub (s, 0)) = 0xEF
           andalso Char.ord (String.sub (s, 1)) = 0xBB
           andalso Char.ord (String.sub (s, 2)) = 0xBF then
          (SOME Encoding.BomUtf8, String.extract (s, 3, NONE))
        else (NONE, s)
      val nodeStream = YamlNode.parseStreamWith cfg s
      val enc = case YamlConfig.encodingOf cfg of SOME e => e | NONE => Encoding.Utf8
    in
      YamlCst.fromSource (cfg, text, enc, bomOpt, nodeStream)
    end

  fun parseStream s = parseStreamWith YamlConfig.default s

  fun parseBytes (cfg : YamlConfig.config) (bytes : Word8Vector.vector) : stream =
    let
      val (text, enc, bomOpt) = YamlInput.decodeAllBytes (cfg, bytes)
      val nodeStream = YamlNode.parseStreamWith (YamlConfig.withEncoding (SOME Encoding.Utf8) cfg) text
    in
      YamlCst.fromSource (cfg, text, enc, bomOpt, nodeStream)
    end

  fun parseFile (cfg : YamlConfig.config) (path : string) : stream =
    let
      val cfg' =
        case YamlConfig.sourceNameOf cfg of
          SOME _ => cfg
        | NONE => YamlConfig.withSourceName (SOME path) cfg
      val bytes = YamlInternal.readFileBytesBounded (#maxInputBytes (YamlConfig.limitsOf cfg'), path)
    in
      parseBytes cfg' bytes
    end

  fun parseWith (cfg : YamlConfig.config) (s : string) : doc =
    let
      val strm = parseStreamWith cfg s
    in
      case #docs strm of
        [d] => d
      | _ :: _ :: _ =>
          docError (YamlPos.Syntax, "N006", "expected a single YAML document, found multiple documents")
      | [] => docError (YamlPos.Syntax, "N001", "empty YAML stream")
    end

  fun parse s = parseWith YamlConfig.default s

  fun fromNode (opts : YamlConfig.emit_config) (ndoc : YamlNode.document) : doc =
    YamlCst.fromNodeFresh (opts, ndoc)

  fun fromValue (opts : YamlConfig.emit_config) (v : Yaml.value) : doc =
    let
      val ndoc : YamlNode.document = {
        version = NONE, tags = [],
        explicitStart = #explicitStart opts,
        explicitEnd = #explicitEnd opts,
        root = Yaml.toNode v,
        span = YamlPos.emptySpan
      }
    in
      fromNode opts ndoc
    end

  (* ---- Multi-document stream access & updates ---- *)

  fun documentCount (strm : stream) = List.length (#docs strm)

  fun documentAt (strm : stream, idx : int) : doc =
    if idx < 0 orelse idx >= List.length (#docs strm) then raise Subscript
    else List.nth (#docs strm, idx)

  fun documents (strm : stream) : doc list = #docs strm

  fun mapDocumentAt (strm : stream, idx : int, f : doc -> doc) : stream =
    let
      val ds = #docs strm
      val n = List.length ds
      val () = if idx < 0 orelse idx >= n then raise Subscript else ()
      fun go (_, []) = []
        | go (i, d :: rest) =
            if i = idx then f d :: rest
            else d :: go (i + 1, rest)
    in
      {
        source = #source strm, encoding = #encoding strm, bom = #bom strm,
        cfg = #cfg strm, lineEnding = #lineEnding strm,
        docs = go (0, ds),
        inserted = #inserted strm, deleted = #deleted strm, dirty = true
      }
    end

  fun appendDocument (strm : stream, d : doc) : stream =
    {
      source = #source strm, encoding = #encoding strm, bom = #bom strm,
      cfg = #cfg strm, lineEnding = #lineEnding strm,
      docs = #docs strm @ [d],
      inserted = #inserted strm + 1, deleted = #deleted strm, dirty = true
    }

  fun insertDocumentAt (strm : stream, idx : int, d : doc) : stream =
    let
      val ds = #docs strm
      val n = List.length ds
      val () = if idx < 0 orelse idx > n then raise Subscript else ()
      fun ins (0, xs) = d :: xs
        | ins (k, x :: xs) = x :: ins (k - 1, xs)
        | ins (_, []) = [d]
    in
      {
        source = #source strm, encoding = #encoding strm, bom = #bom strm,
        cfg = #cfg strm, lineEnding = #lineEnding strm,
        docs = ins (idx, ds),
        inserted = #inserted strm + 1, deleted = #deleted strm, dirty = true
      }
    end

  fun deleteDocumentAt (strm : stream, idx : int) : stream =
    let
      val ds = #docs strm
      val n = List.length ds
      val () = if idx < 0 orelse idx >= n then raise Subscript else ()
      fun del (0, _ :: xs) = xs
        | del (k, x :: xs) = x :: del (k - 1, xs)
        | del (_, []) = []
    in
      {
        source = #source strm, encoding = #encoding strm, bom = #bom strm,
        cfg = #cfg strm, lineEnding = #lineEnding strm,
        docs = del (idx, ds),
        inserted = #inserted strm, deleted = #deleted strm + 1, dirty = true
      }
    end

  (* ---- Projection & querying ---- *)

  fun toNode (d : doc) : YamlNode.document = YamlCst.docToNodeDoc d
  fun toValue (cfg : YamlConfig.config) (d : doc) : Yaml.value = Yaml.fromNode cfg (toNode d)

  fun nodeValue (cfg : YamlConfig.config, n : YamlNode.node) : Yaml.value =
    Yaml.fromNode cfg {
      version = NONE, tags = [], explicitStart = false, explicitEnd = false,
      root = n, span = YamlNode.spanOf n
    }

  fun keyMatches (cfg : YamlConfig.config, kNode : YamlCst.cst_node, seg : YamlPath.segment) : bool =
    let val kn = YamlCst.cstToNode kNode in
      case seg of
        YamlPath.Key s =>
          (case kn of
             YamlNode.Scalar {value, ...} => value = s
           | _ => Yaml.equal (nodeValue (cfg, kn), Yaml.String s))
      | YamlPath.ValueKey kv => Yaml.equal (nodeValue (cfg, kn), kv)
      | YamlPath.Index i =>
          (case kn of
             YamlNode.Scalar {value, ...} => value = Int.toString i
           | _ => Yaml.equal (nodeValue (cfg, kn), Yaml.Int (IntInf.fromInt i)))
      | _ => false
    end

  fun resolveSeqIndex (len : int, i : int) : int option =
    let val idx = if i < 0 then len + i else i in
      if idx >= 0 andalso idx < len then SOME idx else NONE
    end

  fun findCstNode (cfg : YamlConfig.config, segs : YamlPath.segment list, n : YamlCst.cst_node)
      : YamlCst.cst_node option =
    case segs of
      [] => SOME n
    | seg :: rest =>
        let val YamlCst.CstNode {kind, ...} = n in
          case kind of
            YamlCst.CstMap {entries, ...} =>
              (case List.find (fn YamlCst.CstEntry {keyNode, ...} => keyMatches (cfg, keyNode, seg)) entries of
                 SOME (YamlCst.CstEntry {valNode, ...}) => findCstNode (cfg, rest, valNode)
               | NONE => NONE)
          | YamlCst.CstSeq {items, ...} =>
              let
                val idxOpt =
                  case seg of
                    YamlPath.Index i => resolveSeqIndex (List.length items, i)
                  | YamlPath.Key s =>
                      (case Int.fromString s of SOME i => resolveSeqIndex (List.length items, i) | NONE => NONE)
                  | _ => NONE
              in
                case idxOpt of
                  SOME idx =>
                    let val YamlCst.CstItem {node = it, ...} = List.nth (items, idx) in
                      findCstNode (cfg, rest, it)
                    end
                | NONE => NONE
              end
          | _ => NONE
        end

  fun findCstEntry (cfg : YamlConfig.config, segs : YamlPath.segment list, n : YamlCst.cst_node)
      : YamlCst.cst_entry option =
    case segs of
      [] => NONE
    | [lastSeg] =>
        let val YamlCst.CstNode {kind, ...} = n in
          case kind of
            YamlCst.CstMap {entries, ...} =>
              List.find (fn YamlCst.CstEntry {keyNode, ...} => keyMatches (cfg, keyNode, lastSeg)) entries
          | _ => NONE
        end
    | seg :: rest =>
        (case findCstNode (cfg, [seg], n) of
           SOME child => findCstEntry (cfg, rest, child)
         | NONE => NONE)

  fun getNode (d : doc, p : YamlPath.path) : YamlNode.node option =
    if not (YamlPath.isConcrete p) then NONE
    else Option.map YamlCst.cstToNode (findCstNode (#cfg d, YamlPath.segments p, #root d))

  fun get (d : doc, p : YamlPath.path) : Yaml.value option =
    if not (YamlPath.isConcrete p) then NONE
    else YamlPath.get (p, toValue (#cfg d) d)

  fun exists (d : doc, p : YamlPath.path) : bool = isSome (getNode (d, p))

  fun keys (d : doc, p : YamlPath.path) : Yaml.value list =
    case get (d, p) of
      SOME v => Yaml.keys v
    | NONE => []

  (* ---- Anchor reference analysis & policies ---- *)

  fun countAliasesInNode (targetName : string, YamlCst.CstNode {kind, ...}) : int =
    case kind of
      YamlCst.CstAlias {name, ...} => if name = targetName then 1 else 0
    | YamlCst.CstScalar _ => 0
    | YamlCst.CstSeq {items, ...} =>
        List.foldl (fn (YamlCst.CstItem {node, ...}, acc) => acc + countAliasesInNode (targetName, node)) 0 items
    | YamlCst.CstMap {entries, ...} =>
        List.foldl (fn (YamlCst.CstEntry {keyNode, valNode, ...}, acc) =>
          acc + countAliasesInNode (targetName, keyNode) + countAliasesInNode (targetName, valNode)) 0 entries

  fun collectAnchorsInNode (YamlCst.CstNode {kind, ...}) : (string * YamlCst.cst_node) list =
    let
      val acc = ref ([] : (string * YamlCst.cst_node) list)
      fun walk (n as YamlCst.CstNode {kind = k, ...}) =
        (case k of
           YamlCst.CstScalar {anchor = SOME a, ...} => acc := (a, n) :: !acc
         | YamlCst.CstSeq {anchor = SOME a, items, ...} =>
             (acc := (a, n) :: !acc; List.app (fn YamlCst.CstItem {node, ...} => walk node) items)
         | YamlCst.CstSeq {anchor = NONE, items, ...} =>
             List.app (fn YamlCst.CstItem {node, ...} => walk node) items
         | YamlCst.CstMap {anchor = SOME a, entries, ...} =>
             (acc := (a, n) :: !acc;
              List.app (fn YamlCst.CstEntry {keyNode, valNode, ...} => (walk keyNode; walk valNode)) entries)
         | YamlCst.CstMap {anchor = NONE, entries, ...} =>
             List.app (fn YamlCst.CstEntry {keyNode, valNode, ...} => (walk keyNode; walk valNode)) entries
         | _ => ())
      val () = walk (YamlCst.CstNode {
        kind = kind, rawSpan = NONE, indent = 0,
        headerComment = NONE, inlineComment = NONE, footerComment = NONE,
        triviaDirty = false, dirty = false
      })
    in
      List.rev (!acc)
    end

  fun setNodeAnchor (anchorOpt : string option, YamlCst.CstNode {
        kind, rawSpan = _, indent, headerComment, inlineComment, footerComment, triviaDirty, ...
      }) : YamlCst.cst_node =
    let
      val () =
        case anchorOpt of
          SOME name =>
            if YamlInternal.isValidAnchorName name then ()
            else docError (YamlPos.Anchor, "A005", "invalid anchor name: '" ^ name ^ "'")
        | NONE => ()
      val kind' =
        case kind of
          YamlCst.CstScalar {tag, value, style, chomp, plainImplicit, quotedImplicit, span, ...} =>
            YamlCst.CstScalar {
              anchor = anchorOpt, tag = tag, value = value, style = style, chomp = chomp,
              plainImplicit = plainImplicit, quotedImplicit = quotedImplicit, span = span
            }
        | YamlCst.CstSeq {tag, style, items, span, ...} =>
            YamlCst.CstSeq {anchor = anchorOpt, tag = tag, style = style, items = items, span = span}
        | YamlCst.CstMap {tag, style, entries, span, ...} =>
            YamlCst.CstMap {anchor = anchorOpt, tag = tag, style = style, entries = entries, span = span}
        | YamlCst.CstAlias _ =>
            docError (YamlPos.Anchor, "A006", "cannot attach anchor directly to an alias node")
    in
      YamlCst.CstNode {
        kind = kind', rawSpan = NONE, indent = indent,
        headerComment = headerComment, inlineComment = inlineComment,
        footerComment = footerComment, triviaDirty = triviaDirty, dirty = true
      }
    end

  (* Promote the first occurrence of `*anchorName` into `replacement` (preserving
     `&anchorName` if more aliases remain). *)
  fun promoteFirstAlias (anchorName : string, replacement : YamlCst.cst_node, keepAnchor : bool,
                         root : YamlCst.cst_node) : YamlCst.cst_node =
    let
      val promoted = ref false
      val replNode = setNodeAnchor (if keepAnchor then SOME anchorName else NONE, replacement)
      fun walk (n as YamlCst.CstNode {kind, rawSpan, indent, headerComment, inlineComment, footerComment, triviaDirty, dirty}) =
        if !promoted then n
        else
          case kind of
            YamlCst.CstAlias {name, ...} =>
              if name = anchorName then (promoted := true; replNode) else n
          | YamlCst.CstScalar _ => n
          | YamlCst.CstSeq {anchor, tag, style, items, span} =>
              let
                val changed = ref false
                val items' =
                  List.map (fn it as YamlCst.CstItem {node, itemSpan, valSpan, dirty = id} =>
                    let
                      val prevProm = !promoted
                      val node' = walk node
                    in
                      if !promoted andalso not prevProm then
                        (changed := true;
                         YamlCst.CstItem {node = node', itemSpan = itemSpan, valSpan = valSpan, dirty = false})
                      else it
                    end) items
              in
                if !changed then
                  YamlCst.CstNode {
                    kind = YamlCst.CstSeq {anchor = anchor, tag = tag, style = style, items = items', span = span},
                    rawSpan = rawSpan, indent = indent,
                    headerComment = headerComment, inlineComment = inlineComment,
                    footerComment = footerComment, triviaDirty = triviaDirty, dirty = true
                  }
                else n
              end
          | YamlCst.CstMap {anchor, tag, style, entries, span} =>
              let
                val changed = ref false
                val entries' =
                  List.map (fn e as YamlCst.CstEntry {keyNode, valNode, entrySpan, keySpan, valSpan, headerComment = hc, inlineComment = ic, footerComment = fc, dirty = ed} =>
                    let
                      val prevProm = !promoted
                      val valNode' = walk valNode
                    in
                      if !promoted andalso not prevProm then
                        (changed := true;
                         YamlCst.CstEntry {
                           keyNode = keyNode, valNode = valNode', entrySpan = entrySpan,
                           keySpan = keySpan, valSpan = valSpan,
                           headerComment = hc, inlineComment = ic, footerComment = fc, dirty = ed
                         })
                      else e
                    end) entries
              in
                if !changed then
                  YamlCst.CstNode {
                    kind = YamlCst.CstMap {anchor = anchor, tag = tag, style = style, entries = entries', span = span},
                    rawSpan = rawSpan, indent = indent,
                    headerComment = headerComment, inlineComment = inlineComment,
                    footerComment = footerComment, triviaDirty = triviaDirty, dirty = true
                  }
                else n
              end
    in
      walk root
    end

  (* ---- CST node construction & surgical tree updates ---- *)

  fun freshCstFromNode (opts : YamlConfig.emit_config, indent : int, n : YamlNode.node) : YamlCst.cst_node =
    let val step = Int.max (1, #indent opts) in
      case n of
        YamlNode.Scalar sc =>
          YamlCst.CstNode {
            kind = YamlCst.CstScalar sc, rawSpan = NONE, indent = indent,
            headerComment = NONE, inlineComment = NONE, footerComment = NONE,
            triviaDirty = false, dirty = true
          }
      | YamlNode.Alias a =>
          YamlCst.CstNode {
            kind = YamlCst.CstAlias a, rawSpan = NONE, indent = indent,
            headerComment = NONE, inlineComment = NONE, footerComment = NONE,
            triviaDirty = false, dirty = true
          }
      | YamlNode.Seq {anchor, tag, style, items, span} =>
          YamlCst.CstNode {
            kind = YamlCst.CstSeq {
              anchor = anchor, tag = tag, style = style, span = span,
              items = List.map (fn it =>
                YamlCst.CstItem {
                  node = freshCstFromNode (opts, indent + step, it),
                  itemSpan = NONE, valSpan = NONE, dirty = true
                }) items
            },
            rawSpan = NONE, indent = indent,
            headerComment = NONE, inlineComment = NONE, footerComment = NONE,
            triviaDirty = false, dirty = true
          }
      | YamlNode.Map {anchor, tag, style, entries, span} =>
          YamlCst.CstNode {
            kind = YamlCst.CstMap {
              anchor = anchor, tag = tag, style = style, span = span,
              entries = List.map (fn {key, value} =>
                YamlCst.CstEntry {
                  keyNode = freshCstFromNode (opts, indent, key),
                  valNode = freshCstFromNode (opts, indent + step, value),
                  entrySpan = NONE, keySpan = NONE, valSpan = NONE,
                  headerComment = NONE, inlineComment = NONE, footerComment = NONE,
                  dirty = true
                }) entries
            },
            rawSpan = NONE, indent = indent,
            headerComment = NONE, inlineComment = NONE, footerComment = NONE,
            triviaDirty = false, dirty = true
          }
    end

  fun freshCstFromValue (opts : YamlConfig.emit_config, indent : int, v : Yaml.value) : YamlCst.cst_node =
    freshCstFromNode (opts, indent, Yaml.toNode v)

  fun mkFreshEntry (opts : YamlConfig.emit_config, mapIndent : int, kNode : YamlNode.node, vNode : YamlNode.node) : YamlCst.cst_entry =
    YamlCst.CstEntry {
      keyNode = freshCstFromNode (opts, mapIndent, kNode),
      valNode = freshCstFromNode (opts, mapIndent + Int.max (1, #indent opts), vNode),
      entrySpan = NONE, keySpan = NONE, valSpan = NONE,
      headerComment = NONE, inlineComment = NONE, footerComment = NONE,
      dirty = true
    }

  fun updateDocRootCounts (d : doc, newRoot : YamlCst.cst_node, dIns : int, dDel : int) : doc = {
    source = #source d, cfg = #cfg d, emitOpts = #emitOpts d,
    lineEnding = #lineEnding d, defaultIndent = #defaultIndent d,
    version = #version d, tags = #tags d,
    explicitStart = #explicitStart d, explicitEnd = #explicitEnd d,
    docSpan = #docSpan d, headerSpan = #headerSpan d, footerSpan = #footerSpan d,
    root = newRoot,
    inserted = #inserted d + dIns,
    deleted = #deleted d + dDel,
    dirty = true
  }

  fun updateDocRoot (d : doc, newRoot : YamlCst.cst_node) : doc =
    updateDocRootCounts (d, newRoot, 0, 0)

  fun formatSignedInt (i : int) : string =
    String.translate (fn #"~" => "-" | c => String.str c) (Int.toString i)

  fun segToKeyNode (seg : YamlPath.segment) : YamlNode.node =
    case seg of
      YamlPath.Key s => Yaml.toNode (Yaml.String s)
    | YamlPath.ValueKey v => Yaml.toNode v
    | YamlPath.Index i => Yaml.toNode (Yaml.String (formatSignedInt i))
    | _ => docError (YamlPos.Path, "P013", "segment cannot be used as a mapping key")

  fun setNodeInternal (d : doc, policy : anchor_policy, p : YamlPath.path, newN : YamlNode.node) : doc =
    let
      val () =
        if not (YamlPath.isConcrete p) then
          docError (YamlPos.Path, "P014", "cannot update using a non-concrete wildcard/recursive path")
        else ()
      val insertedCount = ref 0
      fun bumpInserted () = insertedCount := !insertedCount + 1
      val cfg = #cfg d
      val opts = #emitOpts d

      fun replaceLeaf (oldN as YamlCst.CstNode {indent, headerComment, inlineComment, footerComment, ...}) =
        let
          val preservedAnchor =
            case policy of
              UpdateAnchorInPlace => YamlNode.anchorOf (YamlCst.cstToNode oldN)
            | _ => NONE
          val base = freshCstFromNode (opts, indent, newN)
          val withAnc =
            case preservedAnchor of
              SOME a => setNodeAnchor (SOME a, base)
            | NONE => base
          val YamlCst.CstNode {kind, ...} = withAnc
        in
          YamlCst.CstNode {
            kind = kind, rawSpan = NONE, indent = indent,
            headerComment = headerComment, inlineComment = inlineComment,
            footerComment = footerComment, triviaDirty = false, dirty = true
          }
        end

      fun go (segs : YamlPath.segment list, n as YamlCst.CstNode {
            kind, rawSpan, indent, headerComment, inlineComment, footerComment, triviaDirty, ...
          }) : YamlCst.cst_node =
        case segs of
          [] => replaceLeaf n
        | seg :: rest =>
            case kind of
              YamlCst.CstMap {anchor, tag, style, entries, span} =>
                let
                  val found = ref false
                  val entries' =
                    List.map (fn e as YamlCst.CstEntry {
                        keyNode, valNode, entrySpan, keySpan, valSpan,
                        headerComment = hc, inlineComment = ic, footerComment = fc, dirty = ed
                      } =>
                      if (not (!found)) andalso keyMatches (cfg, keyNode, seg) then
                        (found := true;
                         YamlCst.CstEntry {
                           keyNode = keyNode,
                           valNode = go (rest, valNode),
                           entrySpan = entrySpan, keySpan = keySpan, valSpan = valSpan,
                           headerComment = hc, inlineComment = ic, footerComment = fc,
                           dirty = ed
                         })
                      else e) entries
                  val finalEntries =
                    if !found then entries'
                    else if null rest then
                      (bumpInserted (); entries @ [mkFreshEntry (opts, indent, segToKeyNode seg, newN)])
                    else
                      docError (YamlPos.Patch, "U001", "intermediate mapping key does not exist in path")
                in
                  YamlCst.CstNode {
                    kind = YamlCst.CstMap {anchor = anchor, tag = tag, style = style, entries = finalEntries, span = span},
                    rawSpan = rawSpan, indent = indent,
                    headerComment = headerComment, inlineComment = inlineComment,
                    footerComment = footerComment, triviaDirty = triviaDirty, dirty = true
                  }
                end
            | YamlCst.CstSeq {anchor, tag, style, items, span} =>
                let
                  val len = List.length items
                in
                  case seg of
                    YamlPath.Append =>
                      if null rest then
                        let
                          val () = bumpInserted ()
                          val newItem = YamlCst.CstItem {
                            node = freshCstFromNode (opts, indent + Int.max (1, #indent opts), newN),
                            itemSpan = NONE, valSpan = NONE, dirty = true
                          }
                        in
                          YamlCst.CstNode {
                            kind = YamlCst.CstSeq {anchor = anchor, tag = tag, style = style, items = items @ [newItem], span = span},
                            rawSpan = rawSpan, indent = indent,
                            headerComment = headerComment, inlineComment = inlineComment,
                            footerComment = footerComment, triviaDirty = triviaDirty, dirty = true
                          }
                        end
                      else docError (YamlPos.Patch, "U002", "cannot descend past Append segment")
                  | _ =>
                      let
                        val idxOpt =
                          case seg of
                            YamlPath.Index i => resolveSeqIndex (len, i)
                          | YamlPath.Key s => (case Int.fromString s of SOME i => resolveSeqIndex (len, i) | NONE => NONE)
                          | _ => NONE
                      in
                        case idxOpt of
                          NONE => docError (YamlPos.Patch, "U003", "sequence index out of bounds")
                        | SOME targetIdx =>
                            let
                              fun mapIdx (_, []) = []
                                | mapIdx (i, (it as YamlCst.CstItem {node, itemSpan, valSpan, dirty = id}) :: xs) =
                                    if i = targetIdx then
                                      YamlCst.CstItem {
                                        node = go (rest, node),
                                        itemSpan = itemSpan, valSpan = valSpan, dirty = id
                                      } :: xs
                                    else it :: mapIdx (i + 1, xs)
                            in
                              YamlCst.CstNode {
                                kind = YamlCst.CstSeq {anchor = anchor, tag = tag, style = style, items = mapIdx (0, items), span = span},
                                rawSpan = rawSpan, indent = indent,
                                headerComment = headerComment, inlineComment = inlineComment,
                                footerComment = footerComment, triviaDirty = triviaDirty, dirty = true
                              }
                            end
                      end
                end
            | _ => docError (YamlPos.Patch, "U004", "cannot descend through scalar or alias node")
    in
      updateDocRootCounts (d, go (YamlPath.segments p, #root d), !insertedCount, 0)
    end

  fun setWithPolicy (d, policy, p, v) = setNodeInternal (d, policy, p, Yaml.toNode v)
  fun set (d, p, v) = setWithPolicy (d, UpdateAnchorInPlace, p, v)
  fun setNode (d, p, n) = setNodeInternal (d, UpdateAnchorInPlace, p, n)

  fun modify (d, p, f) =
    case get (d, p) of
      SOME v => set (d, p, f v)
    | NONE => docError (YamlPos.Patch, "U005", "path not found for modify: " ^ YamlPath.toDot p)

  fun deleteWithPolicy (d : doc, policy : anchor_policy, p : YamlPath.path) : doc =
    let
      val () =
        if not (YamlPath.isConcrete p) then
          docError (YamlPos.Path, "P014", "cannot delete using a non-concrete path")
        else ()
      val segs = YamlPath.segments p
      val () =
        if null segs then
          docError (YamlPos.Patch, "U006", "cannot delete document root")
        else ()
      val cfg = #cfg d

      (* Check anchors defined inside the subtree being deleted *)
      val rootAfterAnchorHandling =
        case findCstNode (cfg, segs, #root d) of
          NONE => docError (YamlPos.Patch, "U007", "path not found for delete: " ^ YamlPath.toDot p)
        | SOME targetSubtree =>
            let
              val definedAnchors = collectAnchorsInNode targetSubtree
              fun handleAnchor ((aName, aNode), curRoot) =
                let
                  val totalUses = countAliasesInNode (aName, curRoot)
                  val insideUses = countAliasesInNode (aName, targetSubtree)
                  val externalUses = totalUses - insideUses
                in
                  if externalUses <= 0 then curRoot
                  else
                    case policy of
                      InlineBeforeDelete =>
                        promoteFirstAlias (aName, aNode, externalUses > 1, curRoot)
                    | _ =>
                        docError (YamlPos.Anchor, "A007",
                                  "cannot delete anchored node '&" ^ aName
                                  ^ "' still referenced by " ^ Int.toString externalUses ^ " alias(es)")
                end
            in
              List.foldl handleAnchor (#root d) definedAnchors
            end

      fun del (ss : YamlPath.segment list, YamlCst.CstNode {
            kind, rawSpan, indent, headerComment, inlineComment, footerComment, triviaDirty, ...
          }) : YamlCst.cst_node =
        case ss of
          [] => docError (YamlPos.Patch, "U006", "cannot delete document root")
        | [lastSeg] =>
            (case kind of
               YamlCst.CstMap {anchor, tag, style, entries, span} =>
                 let
                   val removed = ref false
                   val entries' =
                     List.filter (fn YamlCst.CstEntry {keyNode, ...} =>
                       if (not (!removed)) andalso keyMatches (cfg, keyNode, lastSeg) then
                         (removed := true; false)
                       else true) entries
                   val () =
                     if not (!removed) then
                       docError (YamlPos.Patch, "U007", "mapping key not found for delete")
                     else ()
                 in
                   YamlCst.CstNode {
                     kind = YamlCst.CstMap {anchor = anchor, tag = tag, style = style, entries = entries', span = span},
                     rawSpan = rawSpan, indent = indent,
                     headerComment = headerComment, inlineComment = inlineComment,
                     footerComment = footerComment, triviaDirty = triviaDirty, dirty = true
                   }
                 end
             | YamlCst.CstSeq {anchor, tag, style, items, span} =>
                 let
                   val len = List.length items
                   val idxOpt =
                     case lastSeg of
                       YamlPath.Index i => resolveSeqIndex (len, i)
                     | YamlPath.Key s => (case Int.fromString s of SOME i => resolveSeqIndex (len, i) | NONE => NONE)
                     | _ => NONE
                 in
                   case idxOpt of
                     NONE => docError (YamlPos.Patch, "U003", "sequence index out of bounds for delete")
                   | SOME targetIdx =>
                       let
                         fun drop (_, []) = []
                           | drop (i, x :: xs) = if i = targetIdx then xs else x :: drop (i + 1, xs)
                       in
                         YamlCst.CstNode {
                           kind = YamlCst.CstSeq {anchor = anchor, tag = tag, style = style, items = drop (0, items), span = span},
                           rawSpan = rawSpan, indent = indent,
                           headerComment = headerComment, inlineComment = inlineComment,
                           footerComment = footerComment, triviaDirty = triviaDirty, dirty = true
                         }
                       end
                 end
             | _ => docError (YamlPos.Patch, "U004", "cannot delete inside scalar or alias"))
        | seg :: rest =>
            (case kind of
               YamlCst.CstMap {anchor, tag, style, entries, span} =>
                 let
                   val found = ref false
                   val entries' =
                     List.map (fn e as YamlCst.CstEntry {
                         keyNode, valNode, entrySpan, keySpan, valSpan,
                         headerComment = hc, inlineComment = ic, footerComment = fc, dirty = ed
                       } =>
                       if (not (!found)) andalso keyMatches (cfg, keyNode, seg) then
                         (found := true;
                          YamlCst.CstEntry {
                            keyNode = keyNode, valNode = del (rest, valNode),
                            entrySpan = entrySpan, keySpan = keySpan, valSpan = valSpan,
                            headerComment = hc, inlineComment = ic, footerComment = fc, dirty = ed
                          })
                       else e) entries
                   val () = if not (!found) then docError (YamlPos.Patch, "U007", "path not found for delete") else ()
                 in
                   YamlCst.CstNode {
                     kind = YamlCst.CstMap {anchor = anchor, tag = tag, style = style, entries = entries', span = span},
                     rawSpan = rawSpan, indent = indent,
                     headerComment = headerComment, inlineComment = inlineComment,
                     footerComment = footerComment, triviaDirty = triviaDirty, dirty = true
                   }
                 end
             | YamlCst.CstSeq {anchor, tag, style, items, span} =>
                 let
                   val len = List.length items
                   val idxOpt =
                     case seg of
                       YamlPath.Index i => resolveSeqIndex (len, i)
                     | YamlPath.Key s => (case Int.fromString s of SOME i => resolveSeqIndex (len, i) | NONE => NONE)
                     | _ => NONE
                 in
                   case idxOpt of
                     NONE => docError (YamlPos.Patch, "U003", "sequence index out of bounds")
                   | SOME targetIdx =>
                       let
                         fun mapIdx (_, []) = []
                           | mapIdx (i, (it as YamlCst.CstItem {node, itemSpan, valSpan, dirty = id}) :: xs) =
                               if i = targetIdx then
                                 YamlCst.CstItem {
                                   node = del (rest, node), itemSpan = itemSpan, valSpan = valSpan, dirty = id
                                 } :: xs
                               else it :: mapIdx (i + 1, xs)
                       in
                         YamlCst.CstNode {
                           kind = YamlCst.CstSeq {anchor = anchor, tag = tag, style = style, items = mapIdx (0, items), span = span},
                           rawSpan = rawSpan, indent = indent,
                           headerComment = headerComment, inlineComment = inlineComment,
                           footerComment = footerComment, triviaDirty = triviaDirty, dirty = true
                         }
                       end
                 end
             | _ => docError (YamlPos.Patch, "U004", "cannot descend through scalar or alias"))
    in
      updateDocRootCounts (d, del (segs, rootAfterAnchorHandling), 0, 1)
    end

  fun delete (d, p) = deleteWithPolicy (d, RejectDanglingAnchor, p)

  (* ---- Targeted mapping & sequence structural edits ---- *)

  fun editContainerAt (d : doc, p : YamlPath.path, f : YamlCst.cst_node -> YamlCst.cst_node) : doc =
    let
      val cfg = #cfg d
      fun go ([], n) = f n
        | go (seg :: rest, YamlCst.CstNode {kind, rawSpan, indent, headerComment, inlineComment, footerComment, triviaDirty, ...}) =
            case kind of
              YamlCst.CstMap {anchor, tag, style, entries, span} =>
                let
                  val found = ref false
                  val entries' =
                    List.map (fn e as YamlCst.CstEntry {
                        keyNode, valNode, entrySpan, keySpan, valSpan,
                        headerComment = hc, inlineComment = ic, footerComment = fc, dirty = ed
                      } =>
                      if (not (!found)) andalso keyMatches (cfg, keyNode, seg) then
                        (found := true;
                         YamlCst.CstEntry {
                           keyNode = keyNode, valNode = go (rest, valNode),
                           entrySpan = entrySpan, keySpan = keySpan, valSpan = valSpan,
                           headerComment = hc, inlineComment = ic, footerComment = fc, dirty = ed
                         })
                      else e) entries
                  val () = if not (!found) then docError (YamlPos.Patch, "U008", "container path not found") else ()
                in
                  YamlCst.CstNode {
                    kind = YamlCst.CstMap {anchor = anchor, tag = tag, style = style, entries = entries', span = span},
                    rawSpan = rawSpan, indent = indent,
                    headerComment = headerComment, inlineComment = inlineComment,
                    footerComment = footerComment, triviaDirty = triviaDirty, dirty = true
                  }
                end
            | YamlCst.CstSeq {anchor, tag, style, items, span} =>
                let
                  val idxOpt =
                    case seg of
                      YamlPath.Index i => resolveSeqIndex (List.length items, i)
                    | YamlPath.Key s => (case Int.fromString s of SOME i => resolveSeqIndex (List.length items, i) | NONE => NONE)
                    | _ => NONE
                in
                  case idxOpt of
                    NONE => docError (YamlPos.Patch, "U003", "sequence index out of bounds")
                  | SOME targetIdx =>
                      let
                        fun mapIdx (_, []) = []
                          | mapIdx (i, (it as YamlCst.CstItem {node, itemSpan, valSpan, dirty = id}) :: xs) =
                              if i = targetIdx then
                                YamlCst.CstItem {node = go (rest, node), itemSpan = itemSpan, valSpan = valSpan, dirty = id} :: xs
                              else it :: mapIdx (i + 1, xs)
                      in
                        YamlCst.CstNode {
                          kind = YamlCst.CstSeq {anchor = anchor, tag = tag, style = style, items = mapIdx (0, items), span = span},
                          rawSpan = rawSpan, indent = indent,
                          headerComment = headerComment, inlineComment = inlineComment,
                          footerComment = footerComment, triviaDirty = triviaDirty, dirty = true
                        }
                      end
                end
            | _ => docError (YamlPos.Patch, "U004", "cannot descend through scalar or alias")
    in
      updateDocRoot (d, go (YamlPath.segments p, #root d))
    end

  fun insertMapRelative (isBefore : bool) (d : doc, mapPath : YamlPath.path,
                                           existingKey : string, newKey : string, v : Yaml.value) : doc =
    let
      val cfg = #cfg d
      val opts = #emitOpts d
      val d' =
        editContainerAt (d, mapPath, fn YamlCst.CstNode {kind, rawSpan, indent, headerComment, inlineComment, footerComment, triviaDirty, ...} =>
        case kind of
          YamlCst.CstMap {anchor, tag, style, entries, span} =>
            let
              val newEntry = mkFreshEntry (opts, indent, Yaml.toNode (Yaml.String newKey), Yaml.toNode v)
              val inserted = ref false
              fun ins [] = []
                | ins (e :: rest) =
                    let val YamlCst.CstEntry {keyNode, ...} = e in
                      if (not (!inserted)) andalso keyMatches (cfg, keyNode, YamlPath.Key existingKey) then
                        (inserted := true;
                         if isBefore then newEntry :: e :: rest else e :: newEntry :: rest)
                      else e :: ins rest
                    end
              val entries' = ins entries
              val () =
                if not (!inserted) then
                  docError (YamlPos.Patch, "U009", "reference key '" ^ existingKey ^ "' not found in mapping")
                else ()
            in
              YamlCst.CstNode {
                kind = YamlCst.CstMap {anchor = anchor, tag = tag, style = style, entries = entries', span = span},
                rawSpan = rawSpan, indent = indent,
                headerComment = headerComment, inlineComment = inlineComment,
                footerComment = footerComment, triviaDirty = triviaDirty, dirty = true
              }
            end
        | _ => docError (YamlPos.Patch, "U010", "target of insertMap is not a mapping"))
    in
      updateDocRootCounts (d', #root d', 1, 0)
    end

  fun insertMapBefore x = insertMapRelative true x
  fun insertMapAfter x = insertMapRelative false x

  fun renameKey (d : doc, mapPath : YamlPath.path, oldKey : string, newKey : string) : doc =
    let
      val cfg = #cfg d
      val opts = #emitOpts d
    in
      editContainerAt (d, mapPath, fn YamlCst.CstNode {kind, rawSpan, indent, headerComment, inlineComment, footerComment, triviaDirty, ...} =>
        case kind of
          YamlCst.CstMap {anchor, tag, style, entries, span} =>
            let
              val renamed = ref false
              val entries' =
                List.map (fn e as YamlCst.CstEntry {
                    keyNode, valNode, entrySpan, keySpan, valSpan,
                    headerComment = hc, inlineComment = ic, footerComment = fc, ...
                  } =>
                  if (not (!renamed)) andalso keyMatches (cfg, keyNode, YamlPath.Key oldKey) then
                    (renamed := true;
                     YamlCst.CstEntry {
                       keyNode = freshCstFromValue (opts, indent, Yaml.String newKey),
                       valNode = valNode,
                       entrySpan = entrySpan, keySpan = keySpan, valSpan = valSpan,
                       headerComment = hc, inlineComment = ic, footerComment = fc,
                       dirty = true
                     })
                  else e) entries
              val () =
                if not (!renamed) then
                  docError (YamlPos.Patch, "U011", "key '" ^ oldKey ^ "' not found for renameKey")
                else ()
            in
              YamlCst.CstNode {
                kind = YamlCst.CstMap {anchor = anchor, tag = tag, style = style, entries = entries', span = span},
                rawSpan = rawSpan, indent = indent,
                headerComment = headerComment, inlineComment = inlineComment,
                footerComment = footerComment, triviaDirty = triviaDirty, dirty = true
              }
            end
        | _ => docError (YamlPos.Patch, "U010", "target of renameKey is not a mapping"))
    end

  fun mergeMap (d : doc, mapPath : YamlPath.path, kvs : (string * Yaml.value) list) : doc =
    List.foldl (fn ((k, v), cur) => set (cur, YamlPath.child (mapPath, k), v)) d kvs

  fun insertSeqAt (d : doc, seqPath : YamlPath.path, idx : int, v : Yaml.value) : doc =
    let
      val opts = #emitOpts d
      val d' =
        editContainerAt (d, seqPath, fn YamlCst.CstNode {kind, rawSpan, indent, headerComment, inlineComment, footerComment, triviaDirty, ...} =>
          case kind of
            YamlCst.CstSeq {anchor, tag, style, items, span} =>
              let
                val n = List.length items
                val () = if idx < 0 orelse idx > n then docError (YamlPos.Patch, "U003", "insertSeqAt index out of bounds") else ()
                val newItem = YamlCst.CstItem {
                  node = freshCstFromValue (opts, indent + Int.max (1, #indent opts), v),
                  itemSpan = NONE, valSpan = NONE, dirty = true
                }
                fun ins (0, xs) = newItem :: xs
                  | ins (k, x :: xs) = x :: ins (k - 1, xs)
                  | ins (_, []) = [newItem]
              in
                YamlCst.CstNode {
                  kind = YamlCst.CstSeq {anchor = anchor, tag = tag, style = style, items = ins (idx, items), span = span},
                  rawSpan = rawSpan, indent = indent,
                  headerComment = headerComment, inlineComment = inlineComment,
                  footerComment = footerComment, triviaDirty = triviaDirty, dirty = true
                }
              end
          | _ => docError (YamlPos.Patch, "U012", "target of sequence insert is not a sequence"))
    in
      updateDocRootCounts (d', #root d', 1, 0)
    end

  fun appendSeq (d, seqPath, v) = set (d, YamlPath.append seqPath, v)
  fun prependSeq (d, seqPath, v) = insertSeqAt (d, seqPath, 0, v)

  (* ---- Comment, style, tag, and anchor updates ---- *)

  fun headerComment (d : doc, p : YamlPath.path) : string option =
    case findCstEntry (#cfg d, YamlPath.segments p, #root d) of
      SOME (YamlCst.CstEntry {headerComment = hc, ...}) => hc
    | NONE =>
        (case findCstNode (#cfg d, YamlPath.segments p, #root d) of
           SOME (YamlCst.CstNode {headerComment = hc, ...}) => hc
         | NONE => NONE)

  fun inlineComment (d : doc, p : YamlPath.path) : string option =
    case findCstEntry (#cfg d, YamlPath.segments p, #root d) of
      SOME (YamlCst.CstEntry {inlineComment = ic, ...}) => ic
    | NONE =>
        (case findCstNode (#cfg d, YamlPath.segments p, #root d) of
           SOME (YamlCst.CstNode {inlineComment = ic, ...}) => ic
         | NONE => NONE)

  fun footerComment (d : doc, p : YamlPath.path) : string option =
    case findCstEntry (#cfg d, YamlPath.segments p, #root d) of
      SOME (YamlCst.CstEntry {footerComment = fc, ...}) => fc
    | NONE =>
        (case findCstNode (#cfg d, YamlPath.segments p, #root d) of
           SOME (YamlCst.CstNode {footerComment = fc, ...}) => fc
         | NONE => NONE)

  fun editEntryTrivia (d : doc, p : YamlPath.path,
                       fEntry : YamlCst.cst_entry -> YamlCst.cst_entry,
                       fNode : YamlCst.cst_node -> YamlCst.cst_node) : doc =
    let
      val segs = YamlPath.segments p
      val cfg = #cfg d
    in
      case segs of
        [] => editContainerAt (d, p, fNode)
      | _ =>
          let
            val parentSegs = List.take (segs, List.length segs - 1)
            val lastSeg = List.last segs
            val parentPath = YamlPath.fromSegments parentSegs
          in
            editContainerAt (d, parentPath, fn parentN as YamlCst.CstNode {
                kind, rawSpan, indent, headerComment = phc, inlineComment = pic, footerComment = pfc, triviaDirty, ...
              } =>
              case kind of
                YamlCst.CstMap {anchor, tag, style, entries, span} =>
                  let
                    val found = ref false
                    val entries' =
                      List.map (fn e as YamlCst.CstEntry {keyNode, ...} =>
                        if (not (!found)) andalso keyMatches (cfg, keyNode, lastSeg) then
                          (found := true; fEntry e)
                        else e) entries
                    val () = if not (!found) then docError (YamlPos.Patch, "U013", "path not found for comment edit") else ()
                  in
                    YamlCst.CstNode {
                      kind = YamlCst.CstMap {anchor = anchor, tag = tag, style = style, entries = entries', span = span},
                      rawSpan = rawSpan, indent = indent,
                      headerComment = phc, inlineComment = pic, footerComment = pfc,
                      triviaDirty = triviaDirty, dirty = true
                    }
                  end
              | YamlCst.CstSeq {anchor, tag, style, items, span} =>
                  let
                    val idxOpt =
                      case lastSeg of
                        YamlPath.Index i => resolveSeqIndex (List.length items, i)
                      | YamlPath.Key s => (case Int.fromString s of SOME i => resolveSeqIndex (List.length items, i) | NONE => NONE)
                      | _ => NONE
                  in
                    case idxOpt of
                      NONE => docError (YamlPos.Patch, "U003", "sequence index out of bounds")
                    | SOME targetIdx =>
                        let
                          fun mapIdx (_, []) = []
                            | mapIdx (i, (it as YamlCst.CstItem {node, itemSpan, valSpan, ...}) :: xs) =
                                if i = targetIdx then
                                  YamlCst.CstItem {node = fNode node, itemSpan = itemSpan, valSpan = valSpan, dirty = true} :: xs
                                else it :: mapIdx (i + 1, xs)
                        in
                          YamlCst.CstNode {
                            kind = YamlCst.CstSeq {anchor = anchor, tag = tag, style = style, items = mapIdx (0, items), span = span},
                            rawSpan = rawSpan, indent = indent,
                            headerComment = phc, inlineComment = pic, footerComment = pfc,
                            triviaDirty = triviaDirty, dirty = true
                          }
                        end
                  end
              | _ =>
                  let val _ = parentN in
                    docError (YamlPos.Patch, "U013", "parent is not a collection")
                  end)
          end
    end

  fun setHeaderComment (d, p, cOpt) =
    editEntryTrivia (d, p,
      fn YamlCst.CstEntry {keyNode, valNode, entrySpan, keySpan, valSpan, inlineComment = ic, footerComment = fc, ...} =>
           YamlCst.CstEntry {
             keyNode = keyNode, valNode = valNode, entrySpan = entrySpan, keySpan = keySpan, valSpan = valSpan,
             headerComment = cOpt, inlineComment = ic, footerComment = fc, dirty = true
           },
      fn YamlCst.CstNode {kind, rawSpan, indent, inlineComment = ic, footerComment = fc, ...} =>
           YamlCst.CstNode {
             kind = kind, rawSpan = rawSpan, indent = indent,
             headerComment = cOpt, inlineComment = ic, footerComment = fc, triviaDirty = true, dirty = true
           })

  fun setInlineComment (d, p, cOpt) =
    editEntryTrivia (d, p,
      fn YamlCst.CstEntry {keyNode, valNode, entrySpan, keySpan, valSpan, headerComment = hc, footerComment = fc, ...} =>
           YamlCst.CstEntry {
             keyNode = keyNode, valNode = valNode, entrySpan = entrySpan, keySpan = keySpan, valSpan = valSpan,
             headerComment = hc, inlineComment = cOpt, footerComment = fc, dirty = true
           },
      fn YamlCst.CstNode {kind, rawSpan, indent, headerComment = hc, footerComment = fc, ...} =>
           YamlCst.CstNode {
             kind = kind, rawSpan = rawSpan, indent = indent,
             headerComment = hc, inlineComment = cOpt, footerComment = fc, triviaDirty = true, dirty = true
           })

  fun setFooterComment (d, p, cOpt) =
    editEntryTrivia (d, p,
      fn YamlCst.CstEntry {keyNode, valNode, entrySpan, keySpan, valSpan, headerComment = hc, inlineComment = ic, ...} =>
           YamlCst.CstEntry {
             keyNode = keyNode, valNode = valNode, entrySpan = entrySpan, keySpan = keySpan, valSpan = valSpan,
             headerComment = hc, inlineComment = ic, footerComment = cOpt, dirty = true
           },
      fn YamlCst.CstNode {kind, rawSpan, indent, headerComment = hc, inlineComment = ic, ...} =>
           YamlCst.CstNode {
             kind = kind, rawSpan = rawSpan, indent = indent,
             headerComment = hc, inlineComment = ic, footerComment = cOpt, triviaDirty = true, dirty = true
           })

  fun setScalarStyle (d, p, newStyle) =
    editContainerAt (d, p, fn YamlCst.CstNode {kind, indent, headerComment, inlineComment, footerComment, triviaDirty, ...} =>
      case kind of
        YamlCst.CstScalar {anchor, tag, value, chomp, span, ...} =>
          YamlCst.CstNode {
            kind = YamlCst.CstScalar {
              anchor = anchor, tag = tag, value = value, style = newStyle, chomp = chomp,
              plainImplicit = (newStyle = YamlSchema.Plain),
              quotedImplicit = (newStyle <> YamlSchema.Plain),
              span = span
            },
            rawSpan = NONE, indent = indent,
            headerComment = headerComment, inlineComment = inlineComment,
            footerComment = footerComment, triviaDirty = triviaDirty, dirty = true
          }
      | _ => docError (YamlPos.Patch, "U014", "setScalarStyle target is not a scalar"))

  fun setCollectionStyle (d, p, newStyle) =
    editContainerAt (d, p, fn YamlCst.CstNode {kind, indent, headerComment, inlineComment, footerComment, triviaDirty, ...} =>
      case kind of
        YamlCst.CstSeq {anchor, tag, items, span, ...} =>
          let
            val items' =
              List.map (fn YamlCst.CstItem {node, ...} =>
                YamlCst.CstItem {node = node, itemSpan = NONE, valSpan = NONE, dirty = true}) items
          in
            YamlCst.CstNode {
              kind = YamlCst.CstSeq {anchor = anchor, tag = tag, style = newStyle, items = items', span = span},
              rawSpan = NONE, indent = indent,
              headerComment = headerComment, inlineComment = inlineComment,
              footerComment = footerComment, triviaDirty = triviaDirty, dirty = true
            }
          end
      | YamlCst.CstMap {anchor, tag, entries, span, ...} =>
          let
            val entries' =
              List.map (fn YamlCst.CstEntry {keyNode, valNode, headerComment = hc, inlineComment = ic, footerComment = fc, ...} =>
                YamlCst.CstEntry {
                  keyNode = keyNode, valNode = valNode,
                  entrySpan = NONE, keySpan = NONE, valSpan = NONE,
                  headerComment = hc, inlineComment = ic, footerComment = fc, dirty = true
                }) entries
          in
            YamlCst.CstNode {
              kind = YamlCst.CstMap {anchor = anchor, tag = tag, style = newStyle, entries = entries', span = span},
              rawSpan = NONE, indent = indent,
              headerComment = headerComment, inlineComment = inlineComment,
              footerComment = footerComment, triviaDirty = triviaDirty, dirty = true
            }
          end
      | _ => docError (YamlPos.Patch, "U015", "setCollectionStyle target is not a collection"))

  fun setAnchor (d, p, ancOpt) =
    editContainerAt (d, p, fn n => setNodeAnchor (ancOpt, n))

  fun setTag (d, p, tagOpt) =
    editContainerAt (d, p, fn YamlCst.CstNode {kind, indent, headerComment, inlineComment, footerComment, triviaDirty, ...} =>
      let
        val kind' =
          case kind of
            YamlCst.CstScalar {anchor, value, style, chomp, span, ...} =>
              YamlCst.CstScalar {
                anchor = anchor, tag = tagOpt, value = value, style = style, chomp = chomp,
                plainImplicit = (not (isSome tagOpt) andalso style = YamlSchema.Plain),
                quotedImplicit = (not (isSome tagOpt) andalso style <> YamlSchema.Plain),
                span = span
              }
          | YamlCst.CstSeq {anchor, style, items, span, ...} =>
              YamlCst.CstSeq {anchor = anchor, tag = tagOpt, style = style, items = items, span = span}
          | YamlCst.CstMap {anchor, style, entries, span, ...} =>
              YamlCst.CstMap {anchor = anchor, tag = tagOpt, style = style, entries = entries, span = span}
          | YamlCst.CstAlias _ =>
              docError (YamlPos.Tag, "B104", "cannot attach tag directly to an alias node")
      in
        YamlCst.CstNode {
          kind = kind', rawSpan = NONE, indent = indent,
          headerComment = headerComment, inlineComment = inlineComment,
          footerComment = footerComment, triviaDirty = triviaDirty, dirty = true
        }
      end)

  (* ---- Rendering & atomic file persistence ---- *)

  fun toString (d : doc) : string = YamlCst.renderDoc d
  fun streamToString (strm : stream) : string = YamlCst.renderStream strm

  fun streamToBytes (strm : stream) : Word8Vector.vector =
    let
      val text = streamToString strm
      val encoded = Encoding.encodeString (#encoding strm, text)
      val bomPrefix =
        case #bom strm of
          SOME b => Encoding.bomBytes b
        | NONE => Word8Vector.fromList []
    in
      if Word8Vector.length bomPrefix = 0 then encoded
      else Word8Vector.concat [bomPrefix, encoded]
    end

  fun diffStats (strm : stream) : diff_stats = YamlCst.streamDiffStats strm

  fun writeFile (path : string) (strm : stream) : unit =
    YamlInternal.atomicWriteBytes (path, streamToBytes strm)

  fun updateFile (cfg : YamlConfig.config) (path : string) (f : stream -> stream) : diff_stats =
    let
      val orig = parseFile cfg path
      val updated = f orig
      val stats = diffStats updated
      val () =
        if #rewrittenNodes stats > 0 orelse #insertedNodes stats > 0
           orelse #deletedNodes stats > 0 orelse #dirty updated then
          writeFile path updated
        else ()
    in
      stats
    end
end
