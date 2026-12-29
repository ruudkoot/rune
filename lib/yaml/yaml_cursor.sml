(* Genuine pure functional O(1) Huet CST zipper over YamlDoc.doc & YamlDoc.stream
   (docs/plans/lib/yaml.md, M8). *)

(* Implements: YAML_CURSOR *)
structure YamlCursor :> YAML_CURSOR =
struct
  datatype frame =
      SeqFrame of {
        anchor : string option,
        tag : string option,
        style : YamlSchema.collection_style,
        rawSpan : (int * int) option,
        indent : int,
        headerComment : string option,
        inlineComment : string option,
        footerComment : string option,
        triviaDirty : bool,
        dirtyParent : bool,
        leftRev : YamlCst.cst_item list,
        curItem : YamlCst.cst_item,
        right : YamlCst.cst_item list,
        index : int,
        span : YamlPos.span
      }
    | MapFrame of {
        anchor : string option,
        tag : string option,
        style : YamlSchema.collection_style,
        rawSpan : (int * int) option,
        indent : int,
        headerComment : string option,
        inlineComment : string option,
        footerComment : string option,
        triviaDirty : bool,
        dirtyParent : bool,
        curEntry : YamlCst.cst_entry,
        leftRev : YamlCst.cst_entry list,
        right : YamlCst.cst_entry list,
        span : YamlPos.span
      }

  type cursor = {
    baseDoc : YamlCst.cst_doc,
    streamCtx : (YamlCst.cst_stream * int) option,
    insertedDelta : int,
    deletedDelta : int,
    focus : YamlCst.cst_node,
    focusDirty : bool,
    frames : frame list
  }

  fun curError (code, msg) =
    raise YamlPos.YamlError {
      category = YamlPos.Patch,
      code = code,
      message = msg,
      span = YamlPos.emptySpan,
      context = NONE
    }

  fun fromDoc (d : YamlDoc.doc) : cursor =
    {
      baseDoc = d,
      streamCtx = NONE,
      insertedDelta = 0,
      deletedDelta = 0,
      focus = #root d,
      focusDirty = false,
      frames = []
    }

  fun fromStream (strm : YamlDoc.stream, idx : int) : cursor =
    let val d = YamlDoc.documentAt (strm, idx) in
      {
        baseDoc = d,
        streamCtx = SOME (strm, idx),
        insertedDelta = 0,
        deletedDelta = 0,
        focus = #root d,
        focusDirty = false,
        frames = []
      }
    end

  fun evalNode (cfg : YamlConfig.config, n : YamlNode.node) : Yaml.value =
    Yaml.fromNode cfg {
      version = NONE, tags = [], explicitStart = false, explicitEnd = false,
      root = n, span = YamlNode.spanOf n
    }

  fun evalCstNode (cfg : YamlConfig.config, n : YamlCst.cst_node) : Yaml.value =
    evalNode (cfg, YamlCst.cstToNode n)

  fun currentNode (c : cursor) = YamlCst.cstToNode (#focus c)
  fun currentValue (cfg : YamlConfig.config) (c : cursor) = evalCstNode (cfg, #focus c)

  fun currentKey (c : cursor) : Yaml.value option =
    case #frames c of
      MapFrame {curEntry = YamlCst.CstEntry {keyNode, ...}, ...} :: _ =>
        SOME (evalCstNode (#cfg (#baseDoc c), keyNode))
    | _ => NONE

  fun currentIndex (c : cursor) : int option =
    case #frames c of
      SeqFrame {index, ...} :: _ => SOME index
    | _ => NONE

  fun frameSegment (cfg : YamlConfig.config) (fr : frame) : YamlPath.segment =
    case fr of
      SeqFrame {index, ...} => YamlPath.Index index
    | MapFrame {curEntry = YamlCst.CstEntry {keyNode, ...}, ...} =>
        (case YamlCst.cstToNode keyNode of
           YamlNode.Scalar {value, style = YamlSchema.Plain, tag = NONE, ...} =>
             (case YamlSchema.resolveScalar (YamlConfig.schemaOf cfg) {tag = NONE, style = YamlSchema.Plain, value = value} of
                (YamlSchema.StrTag, _) => YamlPath.Key value
              | _ => YamlPath.ValueKey (evalCstNode (cfg, keyNode)))
         | YamlNode.Scalar {value, ...} => YamlPath.Key value
         | _ => YamlPath.ValueKey (evalCstNode (cfg, keyNode)))

  fun path (c : cursor) : YamlPath.path =
    YamlPath.fromSegments (List.rev (List.map (frameSegment (#cfg (#baseDoc c))) (#frames c)))

  fun rebuildParent (focus : YamlCst.cst_node, focusDirty : bool, fr : frame) : YamlCst.cst_node * bool =
    case fr of
      SeqFrame {anchor, tag, style, rawSpan, indent, headerComment, inlineComment, footerComment,
                triviaDirty, dirtyParent, leftRev, curItem, right, span, ...} =>
        let
          val YamlCst.CstItem {itemSpan, valSpan, dirty = itemDirty, ...} = curItem
          val curItem' = YamlCst.CstItem {
            node = focus,
            itemSpan = itemSpan,
            valSpan = valSpan,
            dirty = itemDirty
          }
          val dirty' = focusDirty orelse dirtyParent
        in
          (YamlCst.CstNode {
            kind = YamlCst.CstSeq {
              anchor = anchor, tag = tag, style = style,
              items = List.revAppend (leftRev, curItem' :: right), span = span
            },
            rawSpan = rawSpan,
            indent = indent,
            headerComment = headerComment,
            inlineComment = inlineComment,
            footerComment = footerComment,
            triviaDirty = triviaDirty,
            dirty = dirty'
          }, dirty')
        end
    | MapFrame {anchor, tag, style, rawSpan, indent, headerComment, inlineComment, footerComment,
                triviaDirty, dirtyParent, curEntry, leftRev, right, span} =>
        let
          val YamlCst.CstEntry {
            keyNode, entrySpan, keySpan, valSpan,
            headerComment = hc, inlineComment = ic, footerComment = fc, dirty = entryDirty, ...
          } = curEntry
          val curEntry' = YamlCst.CstEntry {
            keyNode = keyNode,
            valNode = focus,
            entrySpan = entrySpan,
            keySpan = keySpan,
            valSpan = valSpan,
            headerComment = hc,
            inlineComment = ic,
            footerComment = fc,
            dirty = entryDirty
          }
          val dirty' = focusDirty orelse dirtyParent
        in
          (YamlCst.CstNode {
            kind = YamlCst.CstMap {
              anchor = anchor, tag = tag, style = style,
              entries = List.revAppend (leftRev, curEntry' :: right), span = span
            },
            rawSpan = rawSpan,
            indent = indent,
            headerComment = headerComment,
            inlineComment = inlineComment,
            footerComment = footerComment,
            triviaDirty = triviaDirty,
            dirty = dirty'
          }, dirty')
        end

  fun parent (c : cursor) : cursor option =
    case #frames c of
      [] => NONE
    | fr :: rest =>
        let
          val (parentNode, parentDirty) = rebuildParent (#focus c, #focusDirty c, fr)
        in
          SOME {
            baseDoc = #baseDoc c,
            streamCtx = #streamCtx c,
            insertedDelta = #insertedDelta c,
            deletedDelta = #deletedDelta c,
            focus = parentNode,
            focusDirty = parentDirty,
            frames = rest
          }
        end

  fun root (c : cursor) : cursor =
    case parent c of
      NONE => c
    | SOME p => root p

  fun downIndex (c : cursor, idx : int) : cursor option =
    case #focus c of
      YamlCst.CstNode {
        kind = YamlCst.CstSeq {anchor, tag, style, items, span},
        rawSpan, indent, headerComment, inlineComment, footerComment, triviaDirty, dirty
      } =>
        if idx < 0 then NONE
        else
          let
            fun split (_, _, []) = NONE
              | split (0, leftRev, (it as YamlCst.CstItem {node, ...}) :: right) =
                  let val YamlCst.CstNode {dirty = nDirty, ...} = node in
                    SOME {
                      baseDoc = #baseDoc c,
                      streamCtx = #streamCtx c,
                      insertedDelta = #insertedDelta c,
                      deletedDelta = #deletedDelta c,
                      focus = node,
                      focusDirty = nDirty,
                      frames = SeqFrame {
                        anchor = anchor, tag = tag, style = style,
                        rawSpan = rawSpan, indent = indent,
                        headerComment = headerComment, inlineComment = inlineComment,
                        footerComment = footerComment, triviaDirty = triviaDirty,
                        dirtyParent = dirty,
                        leftRev = leftRev, curItem = it, right = right, index = idx, span = span
                      } :: #frames c
                    }
                  end
              | split (k, leftRev, x :: xs) = split (k - 1, x :: leftRev, xs)
          in
            split (idx, [], items)
          end
    | _ => NONE

  fun downValueKey (c : cursor, k : Yaml.value) : cursor option =
    case #focus c of
      YamlCst.CstNode {
        kind = YamlCst.CstMap {anchor, tag, style, entries, span},
        rawSpan, indent, headerComment, inlineComment, footerComment, triviaDirty, dirty
      } =>
        let
          fun find (_, []) = NONE
            | find (leftRev, (e as YamlCst.CstEntry {keyNode, valNode, ...}) :: right) =
                if Yaml.equal (evalCstNode (#cfg (#baseDoc c), keyNode), k) then
                  let val YamlCst.CstNode {dirty = vDirty, ...} = valNode in
                    SOME {
                      baseDoc = #baseDoc c,
                      streamCtx = #streamCtx c,
                      insertedDelta = #insertedDelta c,
                      deletedDelta = #deletedDelta c,
                      focus = valNode,
                      focusDirty = vDirty,
                      frames = MapFrame {
                        anchor = anchor, tag = tag, style = style,
                        rawSpan = rawSpan, indent = indent,
                        headerComment = headerComment, inlineComment = inlineComment,
                        footerComment = footerComment, triviaDirty = triviaDirty,
                        dirtyParent = dirty,
                        curEntry = e, leftRev = leftRev, right = right, span = span
                      } :: #frames c
                    }
                  end
                else find (e :: leftRev, right)
        in
          find ([], entries)
        end
    | _ => NONE

  fun downKey (c : cursor, k : string) : cursor option =
    downValueKey (c, Yaml.String k)

  fun firstChild (c : cursor) : cursor option =
    case #focus c of
      YamlCst.CstNode {kind = YamlCst.CstSeq {items = _ :: _, ...}, ...} => downIndex (c, 0)
    | YamlCst.CstNode {
        kind = YamlCst.CstMap {anchor, tag, style, entries = (e as YamlCst.CstEntry {valNode, ...}) :: right, span},
        rawSpan, indent, headerComment, inlineComment, footerComment, triviaDirty, dirty
      } =>
        let val YamlCst.CstNode {dirty = vDirty, ...} = valNode in
          SOME {
            baseDoc = #baseDoc c,
            streamCtx = #streamCtx c,
            insertedDelta = #insertedDelta c,
            deletedDelta = #deletedDelta c,
            focus = valNode,
            focusDirty = vDirty,
            frames = MapFrame {
              anchor = anchor, tag = tag, style = style,
              rawSpan = rawSpan, indent = indent,
              headerComment = headerComment, inlineComment = inlineComment,
              footerComment = footerComment, triviaDirty = triviaDirty,
              dirtyParent = dirty,
              curEntry = e, leftRev = [], right = right, span = span
            } :: #frames c
          }
        end
    | _ => NONE

  fun lastChild (c : cursor) : cursor option =
    case #focus c of
      YamlCst.CstNode {kind = YamlCst.CstSeq {items, ...}, ...} =>
        if null items then NONE else downIndex (c, List.length items - 1)
    | YamlCst.CstNode {
        kind = YamlCst.CstMap {anchor, tag, style, entries, span},
        rawSpan, indent, headerComment, inlineComment, footerComment, triviaDirty, dirty
      } =>
        (case List.rev entries of
           [] => NONE
         | (e as YamlCst.CstEntry {valNode, ...}) :: revRest =>
             let val YamlCst.CstNode {dirty = vDirty, ...} = valNode in
               SOME {
                 baseDoc = #baseDoc c,
                 streamCtx = #streamCtx c,
                 insertedDelta = #insertedDelta c,
                 deletedDelta = #deletedDelta c,
                 focus = valNode,
                 focusDirty = vDirty,
                 frames = MapFrame {
                   anchor = anchor, tag = tag, style = style,
                   rawSpan = rawSpan, indent = indent,
                   headerComment = headerComment, inlineComment = inlineComment,
                   footerComment = footerComment, triviaDirty = triviaDirty,
                   dirtyParent = dirty,
                   curEntry = e, leftRev = revRest, right = [], span = span
                 } :: #frames c
               }
             end)
    | _ => NONE

  fun nextSibling (c : cursor) : cursor option =
    case #frames c of
      SeqFrame {anchor, tag, style, rawSpan, indent, headerComment, inlineComment, footerComment,
                triviaDirty, dirtyParent, leftRev, curItem, right = (nxt as YamlCst.CstItem {node = nxtNode, ...}) :: restRight,
                index, span} :: restFrames =>
        let
          val YamlCst.CstItem {itemSpan, valSpan, dirty = itemDirty, ...} = curItem
          val curItem' = YamlCst.CstItem {node = #focus c, itemSpan = itemSpan, valSpan = valSpan, dirty = itemDirty}
          val YamlCst.CstNode {dirty = nxtDirty, ...} = nxtNode
        in
          SOME {
            baseDoc = #baseDoc c,
            streamCtx = #streamCtx c,
            insertedDelta = #insertedDelta c,
            deletedDelta = #deletedDelta c,
            focus = nxtNode,
            focusDirty = nxtDirty,
            frames = SeqFrame {
              anchor = anchor, tag = tag, style = style,
              rawSpan = rawSpan, indent = indent,
              headerComment = headerComment, inlineComment = inlineComment,
              footerComment = footerComment, triviaDirty = triviaDirty,
              dirtyParent = dirtyParent orelse #focusDirty c,
              leftRev = curItem' :: leftRev, curItem = nxt, right = restRight,
              index = index + 1, span = span
            } :: restFrames
          }
        end
    | MapFrame {anchor, tag, style, rawSpan, indent, headerComment, inlineComment, footerComment,
                triviaDirty, dirtyParent, curEntry, leftRev,
                right = (nxt as YamlCst.CstEntry {valNode = nxtVal, ...}) :: restRight, span} :: restFrames =>
        let
          val YamlCst.CstEntry {
            keyNode, entrySpan, keySpan, valSpan,
            headerComment = hc, inlineComment = ic, footerComment = fc, dirty = entryDirty, ...
          } = curEntry
          val curEntry' = YamlCst.CstEntry {
            keyNode = keyNode, valNode = #focus c,
            entrySpan = entrySpan, keySpan = keySpan, valSpan = valSpan,
            headerComment = hc, inlineComment = ic, footerComment = fc, dirty = entryDirty
          }
          val YamlCst.CstNode {dirty = nxtDirty, ...} = nxtVal
        in
          SOME {
            baseDoc = #baseDoc c,
            streamCtx = #streamCtx c,
            insertedDelta = #insertedDelta c,
            deletedDelta = #deletedDelta c,
            focus = nxtVal,
            focusDirty = nxtDirty,
            frames = MapFrame {
              anchor = anchor, tag = tag, style = style,
              rawSpan = rawSpan, indent = indent,
              headerComment = headerComment, inlineComment = inlineComment,
              footerComment = footerComment, triviaDirty = triviaDirty,
              dirtyParent = dirtyParent orelse #focusDirty c,
              curEntry = nxt, leftRev = curEntry' :: leftRev, right = restRight, span = span
            } :: restFrames
          }
        end
    | _ => NONE

  fun prevSibling (c : cursor) : cursor option =
    case #frames c of
      SeqFrame {anchor, tag, style, rawSpan, indent, headerComment, inlineComment, footerComment,
                triviaDirty, dirtyParent, leftRev = (prv as YamlCst.CstItem {node = prvNode, ...}) :: restLeft,
                curItem, right, index, span} :: restFrames =>
        let
          val YamlCst.CstItem {itemSpan, valSpan, dirty = itemDirty, ...} = curItem
          val curItem' = YamlCst.CstItem {node = #focus c, itemSpan = itemSpan, valSpan = valSpan, dirty = itemDirty}
          val YamlCst.CstNode {dirty = prvDirty, ...} = prvNode
        in
          SOME {
            baseDoc = #baseDoc c,
            streamCtx = #streamCtx c,
            insertedDelta = #insertedDelta c,
            deletedDelta = #deletedDelta c,
            focus = prvNode,
            focusDirty = prvDirty,
            frames = SeqFrame {
              anchor = anchor, tag = tag, style = style,
              rawSpan = rawSpan, indent = indent,
              headerComment = headerComment, inlineComment = inlineComment,
              footerComment = footerComment, triviaDirty = triviaDirty,
              dirtyParent = dirtyParent orelse #focusDirty c,
              leftRev = restLeft, curItem = prv, right = curItem' :: right,
              index = index - 1, span = span
            } :: restFrames
          }
        end
    | MapFrame {anchor, tag, style, rawSpan, indent, headerComment, inlineComment, footerComment,
                triviaDirty, dirtyParent, curEntry,
                leftRev = (prv as YamlCst.CstEntry {valNode = prvVal, ...}) :: restLeft,
                right, span} :: restFrames =>
        let
          val YamlCst.CstEntry {
            keyNode, entrySpan, keySpan, valSpan,
            headerComment = hc, inlineComment = ic, footerComment = fc, dirty = entryDirty, ...
          } = curEntry
          val curEntry' = YamlCst.CstEntry {
            keyNode = keyNode, valNode = #focus c,
            entrySpan = entrySpan, keySpan = keySpan, valSpan = valSpan,
            headerComment = hc, inlineComment = ic, footerComment = fc, dirty = entryDirty
          }
          val YamlCst.CstNode {dirty = prvDirty, ...} = prvVal
        in
          SOME {
            baseDoc = #baseDoc c,
            streamCtx = #streamCtx c,
            insertedDelta = #insertedDelta c,
            deletedDelta = #deletedDelta c,
            focus = prvVal,
            focusDirty = prvDirty,
            frames = MapFrame {
              anchor = anchor, tag = tag, style = style,
              rawSpan = rawSpan, indent = indent,
              headerComment = headerComment, inlineComment = inlineComment,
              footerComment = footerComment, triviaDirty = triviaDirty,
              dirtyParent = dirtyParent orelse #focusDirty c,
              curEntry = prv, leftRev = restLeft, right = curEntry' :: right, span = span
            } :: restFrames
          }
        end
    | _ => NONE

  fun children (c : cursor) : cursor list =
    let
      fun walk (NONE, acc) = List.rev acc
        | walk (SOME cur, acc) = walk (nextSibling cur, cur :: acc)
    in
      walk (firstChild c, [])
    end

  (* ---- O(1) Local Lossless CST Edits & Zip-Back ---- *)

  fun replaceNode (n : YamlNode.node) (c : cursor) : cursor =
    let
      val opts = #emitOpts (#baseDoc c)
      val YamlCst.CstNode {indent, headerComment, inlineComment, footerComment, ...} = #focus c
      val YamlCst.CstNode {kind, ...} = YamlCst.freshCstFromNode (opts, indent, n)
      val newFocus = YamlCst.CstNode {
        kind = kind,
        rawSpan = NONE,
        indent = indent,
        headerComment = headerComment,
        inlineComment = inlineComment,
        footerComment = footerComment,
        triviaDirty = false,
        dirty = true
      }
    in
      {
        baseDoc = #baseDoc c,
        streamCtx = #streamCtx c,
        insertedDelta = #insertedDelta c,
        deletedDelta = #deletedDelta c,
        focus = newFocus,
        focusDirty = true,
        frames = #frames c
      }
    end

  fun replaceValue (v : Yaml.value) (c : cursor) : cursor =
    replaceNode (Yaml.toNode v) c

  fun modifyValue (cfg : YamlConfig.config) (f : Yaml.value -> Yaml.value) (c : cursor) : cursor =
    replaceValue (f (currentValue cfg c)) c

  fun delete (c : cursor) : cursor option =
    case #frames c of
      [] => NONE
    | fr :: restFrames =>
        let
          val parentFocus =
            case fr of
              SeqFrame {anchor, tag, style, rawSpan, indent, headerComment, inlineComment, footerComment,
                        triviaDirty, leftRev, right, span, ...} =>
                YamlCst.CstNode {
                  kind = YamlCst.CstSeq {
                    anchor = anchor, tag = tag, style = style,
                    items = List.revAppend (leftRev, right), span = span
                  },
                  rawSpan = rawSpan, indent = indent,
                  headerComment = headerComment, inlineComment = inlineComment,
                  footerComment = footerComment, triviaDirty = triviaDirty, dirty = true
                }
            | MapFrame {anchor, tag, style, rawSpan, indent, headerComment, inlineComment, footerComment,
                        triviaDirty, leftRev, right, span, ...} =>
                YamlCst.CstNode {
                  kind = YamlCst.CstMap {
                    anchor = anchor, tag = tag, style = style,
                    entries = List.revAppend (leftRev, right), span = span
                  },
                  rawSpan = rawSpan, indent = indent,
                  headerComment = headerComment, inlineComment = inlineComment,
                  footerComment = footerComment, triviaDirty = triviaDirty, dirty = true
                }
        in
          SOME {
            baseDoc = #baseDoc c,
            streamCtx = #streamCtx c,
            insertedDelta = #insertedDelta c,
            deletedDelta = #deletedDelta c + 1,
            focus = parentFocus,
            focusDirty = true,
            frames = restFrames
          }
        end

  fun insertAfterSeq (v : Yaml.value) (c : cursor) : cursor =
    case #frames c of
      SeqFrame {anchor, tag, style, rawSpan, indent, headerComment, inlineComment, footerComment,
                triviaDirty, dirtyParent = _, leftRev, curItem, right, index, span} :: restFrames =>
        let
          val opts = #emitOpts (#baseDoc c)
          val newItem = YamlCst.CstItem {
            node = YamlCst.freshCstFromValue (opts, indent + Int.max (1, #indent opts), v),
            itemSpan = NONE, valSpan = NONE, dirty = true
          }
          val newFr = SeqFrame {
            anchor = anchor, tag = tag, style = style,
            rawSpan = rawSpan, indent = indent,
            headerComment = headerComment, inlineComment = inlineComment,
            footerComment = footerComment, triviaDirty = triviaDirty,
            dirtyParent = true,
            leftRev = leftRev, curItem = curItem, right = newItem :: right,
            index = index, span = span
          }
        in
          {
            baseDoc = #baseDoc c,
            streamCtx = #streamCtx c,
            insertedDelta = #insertedDelta c + 1,
            deletedDelta = #deletedDelta c,
            focus = #focus c,
            focusDirty = #focusDirty c,
            frames = newFr :: restFrames
          }
        end
    | _ => curError ("Z001", "insertAfterSeq requires cursor focused on a sequence item")

  fun insertAfterMap (k : string, v : Yaml.value) (c : cursor) : cursor =
    case #frames c of
      MapFrame {anchor, tag, style, rawSpan, indent, headerComment, inlineComment, footerComment,
                triviaDirty, dirtyParent = _, curEntry, leftRev, right, span} :: restFrames =>
        let
          val opts = #emitOpts (#baseDoc c)
          val newEntry = YamlCst.mkFreshEntry (opts, indent, Yaml.toNode (Yaml.String k), Yaml.toNode v)
          val newFr = MapFrame {
            anchor = anchor, tag = tag, style = style,
            rawSpan = rawSpan, indent = indent,
            headerComment = headerComment, inlineComment = inlineComment,
            footerComment = footerComment, triviaDirty = triviaDirty,
            dirtyParent = true,
            curEntry = curEntry, leftRev = leftRev, right = newEntry :: right, span = span
          }
        in
          {
            baseDoc = #baseDoc c,
            streamCtx = #streamCtx c,
            insertedDelta = #insertedDelta c + 1,
            deletedDelta = #deletedDelta c,
            focus = #focus c,
            focusDirty = #focusDirty c,
            frames = newFr :: restFrames
          }
        end
    | _ => curError ("Z002", "insertAfterMap requires cursor focused on a mapping entry")

  fun setNodeHeader (opt : string option, YamlCst.CstNode {
        kind, rawSpan, indent, inlineComment, footerComment, ...
      }) =
    YamlCst.CstNode {
      kind = kind, rawSpan = rawSpan, indent = indent,
      headerComment = opt, inlineComment = inlineComment, footerComment = footerComment,
      triviaDirty = true, dirty = true
    }

  fun setNodeInline (opt : string option, YamlCst.CstNode {
        kind, rawSpan, indent, headerComment, footerComment, ...
      }) =
    YamlCst.CstNode {
      kind = kind, rawSpan = rawSpan, indent = indent,
      headerComment = headerComment, inlineComment = opt, footerComment = footerComment,
      triviaDirty = true, dirty = true
    }

  fun setHeaderComment (opt : string option) (c : cursor) : cursor =
    case #frames c of
      MapFrame {anchor, tag, style, rawSpan, indent, headerComment, inlineComment, footerComment,
                triviaDirty, dirtyParent = _, curEntry, leftRev, right, span} :: restFrames =>
        let
          val YamlCst.CstEntry {keyNode, valNode, entrySpan, keySpan, valSpan,
                                 inlineComment = ic, footerComment = fc, ...} = curEntry
          val curEntry' = YamlCst.CstEntry {
            keyNode = keyNode, valNode = valNode,
            entrySpan = entrySpan, keySpan = keySpan, valSpan = valSpan,
            headerComment = opt, inlineComment = ic, footerComment = fc, dirty = true
          }
          val fr' = MapFrame {
            anchor = anchor, tag = tag, style = style,
            rawSpan = rawSpan, indent = indent,
            headerComment = headerComment, inlineComment = inlineComment,
            footerComment = footerComment, triviaDirty = triviaDirty,
            dirtyParent = true,
            curEntry = curEntry', leftRev = leftRev, right = right, span = span
          }
        in
          {
            baseDoc = #baseDoc c, streamCtx = #streamCtx c,
            insertedDelta = #insertedDelta c, deletedDelta = #deletedDelta c,
            focus = #focus c, focusDirty = #focusDirty c, frames = fr' :: restFrames
          }
        end
    | _ =>
        {
          baseDoc = #baseDoc c, streamCtx = #streamCtx c,
          insertedDelta = #insertedDelta c, deletedDelta = #deletedDelta c,
          focus = setNodeHeader (opt, #focus c), focusDirty = true, frames = #frames c
        }

  fun setInlineComment (opt : string option) (c : cursor) : cursor =
    case #frames c of
      MapFrame {anchor, tag, style, rawSpan, indent, headerComment, inlineComment, footerComment,
                triviaDirty, dirtyParent = _, curEntry, leftRev, right, span} :: restFrames =>
        let
          val YamlCst.CstEntry {keyNode, valNode, entrySpan, keySpan, valSpan,
                                 headerComment = hc, footerComment = fc, ...} = curEntry
          val curEntry' = YamlCst.CstEntry {
            keyNode = keyNode, valNode = valNode,
            entrySpan = entrySpan, keySpan = keySpan, valSpan = valSpan,
            headerComment = hc, inlineComment = opt, footerComment = fc, dirty = true
          }
          val fr' = MapFrame {
            anchor = anchor, tag = tag, style = style,
            rawSpan = rawSpan, indent = indent,
            headerComment = headerComment, inlineComment = inlineComment,
            footerComment = footerComment, triviaDirty = triviaDirty,
            dirtyParent = true,
            curEntry = curEntry', leftRev = leftRev, right = right, span = span
          }
        in
          {
            baseDoc = #baseDoc c, streamCtx = #streamCtx c,
            insertedDelta = #insertedDelta c, deletedDelta = #deletedDelta c,
            focus = #focus c, focusDirty = #focusDirty c, frames = fr' :: restFrames
          }
        end
    | _ =>
        {
          baseDoc = #baseDoc c, streamCtx = #streamCtx c,
          insertedDelta = #insertedDelta c, deletedDelta = #deletedDelta c,
          focus = setNodeInline (opt, #focus c), focusDirty = true, frames = #frames c
        }

  fun toDoc (c : cursor) : YamlDoc.doc =
    let
      val r = root c
      val b = #baseDoc r
      val anyDirty = #dirty b orelse #focusDirty r orelse #insertedDelta r > 0 orelse #deletedDelta r > 0
    in
      if not anyDirty then b
      else
        {
          source = #source b, cfg = #cfg b, emitOpts = #emitOpts b,
          lineEnding = #lineEnding b, defaultIndent = #defaultIndent b,
          version = #version b, tags = #tags b,
          explicitStart = #explicitStart b, explicitEnd = #explicitEnd b,
          docSpan = #docSpan b, headerSpan = #headerSpan b, footerSpan = #footerSpan b,
          root = #focus r,
          inserted = #inserted b + #insertedDelta r,
          deleted = #deleted b + #deletedDelta r,
          dirty = true
        }
    end

  fun toStream (c : cursor) : YamlDoc.stream =
    let
      val d = toDoc c
    in
      case #streamCtx c of
        SOME (strm, idx) => YamlDoc.mapDocumentAt (strm, idx, fn _ => d)
      | NONE =>
          {
            source = #source d,
            encoding = Encoding.Utf8,
            bom = NONE,
            cfg = #cfg d,
            lineEnding = #lineEnding d,
            docs = [d],
            inserted = #inserted d,
            deleted = #deleted d,
            dirty = #dirty d
          }
    end
end
