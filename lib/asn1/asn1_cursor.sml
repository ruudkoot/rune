(* Implements: ASN1_CURSOR *)
structure Asn1Cursor :> ASN1_CURSOR =
struct
  structure C = Asn1Cst

  (* Genuine O(1) Huet zipper directly over `Asn1Cst.cst_node` with
     breadcrumb frames so sibling, parent, child, and local edit operations
     never re-walk from the root while untouched CST spans remain shared. *)

  type crumb = {
    tag : Asn1Tag.tag,
    raw : (int * int) option,
    indefinite : bool,
    leftRev : C.cst_node list,
    leftCount : int,
    right : C.cst_node list
  }

  type pem_ctx = {
    originalLen : int,
    items : C.pem_item list,
    pemIdx : int,
    label : string,
    headers : (string * string) list,
    wasClean : bool,
    lineWidth : int,
    lineEnding : string,
    docInserted : int,
    docDeleted : int
  }

  type cursor = {
    pem : pem_ctx option,
    source : Word8Vector.vector,
    focus : C.cst_node,
    focusDirty : bool,
    crumbs : crumb list,
    depth : int,
    inserted : int,
    deleted : int
  }

  fun isDirtyNode nd =
    case nd of
        C.CstPrim {raw = NONE, ...} => true
      | C.CstPrim {raw = SOME _, ...} => false
      | C.CstConstr {raw = NONE, ...} => true
      | C.CstConstr {raw = SOME _, ...} => false

  fun initFromBin (pemOpt, bd : C.bin_doc) : cursor = {
    pem = pemOpt,
    source = #source bd,
    focus = #root bd,
    focusDirty = isDirtyNode (#root bd),
    crumbs = [],
    depth = 0,
    inserted = #inserted bd,
    deleted = #deleted bd
  }

  fun findPemEntry (items, targetIdx) =
    let
      fun lp (_, []) = NONE
        | lp (k, C.PemEntry e :: rest) = if k = targetIdx then SOME e else lp (k + 1, rest)
        | lp (k, C.PemTrivia _ :: rest) = lp (k, rest)
    in lp (0, items) end

  fun fromPemBlock (d, idx) =
    case d of
        C.DocBinary _ => NONE
      | C.DocPem {originalLen, items, inserted, deleted} =>
          (case findPemEntry (items, idx) of
               NONE => NONE
             | SOME e =>
                 let
                   val pctx : pem_ctx = {
                     originalLen = originalLen,
                     items = items,
                     pemIdx = idx,
                     label = #label e,
                     headers = #headers e,
                     wasClean = isSome (#rawText e),
                     lineWidth = #lineWidth e,
                     lineEnding = #lineEnding e,
                     docInserted = inserted,
                     docDeleted = deleted
                   }
                 in
                   SOME (initFromBin (SOME pctx, #binDoc e))
                 end)

  fun fromDoc d : cursor =
    case d of
        C.DocBinary bd => initFromBin (NONE, bd)
      | C.DocPem _ =>
          (case fromPemBlock (d, 0) of
               SOME c => c
             | NONE => C.cstFail (Asn1Pos.Pem, "E_PEM_NONE", "PEM bundle contains no entries", 0))

  fun up (c as {pem, source, focus, focusDirty, crumbs, depth, inserted, deleted} : cursor) =
    case crumbs of
        [] => NONE
      | ({tag, raw, indefinite, leftRev, right, ...} :: rest) =>
          let
            val dirty' = focusDirty orelse not (isSome raw)
            val raw' = if dirty' then NONE else raw
            val parentNode = C.CstConstr {
              tag = tag,
              raw = raw',
              indefinite = indefinite,
              children = List.revAppend (leftRev, focus :: right)
            }
          in
            SOME {
              pem = pem,
              source = source,
              focus = parentNode,
              focusDirty = dirty',
              crumbs = rest,
              depth = depth - 1,
              inserted = inserted,
              deleted = deleted
            }
          end

  fun top c =
    case up c of
        NONE => c
      | SOME c' => top c'

  fun mapPemEntry (items, targetIdx, f) =
    let
      fun lp (_, []) = items
        | lp (k, C.PemEntry e :: rest) =
            if k = targetIdx then C.PemEntry (f e) :: rest
            else C.PemEntry e :: lp (k + 1, rest)
        | lp (k, C.PemTrivia t :: rest) = C.PemTrivia t :: lp (k, rest)
    in lp (0, items) end

  fun toDoc (c : cursor) : Asn1Doc.doc =
    let
      val r = top c
      val bd : C.bin_doc = {
        source = #source r,
        root = #focus r,
        inserted = #inserted r,
        deleted = #deleted r
      }
    in
      case #pem r of
          NONE => C.DocBinary bd
        | SOME {originalLen, items, pemIdx, label, headers, wasClean,
                lineWidth, lineEnding, docInserted, docDeleted} =>
            let
              val modified = #focusDirty r orelse #inserted r > 0 orelse #deleted r > 0 orelse not wasClean
              val items' =
                if not modified then items
                else
                  mapPemEntry (items, pemIdx, fn _ => {
                    label = label,
                    headers = headers,
                    rawText = NONE,
                    lineWidth = lineWidth,
                    lineEnding = lineEnding,
                    binDoc = bd
                  })
            in
              C.DocPem {originalLen = originalLen, items = items', inserted = docInserted, deleted = docDeleted}
            end
    end

  fun node ({focus, ...} : cursor) = C.cstToTlv focus
  fun tag ({focus, ...} : cursor) = C.tagOfCst focus
  fun rawBytes ({source, focus, ...} : cursor) = C.emitNode (source, focus)

  fun path ({pem, crumbs, ...} : cursor) =
    let
      val base = case pem of SOME p => [Asn1Path.PemIndex (#pemIdx p)] | NONE => []
      val steps = List.rev (List.map (fn fr => Asn1Path.Index (#leftCount fr)) crumbs)
    in
      Asn1Path.fromSegments (base @ steps)
    end

  fun depth ({depth = d, ...} : cursor) = d

  fun splitAt (xs, idx) =
    let
      fun lp (0, leftRev, x :: right) = SOME (leftRev, x, right)
        | lp (k, leftRev, x :: right) = lp (k - 1, x :: leftRev, right)
        | lp (_, _, []) = NONE
    in
      if idx < 0 then NONE else lp (idx, [], xs)
    end

  fun nthChild (c as {pem, source, focus, focusDirty, crumbs, depth, inserted, deleted} : cursor, i) =
    case focus of
        C.CstPrim _ => NONE
      | C.CstConstr {tag, raw, indefinite, children} =>
          let
            val n = length children
            val idx = if i < 0 then n + i else i
            val parentRaw = if focusDirty then NONE else raw
          in
            case splitAt (children, idx) of
                NONE => NONE
              | SOME (leftRev, ch, right) =>
                  let
                    val fr : crumb = {
                      tag = tag,
                      raw = parentRaw,
                      indefinite = indefinite,
                      leftRev = leftRev,
                      leftCount = idx,
                      right = right
                    }
                  in
                    SOME {
                      pem = pem,
                      source = source,
                      focus = ch,
                      focusDirty = isDirtyNode ch,
                      crumbs = fr :: crumbs,
                      depth = depth + 1,
                      inserted = inserted,
                      deleted = deleted
                    }
                  end
          end

  fun firstChild c = nthChild (c, 0)
  fun lastChild c = nthChild (c, ~1)

  fun findTag (c as {pem, source, focus, focusDirty, crumbs, depth, inserted, deleted} : cursor, tg) =
    case focus of
        C.CstPrim _ => NONE
      | C.CstConstr {tag, raw, indefinite, children} =>
          let
            val parentRaw = if focusDirty then NONE else raw
            fun lp (_, _, []) = NONE
              | lp (idx, leftRev, ch :: right) =
                  if Asn1Tag.sameIdentity (C.tagOfCst ch, tg) then
                    let
                      val fr : crumb = {
                        tag = tag,
                        raw = parentRaw,
                        indefinite = indefinite,
                        leftRev = leftRev,
                        leftCount = idx,
                        right = right
                      }
                    in
                      SOME {
                        pem = pem,
                        source = source,
                        focus = ch,
                        focusDirty = isDirtyNode ch,
                        crumbs = fr :: crumbs,
                        depth = depth + 1,
                        inserted = inserted,
                        deleted = deleted
                      }
                    end
                  else lp (idx + 1, ch :: leftRev, right)
          in
            lp (0, [], children)
          end

  fun markDirtyCrumb (fr : crumb, dirty) : crumb =
    if dirty andalso isSome (#raw fr) then {
      tag = #tag fr, raw = NONE, indefinite = #indefinite fr,
      leftRev = #leftRev fr, leftCount = #leftCount fr, right = #right fr
    }
    else fr

  fun nextSibling ({pem, source, focus, focusDirty, crumbs, depth, inserted, deleted} : cursor) =
    case crumbs of
        [] => NONE
      | (fr :: rest) =>
          (case #right fr of
               [] => NONE
             | nxt :: rs =>
                 let
                   val fr0 = markDirtyCrumb (fr, focusDirty)
                   val fr' : crumb = {
                     tag = #tag fr0,
                     raw = #raw fr0,
                     indefinite = #indefinite fr0,
                     leftRev = focus :: #leftRev fr0,
                     leftCount = #leftCount fr0 + 1,
                     right = rs
                   }
                 in
                   SOME {
                     pem = pem,
                     source = source,
                     focus = nxt,
                     focusDirty = isDirtyNode nxt,
                     crumbs = fr' :: rest,
                     depth = depth,
                     inserted = inserted,
                     deleted = deleted
                   }
                 end)

  fun prevSibling ({pem, source, focus, focusDirty, crumbs, depth, inserted, deleted} : cursor) =
    case crumbs of
        [] => NONE
      | (fr :: rest) =>
          (case #leftRev fr of
               [] => NONE
             | prv :: ls =>
                 let
                   val fr0 = markDirtyCrumb (fr, focusDirty)
                   val fr' : crumb = {
                     tag = #tag fr0,
                     raw = #raw fr0,
                     indefinite = #indefinite fr0,
                     leftRev = ls,
                     leftCount = #leftCount fr0 - 1,
                     right = focus :: #right fr0
                   }
                 in
                   SOME {
                     pem = pem,
                     source = source,
                     focus = prv,
                     focusDirty = isDirtyNode prv,
                     crumbs = fr' :: rest,
                     depth = depth,
                     inserted = inserted,
                     deleted = deleted
                   }
                 end)

  fun goto (d, p) =
    let
      val segs = Asn1Path.segments p
      val (startOpt, rest0) =
        case (d, segs) of
            (C.DocBinary _, Asn1Path.PemIndex 0 :: rest) => (SOME (fromDoc d), rest)
          | (_, Asn1Path.PemIndex k :: rest) => (fromPemBlock (d, k), rest)
          | _ => (SOME (fromDoc d), segs)
      fun walk (_, []) = NONE
        | walk (c, seg :: more) =
            let
              val nextOpt =
                case seg of
                    Asn1Path.Index i => nthChild (c, i)
                  | Asn1Path.ByTag tg => findTag (c, tg)
                  | _ => NONE
            in
              case (nextOpt, more) of
                  (NONE, _) => NONE
                | (SOME c', []) => SOME c'
                | (SOME c', _) => walk (c', more)
            end
    in
      case (startOpt, rest0) of
          (NONE, _) => NONE
        | (SOME c0, []) => SOME c0
        | (SOME c0, _) => walk (c0, rest0)
    end

  fun replaceTlv ({pem, source, crumbs, depth, inserted, deleted, ...} : cursor, t) = {
    pem = pem,
    source = source,
    focus = C.cstFromTlv t,
    focusDirty = true,
    crumbs = crumbs,
    depth = depth,
    inserted = inserted,
    deleted = deleted
  }

  fun replaceValue (c, v) = replaceTlv (c, Asn1.toTlv Asn1Config.der v)

  fun modifyTlv (c, f) = replaceTlv (c, f (node c))

  fun insertBefore ({pem, source, focus, focusDirty, crumbs, depth, inserted, deleted} : cursor, t) =
    case crumbs of
        [] => C.cstFail (Asn1Pos.Path, "E_INSERT_ROOT", "cannot insert sibling before root TLV", 0)
      | (fr :: rest) =>
          let
            val fr' : crumb = {
              tag = #tag fr,
              raw = NONE,
              indefinite = #indefinite fr,
              leftRev = C.cstFromTlv t :: #leftRev fr,
              leftCount = #leftCount fr + 1,
              right = #right fr
            }
          in
            {
              pem = pem,
              source = source,
              focus = focus,
              focusDirty = focusDirty,
              crumbs = fr' :: rest,
              depth = depth,
              inserted = inserted + 1,
              deleted = deleted
            }
          end

  fun insertAfter ({pem, source, focus, focusDirty, crumbs, depth, inserted, deleted} : cursor, t) =
    case crumbs of
        [] => C.cstFail (Asn1Pos.Path, "E_INSERT_ROOT", "cannot insert sibling after root TLV", 0)
      | (fr :: rest) =>
          let
            val fr' : crumb = {
              tag = #tag fr,
              raw = NONE,
              indefinite = #indefinite fr,
              leftRev = #leftRev fr,
              leftCount = #leftCount fr,
              right = C.cstFromTlv t :: #right fr
            }
          in
            {
              pem = pem,
              source = source,
              focus = focus,
              focusDirty = focusDirty,
              crumbs = fr' :: rest,
              depth = depth,
              inserted = inserted + 1,
              deleted = deleted
            }
          end

  fun appendChild ({pem, source, focus, crumbs, depth, inserted, deleted, ...} : cursor, t) =
    case focus of
        C.CstConstr {tag, indefinite, children, ...} => {
          pem = pem,
          source = source,
          focus = C.CstConstr {tag = tag, raw = NONE, indefinite = indefinite, children = children @ [C.cstFromTlv t]},
          focusDirty = true,
          crumbs = crumbs,
          depth = depth,
          inserted = inserted + 1,
          deleted = deleted
        }
      | C.CstPrim _ => C.cstFail (Asn1Pos.Path, "E_INSERT_PRIM", "cannot append child into primitive TLV", 0)

  fun delete ({pem, source, crumbs, depth, inserted, deleted, ...} : cursor) =
    case crumbs of
        [] => NONE
      | (fr :: rest) =>
          let
            val parentNode = C.CstConstr {
              tag = #tag fr,
              raw = NONE,
              indefinite = #indefinite fr,
              children = List.revAppend (#leftRev fr, #right fr)
            }
          in
            SOME {
              pem = pem,
              source = source,
              focus = parentNode,
              focusDirty = true,
              crumbs = rest,
              depth = depth - 1,
              inserted = inserted,
              deleted = deleted + 1
            }
          end

  fun reencodeDer ({pem, source, focus, crumbs, depth, inserted, deleted, ...} : cursor) = {
    pem = pem,
    source = source,
    focus = C.reencodeNodeDer (source, focus),
    focusDirty = true,
    crumbs = crumbs,
    depth = depth,
    inserted = inserted,
    deleted = deleted
  }
end
