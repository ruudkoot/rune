(* Lossless byte-span-preserving Concrete Syntax Tree (CST) & minimal-diff
   surgical patch engine for YamlDoc and YamlCursor (docs/plans/lib/yaml.md, M6/M7).

   Every parsed document retains the original UTF-8 `source` buffer and exact
   byte ranges for every untouched document, mapping entry, sequence item, and
   scalar. Rendering copies untouched slices verbatim (`toString (parse s) = s`),
   and only modified nodes synthesize indentation- and style-matched YAML while
   keeping sibling comments, blank lines, quotes, and inline comments intact. *)
structure YamlCst =
struct
  datatype anchor_policy =
      UpdateAnchorInPlace
    | DetachAlias
    | RejectDanglingAnchor
    | InlineBeforeDelete

  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenNodes : int,
    insertedNodes : int,
    deletedNodes : int
  }

  datatype cst_kind =
      CstScalar of YamlNode.scalar_data
    | CstAlias of {name : string, span : YamlPos.span}
    | CstSeq of {
        anchor : string option,
        tag : string option,
        style : YamlSchema.collection_style,
        items : cst_item list,
        span : YamlPos.span
      }
    | CstMap of {
        anchor : string option,
        tag : string option,
        style : YamlSchema.collection_style,
        entries : cst_entry list,
        span : YamlPos.span
      }

  and cst_node = CstNode of {
    kind : cst_kind,
    rawSpan : (int * int) option,  (* byte range in source when clean *)
    indent : int,
    headerComment : string option,
    inlineComment : string option,
    footerComment : string option,
    triviaDirty : bool,
    dirty : bool
  }

  and cst_item = CstItem of {
    node : cst_node,
    itemSpan : (int * int) option,  (* full line range from line start to end of item+comment+eol *)
    valSpan : (int * int) option,   (* value byte range in source *)
    dirty : bool
  }

  and cst_entry = CstEntry of {
    keyNode : cst_node,
    valNode : cst_node,
    entrySpan : (int * int) option, (* full line range from line start to end of entry+comment+eol *)
    keySpan : (int * int) option,
    valSpan : (int * int) option,
    headerComment : string option,
    inlineComment : string option,
    footerComment : string option,
    dirty : bool
  }

  type cst_doc = {
    source : string,
    cfg : YamlConfig.config,
    emitOpts : YamlConfig.emit_config,
    lineEnding : string,
    defaultIndent : int,
    version : YamlStream.version option,
    tags : YamlStream.tag_directive list,
    explicitStart : bool,
    explicitEnd : bool,
    docSpan : (int * int) option,   (* exact doc byte slice in source when clean *)
    headerSpan : (int * int) option,(* leading comments/directives/--- before root *)
    footerSpan : (int * int) option,(* trailing comments/... after root *)
    root : cst_node,
    inserted : int,
    deleted : int,
    dirty : bool
  }

  type cst_stream = {
    source : string,
    encoding : Encoding.scheme,
    bom : Encoding.bom option,
    cfg : YamlConfig.config,
    lineEnding : string,
    docs : cst_doc list,
    inserted : int,
    deleted : int,
    dirty : bool
  }

  fun patchError (cat, code, msg) =
    raise YamlPos.YamlError {
      category = cat,
      code = code,
      message = msg,
      span = YamlPos.emptySpan,
      context = NONE
    }

  (* ---- Source inspection helpers ---- *)

  fun detectLineEnding (src : string) : string =
    let
      val n = String.size src
      fun scan i =
        if i >= n then "\n"
        else if String.sub (src, i) = #"\r" andalso i + 1 < n andalso String.sub (src, i + 1) = #"\n" then
          "\r\n"
        else if String.sub (src, i) = #"\n" then "\n"
        else scan (i + 1)
    in
      scan 0
    end

  fun lineStartOf (src : string, off : int) : int =
    let
      val clamped = Int.max (0, Int.min (off, String.size src))
      fun back i =
        if i <= 0 then 0
        else if String.sub (src, i - 1) = #"\n" orelse String.sub (src, i - 1) = #"\r" then i
        else back (i - 1)
    in
      back clamped
    end

  fun lineEndWithBreak (src : string, off : int) : int =
    let
      val n = String.size src
      val clamped = Int.max (0, Int.min (off, n))
      fun fwd i =
        if i >= n then n
        else if String.sub (src, i) = #"\n" then i + 1
        else if String.sub (src, i) = #"\r" then
          if i + 1 < n andalso String.sub (src, i + 1) = #"\n" then i + 2 else i + 1
        else fwd (i + 1)
    in
      fwd clamped
    end

  fun lineEndNoBreak (src : string, off : int) : int =
    let
      val n = String.size src
      val clamped = Int.max (0, Int.min (off, n))
      fun fwd i =
        if i >= n then n
        else if String.sub (src, i) = #"\n" orelse String.sub (src, i) = #"\r" then i
        else fwd (i + 1)
    in
      fwd clamped
    end

  (* Extract an inline `# comment` on the same line after byte offset `afterOff` *)
  fun extractInlineComment (src : string, afterOff : int) : (string * int) option =
    let
      val eol = lineEndNoBreak (src, afterOff)
      fun scan i =
        if i >= eol then NONE
        else
          let val c = String.sub (src, i) in
            if c = #" " orelse c = #"\t" then scan (i + 1)
            else if c = #"#" then
              let
                val raw = String.substring (src, i + 1, eol - (i + 1))
                val trimmed =
                  if String.size raw > 0 andalso String.sub (raw, 0) = #" " then
                    String.extract (raw, 1, NONE)
                  else raw
              in
                SOME (trimmed, i)
              end
            else NONE
          end
    in
      scan afterOff
    end

  (* Extract contiguous comment block lines immediately preceding `lineStart` *)
  fun extractHeaderComment (src : string, lineStart : int) : (string * int) option =
    let
      fun prevLineBounds endOff =
        if endOff <= 0 then NONE
        else
          let
            val beforeBrk =
              if endOff >= 2 andalso String.sub (src, endOff - 1) = #"\n"
                 andalso String.sub (src, endOff - 2) = #"\r" then endOff - 2
              else if String.sub (src, endOff - 1) = #"\n" orelse String.sub (src, endOff - 1) = #"\r" then endOff - 1
              else endOff
            val startOff = lineStartOf (src, beforeBrk)
          in
            SOME (startOff, beforeBrk)
          end
      fun stripCommentLine (lo, hi) =
        let
          fun skipSp i =
            if i < hi andalso (String.sub (src, i) = #" " orelse String.sub (src, i) = #"\t") then
              skipSp (i + 1)
            else i
          val p = skipSp lo
        in
          if p < hi andalso String.sub (src, p) = #"#" then
            let
              val raw = String.substring (src, p + 1, hi - (p + 1))
              val clean =
                if String.size raw > 0 andalso String.sub (raw, 0) = #" " then
                  String.extract (raw, 1, NONE)
                else raw
            in
              SOME clean
            end
          else NONE
        end
      fun walkUp (curEnd, acc, earliest) =
        case prevLineBounds curEnd of
          NONE => (acc, earliest)
        | SOME (lo, hi) =>
            (case stripCommentLine (lo, hi) of
               SOME lineTxt => walkUp (lo, lineTxt :: acc, lo)
             | NONE => (acc, earliest))
      val (lines, earliest) = walkUp (lineStart, [], lineStart)
    in
      if null lines then NONE
      else SOME (String.concatWith "\n" lines, earliest)
    end

  fun slice (src : string, lo : int, hi : int) : string =
    let
      val n = String.size src
      val a = Int.max (0, Int.min (lo, n))
      val b = Int.max (a, Int.min (hi, n))
    in
      String.substring (src, a, b - a)
    end

  fun spanRange (sp : YamlPos.span) : int * int =
    (IntInf.toInt (#byteOffset (#startPos sp)), IntInf.toInt (#byteOffset (#endPos sp)))

  fun indentOfSpan (sp : YamlPos.span) : int =
    Int.max (0, #column (#startPos sp) - 1)

  (* ---- Building lossless CST from YamlNode + original source ---- *)

  fun buildNode (src : string, n : YamlNode.node) : cst_node =
    let
      val sp = YamlNode.spanOf n
      val (lo, hi) = spanRange sp
      val ind = indentOfSpan sp
      val inlineC =
        case n of
          YamlNode.Scalar _ => Option.map #1 (extractInlineComment (src, hi))
        | YamlNode.Alias _ => Option.map #1 (extractInlineComment (src, hi))
        | _ => NONE
      val hdrC = Option.map #1 (extractHeaderComment (src, lineStartOf (src, lo)))
    in
      case n of
        YamlNode.Scalar sc =>
          CstNode {
            kind = CstScalar sc,
            rawSpan = if hi >= lo andalso hi <= String.size src then SOME (lo, hi) else NONE,
            indent = ind,
            headerComment = hdrC,
            inlineComment = inlineC,
            footerComment = NONE,
            triviaDirty = false,
            dirty = false
          }
      | YamlNode.Alias a =>
          CstNode {
            kind = CstAlias a,
            rawSpan = if hi >= lo andalso hi <= String.size src then SOME (lo, hi) else NONE,
            indent = ind,
            headerComment = hdrC,
            inlineComment = inlineC,
            footerComment = NONE,
            triviaDirty = false,
            dirty = false
          }
      | YamlNode.Seq {anchor, tag, style, items, span} =>
          let
            val seqInd =
              case items of
                first :: _ =>
                  let
                    val fLo = IntInf.toInt (#byteOffset (#startPos (YamlNode.spanOf first)))
                    val lStart = lineStartOf (src, fLo)
                    fun findDash i =
                      if i < fLo andalso (String.sub (src, i) = #" " orelse String.sub (src, i) = #"\t") then
                        findDash (i + 1)
                      else i - lStart
                  in
                    case style of
                      YamlSchema.Block => findDash lStart
                    | YamlSchema.Flow => ind
                  end
              | [] => ind
            val builtItems = buildSeqItems (src, style, items, hi)
          in
            CstNode {
              kind = CstSeq {anchor = anchor, tag = tag, style = style, items = builtItems, span = span},
              rawSpan = if hi >= lo andalso hi <= String.size src then SOME (lo, hi) else NONE,
              indent = seqInd,
              headerComment = hdrC,
              inlineComment = NONE,
              footerComment = NONE,
              triviaDirty = false,
              dirty = false
            }
          end
      | YamlNode.Map {anchor, tag, style, entries, span} =>
          let
            val mapInd =
              case entries of
                first :: _ => indentOfSpan (YamlNode.spanOf (#key first))
              | [] => ind
            val builtEntries = buildMapEntries (src, style, entries, hi)
          in
            CstNode {
              kind = CstMap {anchor = anchor, tag = tag, style = style, entries = builtEntries, span = span},
              rawSpan = if hi >= lo andalso hi <= String.size src then SOME (lo, hi) else NONE,
              indent = mapInd,
              headerComment = hdrC,
              inlineComment = NONE,
              footerComment = NONE,
              triviaDirty = false,
              dirty = false
            }
          end
    end

  and buildSeqItems (src : string, style : YamlSchema.collection_style,
                     items : YamlNode.node list, seqEnd : int) : cst_item list =
    let
      fun buildOne (item, nextStartOpt) =
        let
          val cn = buildNode (src, item)
          val (vLo, vHi) = spanRange (YamlNode.spanOf item)
          val itemSpanOpt =
            case style of
              YamlSchema.Flow => SOME (vLo, vHi)
            | YamlSchema.Block =>
                let
                  val startLine = lineStartOf (src, vLo)
                  val endLine =
                    case nextStartOpt of
                      SOME nextLo => lineStartOf (src, nextLo)
                    | NONE =>
                        (* For the last item, stop at end of its last content line, not past outer BlockEnd *)
                        let
                          val lastEnd =
                            case cn of
                              CstNode {kind = CstMap {entries = _ :: _, ...}, ...} =>
                                (case List.last (case cn of CstNode {kind = CstMap {entries, ...}, ...} => entries | _ => []) of
                                   CstEntry {entrySpan = SOME (_, eh), ...} => eh
                                 | _ => lineEndWithBreak (src, vHi))
                            | CstNode {kind = CstSeq {items = _ :: _, ...}, ...} =>
                                (case List.last (case cn of CstNode {kind = CstSeq {items, ...}, ...} => items | _ => []) of
                                   CstItem {itemSpan = SOME (_, ih), ...} => ih
                                 | _ => lineEndWithBreak (src, vHi))
                            | _ => lineEndWithBreak (src, vHi)
                        in
                          Int.min (String.size src, Int.max (startLine, lastEnd))
                        end
                in
                  SOME (startLine, Int.max (startLine, endLine))
                end
        in
          CstItem {
            node = cn,
            itemSpan = itemSpanOpt,
            valSpan = SOME (vLo, vHi),
            dirty = false
          }
        end
      val _ = seqEnd
      fun loop [] = []
        | loop [x] = [buildOne (x, NONE)]
        | loop (x :: y :: rest) =
            let val nextLo = IntInf.toInt (#byteOffset (#startPos (YamlNode.spanOf y))) in
              buildOne (x, SOME nextLo) :: loop (y :: rest)
            end
    in
      loop items
    end

  and buildMapEntries (src : string, style : YamlSchema.collection_style,
                       entries : YamlNode.map_entry list, mapEnd : int) : cst_entry list =
    let
      fun lastChildEnd (cn : cst_node, fallbackHi : int) : int =
        case cn of
          CstNode {kind = CstMap {style = YamlSchema.Block, entries = es as (_ :: _), ...}, ...} =>
            (case List.last es of
               CstEntry {entrySpan = SOME (_, eh), ...} => eh
             | _ => lineEndWithBreak (src, fallbackHi))
        | CstNode {kind = CstSeq {style = YamlSchema.Block, items = its as (_ :: _), ...}, ...} =>
            (case List.last its of
               CstItem {itemSpan = SOME (_, ih), ...} => ih
             | _ => lineEndWithBreak (src, fallbackHi))
        | _ => lineEndWithBreak (src, fallbackHi)

      fun buildOne ({key, value}, nextKeyStartOpt) =
        let
          val kn = buildNode (src, key)
          val vn = buildNode (src, value)
          val (kLo, kHi) = spanRange (YamlNode.spanOf key)
          val (vLo, vHi) = spanRange (YamlNode.spanOf value)
          val startLine = lineStartOf (src, kLo)
          val hdrOpt = extractHeaderComment (src, startLine)
          val inlineOpt = Option.map #1 (extractInlineComment (src, vHi))
          val entryStart =
            case style of
              YamlSchema.Flow => kLo
            | YamlSchema.Block =>
                (case hdrOpt of SOME (_, hdrLo) => hdrLo | NONE => startLine)
          val bodyEnd =
            case style of
              YamlSchema.Flow => vHi
            | YamlSchema.Block =>
                (case vn of
                   CstNode {kind = CstMap {style = YamlSchema.Block, entries = _ :: _, ...}, ...} =>
                     Int.min (String.size src, Int.max (vLo, lastChildEnd (vn, Int.max (kHi, vHi))))
                 | CstNode {kind = CstSeq {style = YamlSchema.Block, items = _ :: _, ...}, ...} =>
                     Int.min (String.size src, Int.max (vLo, lastChildEnd (vn, Int.max (kHi, vHi))))
                 | _ => vHi)
          val entryEnd =
            case style of
              YamlSchema.Flow => vHi
            | YamlSchema.Block =>
                (case nextKeyStartOpt of
                   SOME nextKLo =>
                     let
                       val nextLineStart = lineStartOf (src, nextKLo)
                       val nextBound =
                         case extractHeaderComment (src, nextLineStart) of
                           SOME (_, hLo) => hLo
                         | NONE => nextLineStart
                     in
                       Int.max (entryStart, nextBound)
                     end
                 | NONE =>
                     Int.min (String.size src, Int.max (entryStart, lastChildEnd (vn, Int.max (kHi, vHi)))))
        in
          CstEntry {
            keyNode = kn,
            valNode = vn,
            entrySpan = SOME (entryStart, Int.max (entryStart, entryEnd)),
            keySpan = SOME (kLo, kHi),
            valSpan = SOME (vLo, Int.min (Int.max (entryStart, entryEnd), bodyEnd)),
            headerComment = Option.map #1 hdrOpt,
            inlineComment = inlineOpt,
            footerComment = NONE,
            dirty = false
          }
        end
      val _ = mapEnd
      fun loop [] = []
        | loop [e] = [buildOne (e, NONE)]
        | loop (e1 :: e2 :: rest) =
            let val nextLo = IntInf.toInt (#byteOffset (#startPos (YamlNode.spanOf (#key e2)))) in
              buildOne (e1, SOME nextLo) :: loop (e2 :: rest)
            end
    in
      loop entries
    end

  fun detectDefaultIndent (n : cst_node) : int =
    let
      fun isBlockCollection (CstNode {kind, ...}) =
        case kind of
          CstMap {style = YamlSchema.Block, entries = _ :: _, ...} => true
        | CstSeq {style = YamlSchema.Block, items = _ :: _, ...} => true
        | _ => false

      fun find (CstNode {kind, indent, ...}) =
        case kind of
          CstMap {style = YamlSchema.Block, entries, ...} =>
            let
              fun scan [] = NONE
                | scan (CstEntry {valNode = vn as CstNode {indent = vInd, ...}, ...} :: rest) =
                    if isBlockCollection vn andalso vInd > indent then SOME (vInd - indent)
                    else (case find vn of SOME d => SOME d | NONE => scan rest)
            in scan entries end
        | CstSeq {style = YamlSchema.Block, items, ...} =>
            let
              fun scan [] = NONE
                | scan (CstItem {node = it as CstNode {indent = iInd, ...}, ...} :: rest) =
                    if isBlockCollection it andalso iInd > indent then SOME (iInd - indent)
                    else (case find it of SOME d => SOME d | NONE => scan rest)
            in scan items end
        | _ => NONE
    in
      case find n of
        SOME d => Int.max (1, Int.min (8, d))
      | NONE => 2
    end

  (* Build full multi-document lossless stream from source text + YamlNode.stream *)
  fun fromSource (cfg : YamlConfig.config, src : string, enc : Encoding.scheme,
                  bom : Encoding.bom option, nodeStream : YamlNode.stream) : cst_stream =
    let
      val eol = detectLineEnding src
      val n = String.size src
      val docs = #documents nodeStream

      fun buildDocs ([], _, acc) = List.rev acc
        | buildDocs (d :: rest, prevEnd, acc) =
            let
              val (dLo, dHi) = spanRange (#span d)
              val (rLo, rHi) = spanRange (YamlNode.spanOf (#root d))
              val thisStart = prevEnd
              val thisEnd =
                case rest of
                  [] => n
                | nextD :: _ =>
                    let val (nextLo, _) = spanRange (#span nextD) in
                      lineStartOf (src, nextLo)
                    end
              val rootCst = buildNode (src, #root d)
              val defInd = detectDefaultIndent rootCst
              val emitOpts : YamlConfig.emit_config = {
                indent = defInd,
                width = 80,
                canonical = false,
                explicitStart = #explicitStart d,
                explicitEnd = #explicitEnd d,
                flowLevel = NONE,
                safeForYaml11 = true,
                sortKeys = false,
                lineEnding = eol,
                encoding = enc
              }
              val hdrEnd =
                case #root d of
                  YamlNode.Map {style = YamlSchema.Block, entries = first :: _, ...} =>
                    let val fl = lineStartOf (src, IntInf.toInt (#byteOffset (#startPos (YamlNode.spanOf (#key first))))) in
                      case extractHeaderComment (src, fl) of
                        SOME (_, hLo) => Int.max (thisStart, hLo)
                      | NONE => Int.max (thisStart, fl)
                    end
                | YamlNode.Seq {style = YamlSchema.Block, items = first :: _, ...} =>
                    Int.max (thisStart, lineStartOf (src, IntInf.toInt (#byteOffset (#startPos (YamlNode.spanOf first)))))
                | _ => Int.max (thisStart, rLo)
              val ftrStart =
                case rootCst of
                  CstNode {kind = CstMap {style = YamlSchema.Block, entries = es as (_ :: _), ...}, ...} =>
                    (case List.last es of
                       CstEntry {entrySpan = SOME (_, eh), ...} => Int.min (thisEnd, eh)
                     | _ => Int.min (thisEnd, lineEndWithBreak (src, Int.max (rHi, dHi))))
                | CstNode {kind = CstSeq {style = YamlSchema.Block, items = its as (_ :: _), ...}, ...} =>
                    (case List.last its of
                       CstItem {itemSpan = SOME (_, ih), ...} => Int.min (thisEnd, ih)
                     | _ => Int.min (thisEnd, lineEndWithBreak (src, Int.max (rHi, dHi))))
                | _ => Int.min (thisEnd, Int.max (rHi, dLo))
              val cdoc : cst_doc = {
                source = src,
                cfg = cfg,
                emitOpts = emitOpts,
                lineEnding = eol,
                defaultIndent = defInd,
                version = #version d,
                tags = #tags d,
                explicitStart = #explicitStart d,
                explicitEnd = #explicitEnd d,
                docSpan = SOME (thisStart, thisEnd),
                headerSpan = SOME (thisStart, Int.min (thisEnd, hdrEnd)),
                footerSpan = SOME (Int.min (thisEnd, ftrStart), thisEnd),
                root = rootCst,
                inserted = 0,
                deleted = 0,
                dirty = false
              }
            in
              buildDocs (rest, thisEnd, cdoc :: acc)
            end
      val builtDocs =
        if null docs then
          let
            val emptyRoot = CstNode {
              kind = CstScalar {
                anchor = NONE, tag = NONE, value = "", style = YamlSchema.Plain,
                chomp = YamlSchema.Clip, plainImplicit = true, quotedImplicit = false,
                span = YamlPos.emptySpan
              },
              rawSpan = SOME (0, n), indent = 0,
              headerComment = NONE, inlineComment = NONE, footerComment = NONE,
              triviaDirty = false, dirty = false
            }
          in
            [{
              source = src, cfg = cfg, emitOpts = YamlConfig.defaultEmit,
              lineEnding = eol, defaultIndent = 2,
              version = NONE, tags = [], explicitStart = false, explicitEnd = false,
              docSpan = SOME (0, n), headerSpan = SOME (0, 0), footerSpan = SOME (n, n),
              root = emptyRoot, inserted = 0, deleted = 0, dirty = false
            }]
          end
        else buildDocs (docs, 0, [])
    in
      {
        source = src,
        encoding = enc,
        bom = bom,
        cfg = cfg,
        lineEnding = eol,
        docs = builtDocs,
        inserted = 0,
        deleted = 0,
        dirty = false
      }
    end

  fun freshCstFromNode (opts : YamlConfig.emit_config, indent : int, n : YamlNode.node) : cst_node =
    let val step = Int.max (1, #indent opts) in
      case n of
        YamlNode.Scalar sc =>
          CstNode {
            kind = CstScalar sc, rawSpan = NONE, indent = indent,
            headerComment = NONE, inlineComment = NONE, footerComment = NONE,
            triviaDirty = false, dirty = true
          }
      | YamlNode.Alias a =>
          CstNode {
            kind = CstAlias a, rawSpan = NONE, indent = indent,
            headerComment = NONE, inlineComment = NONE, footerComment = NONE,
            triviaDirty = false, dirty = true
          }
      | YamlNode.Seq {anchor, tag, style, items, span} =>
          CstNode {
            kind = CstSeq {
              anchor = anchor, tag = tag, style = style, span = span,
              items = List.map (fn it =>
                CstItem {
                  node = freshCstFromNode (opts, indent + step, it),
                  itemSpan = NONE, valSpan = NONE, dirty = true
                }) items
            },
            rawSpan = NONE, indent = indent,
            headerComment = NONE, inlineComment = NONE, footerComment = NONE,
            triviaDirty = false, dirty = true
          }
      | YamlNode.Map {anchor, tag, style, entries, span} =>
          CstNode {
            kind = CstMap {
              anchor = anchor, tag = tag, style = style, span = span,
              entries = List.map (fn {key, value} =>
                CstEntry {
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

  fun freshCstFromValue (opts : YamlConfig.emit_config, indent : int, v : Yaml.value) : cst_node =
    freshCstFromNode (opts, indent, Yaml.toNode v)

  fun mkFreshEntry (opts : YamlConfig.emit_config, mapIndent : int, kNode : YamlNode.node, vNode : YamlNode.node) : cst_entry =
    CstEntry {
      keyNode = freshCstFromNode (opts, mapIndent, kNode),
      valNode = freshCstFromNode (opts, mapIndent + Int.max (1, #indent opts), vNode),
      entrySpan = NONE, keySpan = NONE, valSpan = NONE,
      headerComment = NONE, inlineComment = NONE, footerComment = NONE,
      dirty = true
    }

  fun fromNodeFresh (opts : YamlConfig.emit_config, ndoc : YamlNode.document) : cst_doc =
    {
      source = "",
      cfg = YamlConfig.default,
      emitOpts = opts,
      lineEnding = #lineEnding opts,
      defaultIndent = Int.max (1, #indent opts),
      version = #version ndoc,
      tags = #tags ndoc,
      explicitStart = #explicitStart ndoc,
      explicitEnd = #explicitEnd ndoc,
      docSpan = NONE,
      headerSpan = NONE,
      footerSpan = NONE,
      root = freshCstFromNode (opts, 0, #root ndoc),
      inserted = 0,
      deleted = 0,
      dirty = true
    }

  (* ---- Projection back to YamlNode ---- *)

  fun cstToNode (CstNode {kind, ...}) : YamlNode.node =
    case kind of
      CstScalar sc => YamlNode.Scalar sc
    | CstAlias a => YamlNode.Alias a
    | CstSeq {anchor, tag, style, items, span} =>
        YamlNode.Seq {
          anchor = anchor, tag = tag, style = style, span = span,
          items = List.map (fn CstItem {node, ...} => cstToNode node) items
        }
    | CstMap {anchor, tag, style, entries, span} =>
        YamlNode.Map {
          anchor = anchor, tag = tag, style = style, span = span,
          entries = List.map (fn CstEntry {keyNode, valNode, ...} =>
            {key = cstToNode keyNode, value = cstToNode valNode}) entries
        }

  fun docToNodeDoc (d : cst_doc) : YamlNode.document = {
    version = #version d,
    tags = #tags d,
    explicitStart = #explicitStart d,
    explicitEnd = #explicitEnd d,
    root = cstToNode (#root d),
    span = YamlNode.spanOf (cstToNode (#root d))
  }

  (* ---- Minimal-Diff Surgical Rendering ---- *)

  fun spaces n = if n <= 0 then "" else CharVector.tabulate (n, fn _ => #" ")

  fun formatCommentBlock (indent : int, eol : string, c : string) : string =
    let
      val lines = String.fields (fn ch => ch = #"\n") c
      val pref = spaces indent
      fun fmtLine l =
        if String.size l = 0 then pref ^ "#" ^ eol
        else pref ^ "# " ^ l ^ eol
    in
      String.concat (List.map fmtLine lines)
    end

  fun formatInlineSuffix (cOpt : string option) : string =
    case cOpt of
      NONE => ""
    | SOME c => if String.size c = 0 then "  #" else "  # " ^ c

  fun isBlockScalarNode (CstNode {kind, ...}) : bool =
    case kind of
      CstScalar {value, style, ...} =>
        (case style of
           YamlSchema.Literal => YamlEmitter.canLiteralBlock value
         | YamlSchema.Folded => YamlEmitter.canLiteralBlock value
         | YamlSchema.Plain =>
             CharVector.exists (fn c => c = #"\n") value
             andalso YamlEmitter.canLiteralBlock value
         | YamlSchema.DoubleQuoted => false
         | YamlSchema.SingleQuoted => false)
    | _ => false

  fun isSimpleScalarNode (n as CstNode {kind, ...}) : bool =
    case kind of
      CstScalar _ => not (isBlockScalarNode n)
    | CstAlias _ => true
    | _ => false

  fun isSimpleKeyNode (n as CstNode {kind, ...}) : bool =
    case kind of
      CstScalar {value, ...} => not (isBlockScalarNode n) andalso String.size value <= 900
    | CstAlias _ => true
    | _ => false

  fun isEmptyCollection (CstNode {kind, ...}) : bool =
    case kind of
      CstSeq {items = [], ...} => true
    | CstMap {entries = [], ...} => true
    | _ => false

  fun isFlowCollection (CstNode {kind, ...}) : bool =
    case kind of
      CstSeq {style = YamlSchema.Flow, ...} => true
    | CstMap {style = YamlSchema.Flow, ...} => true
    | _ => false

  fun isInlineValue (n : cst_node) : bool =
    isSimpleScalarNode n orelse isEmptyCollection n orelse isFlowCollection n

  fun attachHeaderInlineComment (rendered : string, eol : string, cOpt : string option) : string =
    case cOpt of
      NONE => rendered
    | SOME _ =>
        let
          val suffix = formatInlineSuffix cOpt
          val n = String.size rendered
          fun findNl i =
            if i >= n then NONE
            else if String.sub (rendered, i) = #"\n" then SOME i
            else if String.sub (rendered, i) = #"\r" then SOME i
            else findNl (i + 1)
          val _ = eol
        in
          case findNl 0 of
            SOME nlIdx =>
              String.substring (rendered, 0, nlIdx) ^ suffix ^ String.extract (rendered, nlIdx, NONE)
          | NONE => rendered ^ suffix
        end

  fun renderFreshNode (opts : YamlConfig.emit_config, indent : int, inFlow : bool,
                       CstNode {kind, ...}) : string =
    let
      val eol = #lineEnding opts
      val step = Int.max (1, #indent opts)
    in
      case kind of
        CstAlias {name, ...} => "*" ^ name
      | CstScalar {anchor, tag, value, style, plainImplicit, ...} =>
          let
            val props = YamlEmitter.formatProps (anchor, tag)
            val body = YamlEmitter.formatScalar (opts, inFlow, indent, style, value, plainImplicit, tag)
          in
            if String.size props > 0 then props ^ " " ^ body else body
          end
      | CstSeq {anchor, tag, style, items, ...} =>
          let
            val props = YamlEmitter.formatProps (anchor, tag)
            val useFlow = inFlow orelse style = YamlSchema.Flow orelse null items
          in
            if useFlow then
              let
                val inner = String.concatWith ", "
                  (List.map (fn CstItem {node, ...} => renderFreshNode (opts, indent, true, node)) items)
                val body = "[" ^ inner ^ "]"
              in
                if String.size props > 0 then props ^ " " ^ body else body
              end
            else
              let
                val cb = CharBuf.new 64
                val () = if String.size props > 0 then CharBuf.pushString (cb, spaces indent ^ props ^ eol) else ()
                fun emitItem (idx, CstItem {node = itemN as CstNode {headerComment, inlineComment, ...}, ...}) =
                  (if idx > 0 then CharBuf.pushString (cb, eol) else ();
                   (case headerComment of
                      SOME hc => CharBuf.pushString (cb, formatCommentBlock (indent, eol, hc))
                    | NONE => ());
                   CharBuf.pushString (cb, spaces indent ^ "-");
                   if isInlineValue itemN then
                     (CharBuf.pushString (cb, " ");
                      CharBuf.pushString (cb, renderFreshNode (opts, indent, false, itemN));
                      CharBuf.pushString (cb, formatInlineSuffix inlineComment))
                   else if isBlockScalarNode itemN then
                     (CharBuf.pushString (cb, " ");
                      CharBuf.pushString (cb, attachHeaderInlineComment (renderFreshNode (opts, indent, false, itemN), eol, inlineComment)))
                   else
                     (CharBuf.pushString (cb, eol);
                      CharBuf.pushString (cb, renderFreshNode (opts, indent + step, false, itemN))))
                fun loop (_, []) = ()
                  | loop (i, x :: xs) = (emitItem (i, x); loop (i + 1, xs))
                val () = loop (0, items)
              in
                CharBuf.toString cb
              end
          end
      | CstMap {anchor, tag, style, entries, ...} =>
          let
            val props = YamlEmitter.formatProps (anchor, tag)
            val useFlow = inFlow orelse style = YamlSchema.Flow orelse null entries
          in
            if useFlow then
              let
                val inner = String.concatWith ", "
                  (List.map (fn CstEntry {keyNode, valNode, ...} =>
                     renderFreshNode (opts, indent, true, keyNode) ^ ": "
                     ^ renderFreshNode (opts, indent, true, valNode)) entries)
                val body = "{" ^ inner ^ "}"
              in
                if String.size props > 0 then props ^ " " ^ body else body
              end
            else
              let
                val cb = CharBuf.new 64
                val () = if String.size props > 0 then CharBuf.pushString (cb, spaces indent ^ props ^ eol) else ()
                fun emitEntry (idx, CstEntry {keyNode, valNode, headerComment, inlineComment, footerComment, ...}) =
                  (if idx > 0 then CharBuf.pushString (cb, eol) else ();
                   (case headerComment of
                      SOME hc => CharBuf.pushString (cb, formatCommentBlock (indent, eol, hc))
                    | NONE => ());
                   if isSimpleKeyNode keyNode then
                     (CharBuf.pushString (cb, spaces indent);
                      CharBuf.pushString (cb, renderFreshNode (opts, indent, true, keyNode));
                      CharBuf.pushString (cb, ":"))
                   else
                     (CharBuf.pushString (cb, spaces indent ^ "? " ^ renderFreshNode (opts, indent + step, true, keyNode) ^ eol);
                      CharBuf.pushString (cb, spaces indent ^ ":"));
                   if isInlineValue valNode then
                     (CharBuf.pushString (cb, " ");
                      CharBuf.pushString (cb, renderFreshNode (opts, indent, false, valNode));
                      CharBuf.pushString (cb, formatInlineSuffix inlineComment))
                   else if isBlockScalarNode valNode then
                     (CharBuf.pushString (cb, " ");
                      CharBuf.pushString (cb, attachHeaderInlineComment (renderFreshNode (opts, indent, false, valNode), eol, inlineComment)))
                   else
                     (CharBuf.pushString (cb, formatInlineSuffix inlineComment);
                      CharBuf.pushString (cb, eol);
                      CharBuf.pushString (cb, renderFreshNode (opts, indent + step, false, valNode)));
                   (case footerComment of
                      SOME fc => CharBuf.pushString (cb, eol ^ formatCommentBlock (indent, eol, fc))
                    | NONE => ()))
                fun loop (_, []) = ()
                  | loop (i, x :: xs) = (emitEntry (i, x); loop (i + 1, xs))
                val () = loop (0, entries)
              in
                CharBuf.toString cb
              end
          end
    end

  fun renderDocWithStats (d : cst_doc) : string * int * int =
    let
      val src = #source d
      val eol = #lineEnding d
      val opts = #emitOpts d
      val preserved = ref 0
      val rewritten = ref 0

      fun emitPreserved (lo, hi) =
        let val s = slice (src, lo, hi) in
          preserved := !preserved + String.size s;
          s
        end

      fun propsOf (CstNode {kind, ...}) : string =
        case kind of
          CstMap {anchor, tag, ...} => YamlEmitter.formatProps (anchor, tag)
        | CstSeq {anchor, tag, ...} => YamlEmitter.formatProps (anchor, tag)
        | _ => ""

      fun renderNode (indent : int, inFlow : bool, n as CstNode {kind, rawSpan, dirty, triviaDirty, ...}) : string =
        if not dirty andalso not triviaDirty then
          case rawSpan of
            SOME (lo, hi) => emitPreserved (lo, hi)
          | NONE => (rewritten := !rewritten + 1; renderFreshNode (opts, indent, inFlow, n))
        else
          case kind of
            CstMap {style = YamlSchema.Block, entries = _ :: _, ...} =>
              renderBlockMap (indent, entriesOf kind)
          | CstSeq {style = YamlSchema.Block, items = _ :: _, ...} =>
              renderBlockSeq (indent, itemsOf kind)
          | _ =>
              (rewritten := !rewritten + 1; renderFreshNode (opts, indent, inFlow, n))

      and entriesOf (CstMap {entries, ...}) = entries
        | entriesOf _ = []

      and itemsOf (CstSeq {items, ...}) = items
        | itemsOf _ = []

      and willPreserveEntryPrefix (CstEntry {
            keyNode, valNode, entrySpan, keySpan, valSpan, dirty, ...
          }) : int option =
        let
          val CstNode {dirty = kDirty, triviaDirty = kTDirty, ...} = keyNode
          val CstNode {rawSpan = vRawSpan, dirty = vDirty, triviaDirty = vTDirty, ...} = valNode
        in
          if not dirty andalso not kDirty andalso not vDirty andalso not kTDirty andalso not vTDirty then
            Option.map #1 entrySpan
          else
            case (entrySpan, keySpan, valSpan, dirty, kDirty, vDirty, kTDirty, vTDirty) of
              (SOME (eLo, eHi), SOME (kLo, _), SOME (vLo, vHi), false, false, true, false, false) =>
                let val keyLineEnd = lineEndWithBreak (src, lineStartOf (src, kLo)) in
                  if vLo >= eLo andalso vHi <= eHi andalso vLo < keyLineEnd andalso isInlineValue valNode then
                    SOME eLo
                  else if vLo >= eLo andalso vHi <= eHi andalso isSome vRawSpan andalso not (isBlockScalarNode valNode) then
                    let
                      val firstChildStart =
                        case valNode of
                          CstNode {kind = CstMap {style = YamlSchema.Block, entries = CstEntry {entrySpan = SOME (cLo, _), ...} :: _, ...}, ...} => cLo
                        | CstNode {kind = CstSeq {style = YamlSchema.Block, items = CstItem {itemSpan = SOME (cLo, _), ...} :: _, ...}, ...} => cLo
                        | _ => lineStartOf (src, vLo)
                    in
                      if firstChildStart >= keyLineEnd andalso firstChildStart >= eLo then SOME eLo
                      else NONE
                    end
                  else NONE
                end
            | (SOME (eLo, eHi), SOME (kLo, kHi), SOME _, true, true, false, false, false) =>
                if kLo >= eLo andalso kHi <= eHi andalso isSimpleKeyNode keyNode then SOME eLo
                else NONE
            | _ => NONE
        end

      and patchInlineSpan (eLo : int, eHi : int, vLo : int, vHi : int, newVal : string) : string =
        let
          val prefix = emitPreserved (eLo, vLo)
          val suffix = emitPreserved (vHi, eHi)
          val needSpace =
            vLo = vHi
            andalso String.size prefix > 0
            andalso let val lastC = String.sub (prefix, String.size prefix - 1) in
                      lastC <> #" " andalso lastC <> #"\t"
                    end
          val valEndedWithBreak =
            vHi > vLo andalso vHi <= String.size src
            andalso (String.sub (src, vHi - 1) = #"\n" orelse String.sub (src, vHi - 1) = #"\r")
          val entryEndedWithBreak =
            eHi > eLo andalso eHi <= String.size src
            andalso (String.sub (src, eHi - 1) = #"\n" orelse String.sub (src, eHi - 1) = #"\r")
          val sepAfterVal =
            if valEndedWithBreak orelse (String.size suffix = 0 andalso entryEndedWithBreak) then eol
            else ""
        in
          if needSpace then prefix ^ " " ^ newVal ^ sepAfterVal ^ suffix
          else prefix ^ newVal ^ sepAfterVal ^ suffix
        end

      and renderBlockEntry (indent : int, e as CstEntry {
            keyNode, valNode, entrySpan, keySpan, valSpan, dirty, ...
          }) : string =
        let
          val CstNode {dirty = kDirty, triviaDirty = kTDirty, ...} = keyNode
          val CstNode {rawSpan = vRawSpan, dirty = vDirty, triviaDirty = vTDirty, ...} = valNode
        in
          if not dirty andalso not kDirty andalso not vDirty andalso not kTDirty andalso not vTDirty then
            case entrySpan of
              SOME (lo, hi) => emitPreserved (lo, hi)
            | NONE => renderFreshEntry (indent, e)
          else
            (* Surgical single-token patch when only inline value OR only key changed on a clean entry! *)
            case (entrySpan, keySpan, valSpan, dirty, kDirty, vDirty, kTDirty, vTDirty) of
              (SOME (eLo, eHi), SOME (kLo, _), SOME (vLo, vHi), false, false, true, false, false) =>
                let val keyLineEnd = lineEndWithBreak (src, lineStartOf (src, kLo)) in
                  if vLo >= eLo andalso vHi <= eHi andalso vLo < keyLineEnd andalso isInlineValue valNode then
                    let
                      val newVal = (rewritten := !rewritten + 1; renderFreshNode (opts, indent, false, valNode))
                    in
                      patchInlineSpan (eLo, eHi, vLo, vHi, newVal)
                    end
                  else if vLo >= eLo andalso vHi <= eHi andalso isSome vRawSpan andalso not (isBlockScalarNode valNode) then
                    (* Recursive surgical patch into nested block collection! *)
                    let
                      val firstChildStart =
                        case valNode of
                          CstNode {kind = CstMap {style = YamlSchema.Block, entries = CstEntry {entrySpan = SOME (cLo, _), ...} :: _, ...}, ...} => cLo
                        | CstNode {kind = CstSeq {style = YamlSchema.Block, items = CstItem {itemSpan = SOME (cLo, _), ...} :: _, ...}, ...} => cLo
                        | _ => lineStartOf (src, vLo)
                      val CstNode {indent = vInd, ...} = valNode
                    in
                      if firstChildStart >= keyLineEnd andalso firstChildStart >= eLo then
                        let
                          val prefix = emitPreserved (eLo, firstChildStart)
                          val body = renderNode (vInd, false, valNode)
                          val bodyWithNl =
                            if String.size body > 0 andalso String.sub (body, String.size body - 1) = #"\n" then body
                            else body ^ eol
                          val trailing =
                            if vHi > firstChildStart andalso vHi < eHi then emitPreserved (vHi, eHi)
                            else ""
                        in
                          prefix ^ bodyWithNl ^ trailing
                        end
                      else
                        renderFreshEntry (indent, e)
                    end
                  else renderFreshEntry (indent, e)
                end
            | (SOME (eLo, eHi), SOME (kLo, kHi), SOME _, true, true, false, false, false) =>
                (* Surgical renameKey on an otherwise clean entry! *)
                if kLo >= eLo andalso kHi <= eHi andalso isSimpleKeyNode keyNode then
                  let
                    val prefix = emitPreserved (eLo, kLo)
                    val newKey = (rewritten := !rewritten + 1; renderFreshNode (opts, indent, true, keyNode))
                    val suffix = emitPreserved (kHi, eHi)
                  in
                    prefix ^ newKey ^ suffix
                  end
                else renderFreshEntry (indent, e)
            | _ => renderFreshEntry (indent, e)
        end

      and renderFreshEntry (indent : int, CstEntry {
            keyNode, valNode, entrySpan, valSpan, headerComment, inlineComment, footerComment, ...
          }) : string =
        let
          val () = rewritten := !rewritten + 1
          val step = Int.max (1, #indent opts)
          val cb = CharBuf.new 64
          val () =
            case headerComment of
              SOME hc => CharBuf.pushString (cb, formatCommentBlock (indent, eol, hc))
            | NONE => ()
          val () =
            if isSimpleKeyNode keyNode then
              (CharBuf.pushString (cb, spaces indent);
               CharBuf.pushString (cb, renderFreshNode (opts, indent, true, keyNode));
               CharBuf.pushString (cb, ":"))
            else
              (CharBuf.pushString (cb, spaces indent ^ "? " ^ renderFreshNode (opts, indent + step, true, keyNode) ^ eol);
               CharBuf.pushString (cb, spaces indent ^ ":"))
          val () =
            if isInlineValue valNode then
              (CharBuf.pushString (cb, " ");
               CharBuf.pushString (cb, renderFreshNode (opts, indent, false, valNode));
               CharBuf.pushString (cb, formatInlineSuffix inlineComment);
               CharBuf.pushString (cb, eol))
            else if isBlockScalarNode valNode then
              (CharBuf.pushString (cb, " ");
               CharBuf.pushString (cb, attachHeaderInlineComment (renderFreshNode (opts, indent, false, valNode), eol, inlineComment));
               CharBuf.pushString (cb, eol))
            else
              let
                val props = propsOf valNode
                val () = if String.size props > 0 then CharBuf.pushString (cb, " " ^ props) else ()
                val () = CharBuf.pushString (cb, formatInlineSuffix inlineComment)
                val () = CharBuf.pushString (cb, eol)
                val childInd =
                  case valNode of
                    CstNode {indent = vInd, kind = CstMap {style = YamlSchema.Block, entries, ...}, ...} =>
                      if vInd > indent andalso List.exists (fn CstEntry {entrySpan, ...} => isSome entrySpan) entries then vInd
                      else indent + step
                  | CstNode {indent = vInd, kind = CstSeq {style = YamlSchema.Block, items, ...}, ...} =>
                      if vInd > indent andalso List.exists (fn CstItem {itemSpan, ...} => isSome itemSpan) items then vInd
                      else indent + step
                  | _ => indent + step
                val body = renderNode (childInd, false, valNode)
              in
                CharBuf.pushString (cb, body);
                if String.size body = 0 orelse String.sub (body, String.size body - 1) <> #"\n" then
                  CharBuf.pushString (cb, eol)
                else ()
              end
          val () =
            case footerComment of
              SOME fc => CharBuf.pushString (cb, formatCommentBlock (indent, eol, fc))
            | NONE => ()
          (* Preserve trailing blank lines / inter-entry comments if entry had clean span *)
          val () =
            case (entrySpan, valSpan) of
              (SOME (_, eHi), SOME (_, vHi)) =>
                let
                  val tailLo =
                    if vHi > 0 andalso vHi <= String.size src
                       andalso (String.sub (src, vHi - 1) = #"\n" orelse String.sub (src, vHi - 1) = #"\r") then
                      vHi
                    else
                      lineEndWithBreak (src, vHi)
                in
                  if tailLo < eHi then CharBuf.pushString (cb, emitPreserved (tailLo, eHi)) else ()
                end
            | _ => ()
        in
          CharBuf.toString cb
        end

      and renderBlockMap (indent : int, entries : cst_entry list) : string =
        String.concat (List.map (fn e => renderBlockEntry (indent, e)) entries)

      and renderBlockItem (indent : int, CstItem {node = itemN, itemSpan, valSpan, dirty}) : string =
        let
          val CstNode {rawSpan = nRawSpan, indent = nInd, dirty = nDirty, triviaDirty = nTDirty,
                       headerComment, inlineComment, ...} = itemN
          val step = Int.max (1, #indent opts)
          val hasPreservedChild =
            case itemN of
              CstNode {kind = CstMap {style = YamlSchema.Block, entries, ...}, ...} =>
                List.exists (fn CstEntry {entrySpan, ...} => isSome entrySpan) entries
            | CstNode {kind = CstSeq {style = YamlSchema.Block, items, ...}, ...} =>
                List.exists (fn CstItem {itemSpan, ...} => isSome itemSpan) items
            | _ => false
          val childIndent =
            if (isSome nRawSpan orelse hasPreservedChild) andalso nInd > indent then nInd
            else indent + step
          fun renderFreshOrNestedItem (iLoOpt : int option) : string =
            let
              val () = rewritten := !rewritten + 1
              val hdr = case headerComment of SOME hc => formatCommentBlock (indent, eol, hc) | NONE => ""
              val inlineCompactMap =
                case (iLoOpt, itemN) of
                  (SOME iLo, CstNode {kind = CstMap {style = YamlSchema.Block, entries = firstE :: _, ...}, ...}) =>
                    (case willPreserveEntryPrefix firstE of
                       SOME eLo => eLo = iLo
                     | NONE => false)
                | _ => false
            in
              if isInlineValue itemN then
                hdr ^ spaces indent ^ "- " ^ renderFreshNode (opts, indent, false, itemN) ^ formatInlineSuffix inlineComment ^ eol
              else if isBlockScalarNode itemN then
                hdr ^ spaces indent ^ "- " ^ attachHeaderInlineComment (renderFreshNode (opts, indent, false, itemN), eol, inlineComment) ^ eol
              else
                let
                  val props = propsOf itemN
                  val body = renderNode (childIndent, false, itemN)
                  val bodyNl = if String.size body > 0 andalso String.sub (body, String.size body - 1) = #"\n" then body else body ^ eol
                in
                  if inlineCompactMap then hdr ^ bodyNl
                  else if String.size props > 0 then hdr ^ spaces indent ^ "- " ^ props ^ eol ^ bodyNl
                  else hdr ^ spaces indent ^ "-" ^ eol ^ bodyNl
                end
            end
        in
          if not dirty andalso not nDirty andalso not nTDirty then
            case itemSpan of
              SOME (lo, hi) => emitPreserved (lo, hi)
            | NONE =>
                (rewritten := !rewritten + 1;
                 if isInlineValue itemN then
                   spaces indent ^ "- " ^ renderFreshNode (opts, indent, false, itemN) ^ eol
                 else if isBlockScalarNode itemN then
                   spaces indent ^ "- " ^ renderFreshNode (opts, indent, false, itemN) ^ eol
                 else
                   spaces indent ^ "-" ^ eol ^ renderFreshNode (opts, indent + step, false, itemN) ^ eol)
          else
            case (itemSpan, valSpan, dirty, nDirty, nTDirty) of
              (SOME (iLo, iHi), SOME (vLo, vHi), false, true, false) =>
                if vLo >= iLo andalso vHi <= iHi andalso vLo < lineEndWithBreak (src, iLo) andalso isInlineValue itemN then
                  let
                    val newVal = (rewritten := !rewritten + 1; renderFreshNode (opts, indent, false, itemN))
                  in
                    patchInlineSpan (iLo, iHi, vLo, vHi, newVal)
                  end
                else renderFreshOrNestedItem (SOME iLo)
            | _ => renderFreshOrNestedItem (Option.map #1 itemSpan)
        end

      and renderBlockSeq (indent : int, items : cst_item list) : string =
        String.concat (List.map (fn it => renderBlockItem (indent, it)) items)
    in
      if not (#dirty d) then
        case #docSpan d of
          SOME (lo, hi) => (emitPreserved (lo, hi), !preserved, 0)
        | NONE =>
            let
              val txt = renderFreshNode (opts, 0, false, #root d) ^ eol
            in
              (txt, 0, 1)
            end
      else
        let
          val hdr =
            case #headerSpan d of
              SOME (lo, hi) => emitPreserved (lo, hi)
            | NONE =>
                (if #explicitStart d then "---" ^ eol else "")
          val CstNode {kind = rKind, rawSpan = rRawSpan, indent = rInd, headerComment = rHdr, inlineComment = rInl,
                       footerComment = rFtr, triviaDirty = rTDirty, ...} = #root d
          val rootHdrStr =
            if rTDirty then
              (case rHdr of SOME hc => formatCommentBlock (rInd, eol, hc) | NONE => "")
            else ""
          val rootPropsStr =
            case (rRawSpan, rKind) of
              (NONE, CstMap {style = YamlSchema.Block, entries = _ :: _, ...}) =>
                let val p = propsOf (#root d) in
                  if String.size p > 0 then spaces rInd ^ p ^ eol else ""
                end
            | (NONE, CstSeq {style = YamlSchema.Block, items = _ :: _, ...}) =>
                let val p = propsOf (#root d) in
                  if String.size p > 0 then spaces rInd ^ p ^ eol else ""
                end
            | _ => ""
          val rawBody = rootPropsStr ^ renderNode (rInd, false, #root d)
          val body =
            if rTDirty andalso isSome rInl then
              attachHeaderInlineComment (rawBody, eol, rInl)
            else rawBody
          val rootFtrStr =
            if rTDirty then
              (case rFtr of SOME fc => formatCommentBlock (rInd, eol, fc) | NONE => "")
            else ""
          val ftr =
            case #footerSpan d of
              SOME (lo, hi) => emitPreserved (lo, hi)
            | NONE =>
                (if #explicitEnd d then "..." ^ eol else "")
          val ftrStartsSameLine =
            String.size ftr > 0
            andalso let val c0 = String.sub (ftr, 0) in
                      c0 = #"\n" orelse c0 = #"\r" orelse c0 = #" " orelse c0 = #"\t"
                    end
          val needNl =
            String.size body > 0
            andalso String.sub (body, String.size body - 1) <> #"\n"
            andalso (String.size rootFtrStr > 0 orelse not ftrStartsSameLine)
          val full = hdr ^ rootHdrStr ^ body ^ (if needNl then eol else "") ^ rootFtrStr ^ ftr
        in
          (full, !preserved, !rewritten)
        end
    end

  fun renderDoc d = #1 (renderDocWithStats d)

  fun renderStreamWithStats (strm : cst_stream) : string * diff_stats =
    let
      val eol = #lineEnding strm
      val cb = CharBuf.new (Int.max (64, String.size (#source strm)))
      val totalPres = ref 0
      val totalRew = ref 0
      val totalIns = ref (#inserted strm)
      val totalDel = ref (#deleted strm)

      fun loop (_, []) = ()
        | loop (idx, d :: rest) =
            let
              val (txt, pres, rew) = renderDocWithStats d
              val () = totalPres := !totalPres + pres
              val () = totalRew := !totalRew + rew
              val () = totalIns := !totalIns + #inserted d
              val () = totalDel := !totalDel + #deleted d
              val () =
                if idx > 0 andalso not (String.isPrefix "---" (Ascii.trimLeft txt))
                   andalso (case #docSpan d of NONE => true | SOME _ => false) then
                  CharBuf.pushString (cb, "---" ^ eol)
                else ()
              val () = CharBuf.pushString (cb, txt)
            in
              loop (idx + 1, rest)
            end
      val () = loop (0, #docs strm)
      val out = CharBuf.toString cb
    in
      (out, {
        totalBytes = String.size out,
        preservedBytes = !totalPres,
        rewrittenNodes = !totalRew,
        insertedNodes = !totalIns,
        deletedNodes = !totalDel
      })
    end

  fun renderStream strm = #1 (renderStreamWithStats strm)
  fun streamDiffStats strm = #2 (renderStreamWithStats strm)
end
