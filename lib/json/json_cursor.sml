(* Genuine pure functional O(1) Huet zipper over JsonCst.node (JsonDoc.doc). *)

(* Implements: JSON_CURSOR *)
structure JsonCursor :> JSON_CURSOR =
struct
  datatype frame =
      ArrFrame of {
        openTok : JsonCst.raw_text,
        leftRev : JsonCst.arr_item list,
        curItem : JsonCst.arr_item,
        right : JsonCst.arr_item list,
        trailingTrivia : JsonCst.raw_text,
        closeTok : JsonCst.raw_text,
        index : int,
        indent : string
      }
    | ObjFrame of {
        openTok : JsonCst.raw_text,
        leftRev : JsonCst.obj_member list,
        curMember : JsonCst.obj_member,
        right : JsonCst.obj_member list,
        trailingTrivia : JsonCst.raw_text,
        closeTok : JsonCst.raw_text,
        indent : string
      }

  type cursor = {
    source : string,
    cfg : JsonConfig.config,
    bom : bool,
    eol : string,
    leadTrivia : JsonCst.raw_text,
    trailTrivia : JsonCst.raw_text,
    rewritten : int,
    inserted : int,
    deleted : int,
    focus : JsonCst.node,
    curIndent : string,
    frames : frame list
  }

  fun fail (cat, code, msg) =
    raise JsonPos.JsonError {
      category = cat, code = code, message = msg,
      span = JsonPos.emptySpan, context = NONE
    }

  fun allowCommentsOf cfg =
    case JsonConfig.dialectOf cfg of
      JsonConfig.Rfc8259 => false
    | JsonConfig.Jsonc => true
    | JsonConfig.Json5 => true

  fun requireCommentDialect cfg =
    if allowCommentsOf cfg then ()
    else fail (JsonPos.DialectError, "E_COMMENT_DIALECT",
               "setting comments requires JsonConfig.jsonc or JsonConfig.json5")

  fun itemIndent (src : string, leadTrivia : JsonCst.raw_text, parentIndent : string) : string =
    let val lt = JsonCst.rawToString (src, leadTrivia) in
      if JsonCst.hasNewline lt then JsonCst.trailingIndent lt else parentIndent
    end

  fun withArrItemValue (JsonCst.ArrItem it, v : JsonCst.node) : JsonCst.arr_item =
    JsonCst.ArrItem {
      leadTrivia = #leadTrivia it,
      value = v,
      afterValTrivia = #afterValTrivia it,
      comma = #comma it,
      inlineTrivia = #inlineTrivia it
    }

  fun withObjMemberValue (JsonCst.ObjMember m, v : JsonCst.node) : JsonCst.obj_member =
    JsonCst.ObjMember {
      leadTrivia = #leadTrivia m,
      key = #key m,
      keyRaw = #keyRaw m,
      afterKeyTrivia = #afterKeyTrivia m,
      colon = #colon m,
      beforeValTrivia = #beforeValTrivia m,
      value = v,
      afterValTrivia = #afterValTrivia m,
      comma = #comma m,
      inlineTrivia = #inlineTrivia m
    }

  fun fromDoc (JsonCst.Doc r : JsonDoc.doc) : cursor =
    let
      val rootIndent = JsonCst.trailingIndent (JsonCst.rawToString (#source r, #leadTrivia r))
    in
      {
        source = #source r,
        cfg = #cfg r,
        bom = #bom r,
        eol = #eol r,
        leadTrivia = #leadTrivia r,
        trailTrivia = #trailTrivia r,
        rewritten = #rewritten r,
        inserted = #inserted r,
        deleted = #deleted r,
        focus = #root r,
        curIndent = rootIndent,
        frames = []
      }
    end

  fun currentValue (c : cursor) : Json.value =
    JsonCst.nodeToValue (#focus c)

  fun currentKey ({frames = ObjFrame {curMember = JsonCst.ObjMember m, ...} :: _, ...} : cursor) : string option =
        SOME (#key m)
    | currentKey _ = NONE

  fun currentIndex ({frames = ArrFrame {index, ...} :: _, ...} : cursor) : int option =
        SOME index
    | currentIndex _ = NONE

  fun frameTok (ArrFrame {index, ...}) = Int.toString index
    | frameTok (ObjFrame {curMember = JsonCst.ObjMember m, ...}) = #key m

  fun pointer (c : cursor) : JsonPointer.pointer =
    JsonPointer.fromTokens (List.rev (List.map frameTok (#frames c)))

  fun rebuildParent (focus : JsonCst.node, fr : frame) : JsonCst.node * string =
    case fr of
      ArrFrame {openTok, leftRev, curItem, right, trailingTrivia, closeTok, indent, ...} =>
        let
          val it' = withArrItemValue (curItem, focus)
          val nd = JsonCst.NArray {
            raw = NONE,
            openTok = openTok,
            items = List.revAppend (leftRev, it' :: right),
            trailingTrivia = trailingTrivia,
            closeTok = closeTok
          }
        in
          (nd, indent)
        end
    | ObjFrame {openTok, leftRev, curMember, right, trailingTrivia, closeTok, indent} =>
        let
          val m' = withObjMemberValue (curMember, focus)
          val nd = JsonCst.NObject {
            raw = NONE,
            openTok = openTok,
            members = List.revAppend (leftRev, m' :: right),
            trailingTrivia = trailingTrivia,
            closeTok = closeTok
          }
        in
          (nd, indent)
        end

  fun withUpdatedFocus (c : cursor, focus' : JsonCst.node, curIndent' : string, frames' : frame list, dRew : int, dIns : int, dDel : int) : cursor =
    {
      source = #source c,
      cfg = #cfg c,
      bom = #bom c,
      eol = #eol c,
      leadTrivia = #leadTrivia c,
      trailTrivia = #trailTrivia c,
      rewritten = #rewritten c + dRew,
      inserted = #inserted c + dIns,
      deleted = #deleted c + dDel,
      focus = focus',
      curIndent = curIndent',
      frames = frames'
    }

  fun parent ({frames = [], ...} : cursor) : cursor option = NONE
    | parent (c as {frames = fr :: rest, focus, ...}) =
        let val (pNode, pIndent) = rebuildParent (focus, fr) in
          SOME (withUpdatedFocus (c, pNode, pIndent, rest, 0, 0, 0))
        end

  fun root (c : cursor) : cursor =
    case parent c of
      NONE => c
    | SOME p => root p

  fun firstChild (c : cursor) : cursor option =
    case #focus c of
      JsonCst.NArray {openTok, items = (it as JsonCst.ArrItem r) :: rest, trailingTrivia, closeTok, ...} =>
        let
          val fr = ArrFrame {
            openTok = openTok, leftRev = [], curItem = it, right = rest,
            trailingTrivia = trailingTrivia, closeTok = closeTok,
            index = 0, indent = #curIndent c
          }
          val chIndent = itemIndent (#source c, #leadTrivia r, #curIndent c)
        in
          SOME (withUpdatedFocus (c, #value r, chIndent, fr :: #frames c, 0, 0, 0))
        end
    | JsonCst.NObject {openTok, members = (m as JsonCst.ObjMember r) :: rest, trailingTrivia, closeTok, ...} =>
        let
          val fr = ObjFrame {
            openTok = openTok, leftRev = [], curMember = m, right = rest,
            trailingTrivia = trailingTrivia, closeTok = closeTok,
            indent = #curIndent c
          }
          val chIndent = itemIndent (#source c, #leadTrivia r, #curIndent c)
        in
          SOME (withUpdatedFocus (c, #value r, chIndent, fr :: #frames c, 0, 0, 0))
        end
    | _ => NONE

  fun lastChild (c : cursor) : cursor option =
    case #focus c of
      JsonCst.NArray {openTok, items = _ :: _, trailingTrivia, closeTok, ...} =>
        (case #focus c of
           JsonCst.NArray {items, ...} =>
             let
               val n = List.length items
               val revItems = List.rev items
               val it as JsonCst.ArrItem r = hd revItems
               val leftRev = tl revItems
               val fr = ArrFrame {
                 openTok = openTok, leftRev = leftRev, curItem = it, right = [],
                 trailingTrivia = trailingTrivia, closeTok = closeTok,
                 index = n - 1, indent = #curIndent c
               }
               val chIndent = itemIndent (#source c, #leadTrivia r, #curIndent c)
             in
               SOME (withUpdatedFocus (c, #value r, chIndent, fr :: #frames c, 0, 0, 0))
             end
         | _ => NONE)
    | JsonCst.NObject {openTok, members = _ :: _, trailingTrivia, closeTok, ...} =>
        (case #focus c of
           JsonCst.NObject {members, ...} =>
             let
               val revMs = List.rev members
               val m as JsonCst.ObjMember r = hd revMs
               val leftRev = tl revMs
               val fr = ObjFrame {
                 openTok = openTok, leftRev = leftRev, curMember = m, right = [],
                 trailingTrivia = trailingTrivia, closeTok = closeTok,
                 indent = #curIndent c
               }
               val chIndent = itemIndent (#source c, #leadTrivia r, #curIndent c)
             in
               SOME (withUpdatedFocus (c, #value r, chIndent, fr :: #frames c, 0, 0, 0))
             end
         | _ => NONE)
    | _ => NONE

  fun downKey (c : cursor, key : string) : cursor option =
    case #focus c of
      JsonCst.NObject {openTok, members, trailingTrivia, closeTok, ...} =>
        let
          fun find ([], _) = NONE
            | find ((m as JsonCst.ObjMember r) :: rest, leftRev) =
                if #key r = key then
                  let
                    val fr = ObjFrame {
                      openTok = openTok, leftRev = leftRev, curMember = m, right = rest,
                      trailingTrivia = trailingTrivia, closeTok = closeTok,
                      indent = #curIndent c
                    }
                    val chIndent = itemIndent (#source c, #leadTrivia r, #curIndent c)
                  in
                    SOME (withUpdatedFocus (c, #value r, chIndent, fr :: #frames c, 0, 0, 0))
                  end
                else find (rest, m :: leftRev)
        in
          find (members, [])
        end
    | _ => NONE

  fun downIndex (c : cursor, idx : int) : cursor option =
    if idx < 0 then NONE
    else
      case #focus c of
        JsonCst.NArray {openTok, items, trailingTrivia, closeTok, ...} =>
          let
            fun find (_, [], _) = NONE
              | find (i, (it as JsonCst.ArrItem r) :: rest, leftRev) =
                  if i = idx then
                    let
                      val fr = ArrFrame {
                        openTok = openTok, leftRev = leftRev, curItem = it, right = rest,
                        trailingTrivia = trailingTrivia, closeTok = closeTok,
                        index = i, indent = #curIndent c
                      }
                      val chIndent = itemIndent (#source c, #leadTrivia r, #curIndent c)
                    in
                      SOME (withUpdatedFocus (c, #value r, chIndent, fr :: #frames c, 0, 0, 0))
                    end
                  else find (i + 1, rest, it :: leftRev)
          in
            find (0, items, [])
          end
      | _ => NONE

  fun nextSibling ({frames = [], ...} : cursor) : cursor option = NONE
    | nextSibling (c as {frames = ArrFrame {openTok, leftRev, curItem, right = (nextIt as JsonCst.ArrItem nr) :: rs, trailingTrivia, closeTok, index, indent} :: rest, focus, ...}) =
        let
          val prevIt = withArrItemValue (curItem, focus)
          val fr' = ArrFrame {
            openTok = openTok, leftRev = prevIt :: leftRev, curItem = nextIt, right = rs,
            trailingTrivia = trailingTrivia, closeTok = closeTok,
            index = index + 1, indent = indent
          }
          val chIndent = itemIndent (#source c, #leadTrivia nr, indent)
        in
          SOME (withUpdatedFocus (c, #value nr, chIndent, fr' :: rest, 0, 0, 0))
        end
    | nextSibling (c as {frames = ObjFrame {openTok, leftRev, curMember, right = (nextM as JsonCst.ObjMember nr) :: rs, trailingTrivia, closeTok, indent} :: rest, focus, ...}) =
        let
          val prevM = withObjMemberValue (curMember, focus)
          val fr' = ObjFrame {
            openTok = openTok, leftRev = prevM :: leftRev, curMember = nextM, right = rs,
            trailingTrivia = trailingTrivia, closeTok = closeTok,
            indent = indent
          }
          val chIndent = itemIndent (#source c, #leadTrivia nr, indent)
        in
          SOME (withUpdatedFocus (c, #value nr, chIndent, fr' :: rest, 0, 0, 0))
        end
    | nextSibling _ = NONE

  fun prevSibling ({frames = [], ...} : cursor) : cursor option = NONE
    | prevSibling (c as {frames = ArrFrame {openTok, leftRev = (prevIt as JsonCst.ArrItem pr) :: ls, curItem, right, trailingTrivia, closeTok, index, indent} :: rest, focus, ...}) =
        let
          val curIt' = withArrItemValue (curItem, focus)
          val fr' = ArrFrame {
            openTok = openTok, leftRev = ls, curItem = prevIt, right = curIt' :: right,
            trailingTrivia = trailingTrivia, closeTok = closeTok,
            index = index - 1, indent = indent
          }
          val chIndent = itemIndent (#source c, #leadTrivia pr, indent)
        in
          SOME (withUpdatedFocus (c, #value pr, chIndent, fr' :: rest, 0, 0, 0))
        end
    | prevSibling (c as {frames = ObjFrame {openTok, leftRev = (prevM as JsonCst.ObjMember pr) :: ls, curMember, right, trailingTrivia, closeTok, indent} :: rest, focus, ...}) =
        let
          val curM' = withObjMemberValue (curMember, focus)
          val fr' = ObjFrame {
            openTok = openTok, leftRev = ls, curMember = prevM, right = curM' :: right,
            trailingTrivia = trailingTrivia, closeTok = closeTok,
            indent = indent
          }
          val chIndent = itemIndent (#source c, #leadTrivia pr, indent)
        in
          SOME (withUpdatedFocus (c, #value pr, chIndent, fr' :: rest, 0, 0, 0))
        end
    | prevSibling _ = NONE

  fun children (c : cursor) : cursor list =
    let
      fun go (NONE, acc) = List.rev acc
        | go (SOME cur, acc) = go (nextSibling cur, cur :: acc)
    in
      go (firstChild c, [])
    end

  fun stepOf (c : cursor) : string =
    case #frames c of
      [] => "  "
    | ArrFrame {openTok = _, leftRev, curItem, right, trailingTrivia, closeTok = _, index = _, indent} :: _ =>
        let
          val items = List.revAppend (leftRev, curItem :: right)
          val st = JsonCst.inferArrStyle (#source c, items, trailingTrivia, indent, #eol c, allowCommentsOf (#cfg c))
        in #step st end
    | ObjFrame {openTok = _, leftRev, curMember, right, trailingTrivia, closeTok = _, indent} :: _ =>
        let
          val ms = List.revAppend (leftRev, curMember :: right)
          val st = JsonCst.inferObjStyle (#source c, ms, trailingTrivia, indent, #eol c, allowCommentsOf (#cfg c))
        in #step st end

  fun replaceValue (v : Json.value) (c : cursor) : cursor =
    let
      val nd' = JsonCst.formatDirtyValue (v, #curIndent c, stepOf c, #eol c)
    in
      withUpdatedFocus (c, nd', #curIndent c, #frames c, 1, 0, 0)
    end

  fun modifyValue (f : Json.value -> Json.value) (c : cursor) : cursor =
    replaceValue (f (currentValue c)) c

  fun delete ({frames = [], ...} : cursor) : cursor option = NONE
    | delete (c as {frames = ArrFrame {openTok, leftRev, curItem, right, trailingTrivia, closeTok, index = _, indent} :: rest, ...}) =
        let
          val allowT = allowCommentsOf (#cfg c)
          val style = JsonCst.inferArrStyle (#source c, List.revAppend (leftRev, curItem :: right), trailingTrivia, indent, #eol c, allowT)
          val its' = JsonCst.fixItemsAfterDelete (#source c, List.revAppend (leftRev, right), #useTrailingComma style, #multiLine style)
          val trail' =
            if List.null its' andalso JsonCst.isWhitespaceOnly (JsonCst.rawToString (#source c, trailingTrivia))
            then JsonCst.Dirty "" else trailingTrivia
          val pNode = JsonCst.NArray {
            raw = NONE, openTok = openTok, items = its', trailingTrivia = trail', closeTok = closeTok
          }
        in
          SOME (withUpdatedFocus (c, pNode, indent, rest, 0, 0, 1))
        end
    | delete (c as {frames = ObjFrame {openTok, leftRev, curMember, right, trailingTrivia, closeTok, indent} :: rest, ...}) =
        let
          val allowT = allowCommentsOf (#cfg c)
          val style = JsonCst.inferObjStyle (#source c, List.revAppend (leftRev, curMember :: right), trailingTrivia, indent, #eol c, allowT)
          val ms' = JsonCst.fixMembersAfterDelete (#source c, List.revAppend (leftRev, right), #useTrailingComma style, #multiLine style)
          val trail' =
            if List.null ms' andalso JsonCst.isWhitespaceOnly (JsonCst.rawToString (#source c, trailingTrivia))
            then JsonCst.Dirty "" else trailingTrivia
          val pNode = JsonCst.NObject {
            raw = NONE, openTok = openTok, members = ms', trailingTrivia = trail', closeTok = closeTok
          }
        in
          SOME (withUpdatedFocus (c, pNode, indent, rest, 0, 0, 1))
        end

  fun insertAfterArray (v : Json.value) (c : cursor) : cursor =
    case #frames c of
      ArrFrame {openTok, leftRev, curItem, right, trailingTrivia, closeTok, index, indent} :: rest =>
        let
          val allowT = allowCommentsOf (#cfg c)
          val style = JsonCst.inferArrStyle (#source c, List.revAppend (leftRev, curItem :: right), trailingTrivia, indent, #eol c, allowT)
          val curItem' = JsonCst.ensureItemComma curItem
          val isLast = List.null right
          val hasComma = not isLast orelse #useTrailingComma style
          val newIt = JsonCst.mkNewItem (v, style, false, hasComma)
          val fr' = ArrFrame {
            openTok = openTok, leftRev = leftRev, curItem = curItem', right = newIt :: right,
            trailingTrivia = trailingTrivia, closeTok = closeTok, index = index, indent = indent
          }
        in
          withUpdatedFocus (c, #focus c, #curIndent c, fr' :: rest, 0, 1, 0)
        end
    | _ => fail (JsonPos.Pointer, "E_CURSOR_ARRAY", "insertAfterArray requires focus on an array element")

  fun insertAfterKey (newKey : string, v : Json.value) (c : cursor) : cursor =
    case #frames c of
      ObjFrame {openTok, leftRev, curMember, right, trailingTrivia, closeTok, indent} :: rest =>
        let
          val allowT = allowCommentsOf (#cfg c)
          val style = JsonCst.inferObjStyle (#source c, List.revAppend (leftRev, curMember :: right), trailingTrivia, indent, #eol c, allowT)
          val curMember' = JsonCst.ensureMemberComma curMember
          val isLast = List.null right
          val hasComma = not isLast orelse #useTrailingComma style
          val newMem = JsonCst.mkNewMember (newKey, v, style, false, hasComma)
          val fr' = ObjFrame {
            openTok = openTok, leftRev = leftRev, curMember = curMember', right = newMem :: right,
            trailingTrivia = trailingTrivia, closeTok = closeTok, indent = indent
          }
        in
          withUpdatedFocus (c, #focus c, #curIndent c, fr' :: rest, 0, 1, 0)
        end
    | _ => fail (JsonPos.Pointer, "E_CURSOR_OBJECT", "insertAfterKey requires focus on an object member")

  fun setHeaderComment (opt : string option) (c : cursor) : cursor =
    let val () = requireCommentDialect (#cfg c) in
      case #frames c of
        [] =>
          let
            val lead' = JsonCst.replaceHeaderComment (#cfg c, JsonCst.rawToString (#source c, #leadTrivia c), opt, #eol c, true)
          in
            {
              source = #source c, cfg = #cfg c, bom = #bom c, eol = #eol c,
              leadTrivia = lead', trailTrivia = #trailTrivia c,
              rewritten = #rewritten c + 1, inserted = #inserted c, deleted = #deleted c,
              focus = #focus c, curIndent = #curIndent c, frames = []
            }
          end
      | ArrFrame {openTok, leftRev, curItem = JsonCst.ArrItem it, right, trailingTrivia, closeTok, index, indent} :: rest =>
          let
            val lead' = JsonCst.replaceHeaderComment (#cfg c, JsonCst.rawToString (#source c, #leadTrivia it), opt, #eol c, false)
            val curItem' = JsonCst.ArrItem {
              leadTrivia = lead', value = #value it,
              afterValTrivia = #afterValTrivia it, comma = #comma it, inlineTrivia = #inlineTrivia it
            }
            val fr' = ArrFrame {
              openTok = openTok, leftRev = leftRev, curItem = curItem', right = right,
              trailingTrivia = trailingTrivia, closeTok = closeTok, index = index, indent = indent
            }
          in
            withUpdatedFocus (c, #focus c, #curIndent c, fr' :: rest, 1, 0, 0)
          end
      | ObjFrame {openTok, leftRev, curMember = JsonCst.ObjMember m, right, trailingTrivia, closeTok, indent} :: rest =>
          let
            val lead' = JsonCst.replaceHeaderComment (#cfg c, JsonCst.rawToString (#source c, #leadTrivia m), opt, #eol c, false)
            val curMember' = JsonCst.ObjMember {
              leadTrivia = lead', key = #key m, keyRaw = #keyRaw m,
              afterKeyTrivia = #afterKeyTrivia m, colon = #colon m, beforeValTrivia = #beforeValTrivia m,
              value = #value m, afterValTrivia = #afterValTrivia m, comma = #comma m, inlineTrivia = #inlineTrivia m
            }
            val fr' = ObjFrame {
              openTok = openTok, leftRev = leftRev, curMember = curMember', right = right,
              trailingTrivia = trailingTrivia, closeTok = closeTok, indent = indent
            }
          in
            withUpdatedFocus (c, #focus c, #curIndent c, fr' :: rest, 1, 0, 0)
          end
    end

  fun setInlineComment (opt : string option) (c : cursor) : cursor =
    let
      val () = requireCommentDialect (#cfg c)
      val src = #source c
      val eol = #eol c
      val inl = JsonCst.replaceInlineComment (#cfg c, opt)
      val needNl = Option.isSome opt
    in
      case #frames c of
        [] =>
          let
            val trail' = JsonCst.Dirty (JsonCst.rawToString (src, inl) ^ eol)
          in
            {
              source = src, cfg = #cfg c, bom = #bom c, eol = eol,
              leadTrivia = #leadTrivia c, trailTrivia = trail',
              rewritten = #rewritten c + 1, inserted = #inserted c, deleted = #deleted c,
              focus = #focus c, curIndent = #curIndent c, frames = []
            }
          end
      | ArrFrame {openTok, leftRev, curItem = JsonCst.ArrItem it, right, trailingTrivia, closeTok, index, indent} :: rest =>
          let
            val curItem' = JsonCst.ArrItem {
              leadTrivia = #leadTrivia it, value = #value it,
              afterValTrivia = #afterValTrivia it, comma = #comma it,
              inlineTrivia = inl
            }
            val (right', trail') =
              if needNl then
                case right of
                  [] => ([], JsonCst.ensureLeadingNewline (src, trailingTrivia, eol))
                | JsonCst.ArrItem ni :: tail =>
                    (JsonCst.ArrItem {
                       leadTrivia = JsonCst.ensureLeadingNewline (src, #leadTrivia ni, eol),
                       value = #value ni, afterValTrivia = #afterValTrivia ni,
                       comma = #comma ni, inlineTrivia = #inlineTrivia ni
                     } :: tail, trailingTrivia)
              else (right, trailingTrivia)
            val fr' = ArrFrame {
              openTok = openTok, leftRev = leftRev, curItem = curItem', right = right',
              trailingTrivia = trail', closeTok = closeTok, index = index, indent = indent
            }
          in
            withUpdatedFocus (c, #focus c, #curIndent c, fr' :: rest, 1, 0, 0)
          end
      | ObjFrame {openTok, leftRev, curMember = JsonCst.ObjMember m, right, trailingTrivia, closeTok, indent} :: rest =>
          let
            val curMember' = JsonCst.ObjMember {
              leadTrivia = #leadTrivia m, key = #key m, keyRaw = #keyRaw m,
              afterKeyTrivia = #afterKeyTrivia m, colon = #colon m, beforeValTrivia = #beforeValTrivia m,
              value = #value m, afterValTrivia = #afterValTrivia m, comma = #comma m,
              inlineTrivia = inl
            }
            val (right', trail') =
              if needNl then
                case right of
                  [] => ([], JsonCst.ensureLeadingNewline (src, trailingTrivia, eol))
                | JsonCst.ObjMember nm :: tail =>
                    (JsonCst.ObjMember {
                       leadTrivia = JsonCst.ensureLeadingNewline (src, #leadTrivia nm, eol),
                       key = #key nm, keyRaw = #keyRaw nm, afterKeyTrivia = #afterKeyTrivia nm,
                       colon = #colon nm, beforeValTrivia = #beforeValTrivia nm, value = #value nm,
                       afterValTrivia = #afterValTrivia nm, comma = #comma nm, inlineTrivia = #inlineTrivia nm
                     } :: tail, trailingTrivia)
              else (right, trailingTrivia)
            val fr' = ObjFrame {
              openTok = openTok, leftRev = leftRev, curMember = curMember', right = right',
              trailingTrivia = trail', closeTok = closeTok, indent = indent
            }
          in
            withUpdatedFocus (c, #focus c, #curIndent c, fr' :: rest, 1, 0, 0)
          end
    end

  fun toDoc (c : cursor) : JsonDoc.doc =
    let val r = root c in
      JsonCst.Doc {
        source = #source r,
        cfg = #cfg r,
        bom = #bom r,
        eol = #eol r,
        leadTrivia = #leadTrivia r,
        root = #focus r,
        trailTrivia = #trailTrivia r,
        rewritten = #rewritten r,
        inserted = #inserted r,
        deleted = #deleted r
      }
    end
end
