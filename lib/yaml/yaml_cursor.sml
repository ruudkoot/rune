(* Pure functional Huet zipper over YamlDoc.doc & YamlDoc.stream
   (docs/plans/lib/yaml.md, M8). *)

(* Implements: YAML_CURSOR *)
structure YamlCursor :> YAML_CURSOR =
struct
  datatype frame =
      SeqFrame of {
        anchor : string option,
        tag : string option,
        style : YamlSchema.collection_style,
        leftRev : YamlNode.node list,
        right : YamlNode.node list,
        index : int,
        span : YamlPos.span
      }
    | MapFrame of {
        anchor : string option,
        tag : string option,
        style : YamlSchema.collection_style,
        key : YamlNode.node,
        leftRev : YamlNode.map_entry list,
        right : YamlNode.map_entry list,
        span : YamlPos.span
      }

  type cursor = {
    doc : YamlDoc.doc,
    streamCtx : (YamlDoc.stream * int) option,
    focus : YamlNode.node,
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
    {doc = d, streamCtx = NONE, focus = #root (YamlDoc.toNode d), frames = []}

  fun fromStream (strm : YamlDoc.stream, idx : int) : cursor =
    let val d = YamlDoc.documentAt (strm, idx) in
      {doc = d, streamCtx = SOME (strm, idx), focus = #root (YamlDoc.toNode d), frames = []}
    end

  fun evalNode (cfg : YamlConfig.config, n : YamlNode.node) : Yaml.value =
    Yaml.fromNode cfg {
      version = NONE, tags = [], explicitStart = false, explicitEnd = false,
      root = n, span = YamlNode.spanOf n
    }

  fun currentNode (c : cursor) = #focus c
  fun currentValue (cfg : YamlConfig.config) (c : cursor) = evalNode (cfg, #focus c)

  fun currentKey (c : cursor) : Yaml.value option =
    case #frames c of
      MapFrame {key, ...} :: _ => SOME (evalNode (YamlConfig.default, key))
    | _ => NONE

  fun currentIndex (c : cursor) : int option =
    case #frames c of
      SeqFrame {index, ...} :: _ => SOME index
    | _ => NONE

  fun frameSegment (fr : frame) : YamlPath.segment =
    case fr of
      SeqFrame {index, ...} => YamlPath.Index index
    | MapFrame {key, ...} =>
        (case key of
           YamlNode.Scalar {value, style = YamlSchema.Plain, tag = NONE, ...} =>
             (case YamlSchema.resolveScalar YamlSchema.core {tag = NONE, style = YamlSchema.Plain, value = value} of
                (YamlSchema.StrTag, _) => YamlPath.Key value
              | _ => YamlPath.ValueKey (evalNode (YamlConfig.default, key)))
         | YamlNode.Scalar {value, ...} => YamlPath.Key value
         | _ => YamlPath.ValueKey (evalNode (YamlConfig.default, key)))

  fun path (c : cursor) : YamlPath.path =
    YamlPath.fromSegments (List.rev (List.map frameSegment (#frames c)))

  fun rebuildParent (focus : YamlNode.node, fr : frame) : YamlNode.node =
    case fr of
      SeqFrame {anchor, tag, style, leftRev, right, span, ...} =>
        YamlNode.Seq {
          anchor = anchor, tag = tag, style = style,
          items = List.revAppend (leftRev, focus :: right), span = span
        }
    | MapFrame {anchor, tag, style, key, leftRev, right, span} =>
        YamlNode.Map {
          anchor = anchor, tag = tag, style = style,
          entries = List.revAppend (leftRev, {key = key, value = focus} :: right), span = span
        }

  fun parent (c : cursor) : cursor option =
    case #frames c of
      [] => NONE
    | fr :: rest =>
        SOME {
          doc = #doc c, streamCtx = #streamCtx c,
          focus = rebuildParent (#focus c, fr),
          frames = rest
        }

  fun root (c : cursor) : cursor =
    case parent c of
      NONE => c
    | SOME p => root p

  fun downIndex (c : cursor, idx : int) : cursor option =
    case #focus c of
      YamlNode.Seq {anchor, tag, style, items, span} =>
        if idx < 0 then NONE
        else
          let
            fun split (_, _, []) = NONE
              | split (0, leftRev, x :: right) =
                  SOME {
                    doc = #doc c, streamCtx = #streamCtx c,
                    focus = x,
                    frames = SeqFrame {
                      anchor = anchor, tag = tag, style = style,
                      leftRev = leftRev, right = right, index = idx, span = span
                    } :: #frames c
                  }
              | split (k, leftRev, x :: xs) = split (k - 1, x :: leftRev, xs)
          in
            split (idx, [], items)
          end
    | _ => NONE

  fun downValueKey (c : cursor, k : Yaml.value) : cursor option =
    case #focus c of
      YamlNode.Map {anchor, tag, style, entries, span} =>
        let
          fun find (_, []) = NONE
            | find (leftRev, (e as {key, value}) :: right) =
                if Yaml.equal (evalNode (YamlConfig.default, key), k) then
                  SOME {
                    doc = #doc c, streamCtx = #streamCtx c,
                    focus = value,
                    frames = MapFrame {
                      anchor = anchor, tag = tag, style = style,
                      key = key, leftRev = leftRev, right = right, span = span
                    } :: #frames c
                  }
                else find (e :: leftRev, right)
        in
          find ([], entries)
        end
    | _ => NONE

  fun downKey (c : cursor, k : string) : cursor option =
    downValueKey (c, Yaml.String k)

  fun firstChild (c : cursor) : cursor option =
    case #focus c of
      YamlNode.Seq {items = _ :: _, ...} => downIndex (c, 0)
    | YamlNode.Map {anchor, tag, style, entries = {key, value} :: right, span} =>
        SOME {
          doc = #doc c, streamCtx = #streamCtx c,
          focus = value,
          frames = MapFrame {
            anchor = anchor, tag = tag, style = style,
            key = key, leftRev = [], right = right, span = span
          } :: #frames c
        }
    | _ => NONE

  fun lastChild (c : cursor) : cursor option =
    case #focus c of
      YamlNode.Seq {items, ...} =>
        if null items then NONE else downIndex (c, List.length items - 1)
    | YamlNode.Map {anchor, tag, style, entries, span} =>
        (case List.rev entries of
           [] => NONE
         | {key, value} :: revRest =>
             SOME {
               doc = #doc c, streamCtx = #streamCtx c,
               focus = value,
               frames = MapFrame {
                 anchor = anchor, tag = tag, style = style,
                 key = key, leftRev = revRest, right = [], span = span
               } :: #frames c
             })
    | _ => NONE

  fun nextSibling (c : cursor) : cursor option =
    case #frames c of
      SeqFrame {anchor, tag, style, leftRev, right = next :: restRight, index, span} :: restFrames =>
        SOME {
          doc = #doc c, streamCtx = #streamCtx c,
          focus = next,
          frames = SeqFrame {
            anchor = anchor, tag = tag, style = style,
            leftRev = #focus c :: leftRev, right = restRight,
            index = index + 1, span = span
          } :: restFrames
        }
    | MapFrame {anchor, tag, style, key, leftRev, right = {key = nk, value = nv} :: restRight, span} :: restFrames =>
        SOME {
          doc = #doc c, streamCtx = #streamCtx c,
          focus = nv,
          frames = MapFrame {
            anchor = anchor, tag = tag, style = style,
            key = nk, leftRev = {key = key, value = #focus c} :: leftRev,
            right = restRight, span = span
          } :: restFrames
        }
    | _ => NONE

  fun prevSibling (c : cursor) : cursor option =
    case #frames c of
      SeqFrame {anchor, tag, style, leftRev = prev :: restLeft, right, index, span} :: restFrames =>
        SOME {
          doc = #doc c, streamCtx = #streamCtx c,
          focus = prev,
          frames = SeqFrame {
            anchor = anchor, tag = tag, style = style,
            leftRev = restLeft, right = #focus c :: right,
            index = index - 1, span = span
          } :: restFrames
        }
    | MapFrame {anchor, tag, style, key, leftRev = {key = pk, value = pv} :: restLeft, right, span} :: restFrames =>
        SOME {
          doc = #doc c, streamCtx = #streamCtx c,
          focus = pv,
          frames = MapFrame {
            anchor = anchor, tag = tag, style = style,
            key = pk, leftRev = restLeft,
            right = {key = key, value = #focus c} :: right, span = span
          } :: restFrames
        }
    | _ => NONE

  fun children (c : cursor) : cursor list =
    let
      fun walk (NONE, acc) = List.rev acc
        | walk (SOME cur, acc) = walk (nextSibling cur, cur :: acc)
    in
      walk (firstChild c, [])
    end

  (* ---- Local lossless CST edits & zip-back ---- *)

  fun withUpdatedDoc (c : cursor, newDoc : YamlDoc.doc, newFocus : YamlNode.node, newFrames : frame list) : cursor =
    let
      val newStreamCtx =
        case #streamCtx c of
          NONE => NONE
        | SOME (strm, idx) => SOME (YamlDoc.mapDocumentAt (strm, idx, fn _ => newDoc), idx)
    in
      {doc = newDoc, streamCtx = newStreamCtx, focus = newFocus, frames = newFrames}
    end

  fun replaceNode (n : YamlNode.node) (c : cursor) : cursor =
    let
      val newDoc = YamlDoc.setNode (#doc c, path c, n)
    in
      withUpdatedDoc (c, newDoc, n, #frames c)
    end

  fun replaceValue (v : Yaml.value) (c : cursor) : cursor =
    let
      val newDoc = YamlDoc.set (#doc c, path c, v)
      val newFocus = case YamlDoc.getNode (newDoc, path c) of SOME n => n | NONE => Yaml.toNode v
    in
      withUpdatedDoc (c, newDoc, newFocus, #frames c)
    end

  fun modifyValue (cfg : YamlConfig.config) (f : Yaml.value -> Yaml.value) (c : cursor) : cursor =
    replaceValue (f (currentValue cfg c)) c

  fun delete (c : cursor) : cursor option =
    case #frames c of
      [] => NONE
    | fr :: restFrames =>
        let
          val newDoc = YamlDoc.delete (#doc c, path c)
          val parentFocus =
            case fr of
              SeqFrame {anchor, tag, style, leftRev, right, span, ...} =>
                YamlNode.Seq {
                  anchor = anchor, tag = tag, style = style,
                  items = List.revAppend (leftRev, right), span = span
                }
            | MapFrame {anchor, tag, style, leftRev, right, span, ...} =>
                YamlNode.Map {
                  anchor = anchor, tag = tag, style = style,
                  entries = List.revAppend (leftRev, right), span = span
                }
        in
          SOME (withUpdatedDoc (c, newDoc, parentFocus, restFrames))
        end

  fun insertAfterSeq (v : Yaml.value) (c : cursor) : cursor =
    case #frames c of
      SeqFrame {anchor, tag, style, leftRev, right, index, span} :: restFrames =>
        let
          val parentPath = YamlPath.fromSegments (List.rev (List.map frameSegment restFrames))
          val newDoc = YamlDoc.insertSeqAt (#doc c, parentPath, index + 1, v)
          val newNode = Yaml.toNode v
          val newFr = SeqFrame {
            anchor = anchor, tag = tag, style = style,
            leftRev = leftRev, right = newNode :: right,
            index = index, span = span
          }
        in
          withUpdatedDoc (c, newDoc, #focus c, newFr :: restFrames)
        end
    | _ => curError ("Z001", "insertAfterSeq requires cursor focused on a sequence item")

  fun insertAfterMap (k : string, v : Yaml.value) (c : cursor) : cursor =
    case #frames c of
      MapFrame {anchor, tag, style, key, leftRev, right, span} :: restFrames =>
        let
          val existingKey =
            case key of
              YamlNode.Scalar {value, ...} => value
            | _ => curError ("Z002", "insertAfterMap requires a string key at focus")
          val parentPath = YamlPath.fromSegments (List.rev (List.map frameSegment restFrames))
          val newDoc = YamlDoc.insertMapAfter (#doc c, parentPath, existingKey, k, v)
          val newEntry : YamlNode.map_entry = {key = Yaml.toNode (Yaml.String k), value = Yaml.toNode v}
          val newFr = MapFrame {
            anchor = anchor, tag = tag, style = style,
            key = key, leftRev = leftRev, right = newEntry :: right, span = span
          }
        in
          withUpdatedDoc (c, newDoc, #focus c, newFr :: restFrames)
        end
    | _ => curError ("Z002", "insertAfterMap requires cursor focused on a mapping entry")

  fun setHeaderComment (opt : string option) (c : cursor) : cursor =
    let val newDoc = YamlDoc.setHeaderComment (#doc c, path c, opt) in
      withUpdatedDoc (c, newDoc, #focus c, #frames c)
    end

  fun setInlineComment (opt : string option) (c : cursor) : cursor =
    let val newDoc = YamlDoc.setInlineComment (#doc c, path c, opt) in
      withUpdatedDoc (c, newDoc, #focus c, #frames c)
    end

  fun toDoc (c : cursor) : YamlDoc.doc = #doc c

  fun toStream (c : cursor) : YamlDoc.stream =
    case #streamCtx c of
      SOME (strm, _) => strm
    | NONE => YamlDoc.parseStream (YamlDoc.toString (#doc c))
end
