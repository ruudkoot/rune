(* Genuine pure functional O(1) Huet CST zipper over TomlDoc.doc (docs/plans/lib/toml.md, M8). *)

(* Implements: TOML_CURSOR *)
structure TomlCursor :> TOML_CURSOR =
struct
  type entry_meta = {
    secId : int,
    entry : TomlCst.cst_entry,
    dirty : bool
  }

  datatype znode =
      ZScalar of TomlCst.cst_val
    | ZArray of {
        layout : TomlCst.array_layout,
        indent : string,
        trailingComma : bool,
        dirty : bool,
        items : zarr_item list
      }
    | ZInline of {
        multiline : bool,
        indent : string,
        trailingComma : bool,
        dirty : bool,
        entries : zinline_entry list
      }
    | ZTable of {
        secOpt : TomlCst.cst_section option,
        dirtySec : bool,
        dirtyTree : bool,
        children : table_child list
      }
    | ZAot of {
        pathKeys : string list,
        dirtyTree : bool,
        elems : znode list
      }

  withtype zarr_item = {
    leadingTrivia : string,
    node : znode,
    inlineComment : string option
  }
  and zinline_entry = {
    leadingTrivia : string,
    keyParts : string list,
    keyRaw : string,
    eqRaw : string,
    node : znode,
    inlineComment : string option
  }
  and table_child = {
    key : string,
    entryMeta : entry_meta option,
    node : znode
  }

  datatype frame =
      TableFrame of {
        secOpt : TomlCst.cst_section option,
        dirtySec : bool,
        dirtyParent : bool,
        leftRev : table_child list,
        cur : table_child,
        right : table_child list
      }
    | AotFrame of {
        key : string,
        pathKeys : string list,
        dirtyParent : bool,
        leftRev : znode list,
        cur : znode,
        right : znode list,
        index : int
      }
    | ArrayFrame of {
        layout : TomlCst.array_layout,
        indent : string,
        trailingComma : bool,
        dirtyParent : bool,
        leftRev : zarr_item list,
        cur : zarr_item,
        right : zarr_item list,
        index : int
      }
    | InlineFrame of {
        multiline : bool,
        indent : string,
        trailingComma : bool,
        dirtyParent : bool,
        leftRev : zinline_entry list,
        cur : zinline_entry,
        right : zinline_entry list
      }

  type cursor = {
    baseDoc : TomlCst.doc,
    nextSecId : int,
    insertedDelta : int,
    deletedDelta : int,
    focus : znode,
    focusDirty : bool,
    frames : frame list
  }

  fun curError (cat, code, msg) =
    raise TomlPos.TomlError {
      category = cat,
      code = code,
      message = msg,
      span = TomlPos.emptySpan,
      context = NONE
    }

  (* ---- Conversion between cst_val and znode ---- *)

  fun cstValToZnode (cv : TomlCst.cst_val) : znode =
    case cv of
      TomlCst.DirtyArray {layout, indent, trailingComma, items} =>
        ZArray {
          layout = layout,
          indent = indent,
          trailingComma = trailingComma,
          dirty = true,
          items = List.map (fn it => {
            leadingTrivia = #leadingTrivia it,
            node = cstValToZnode (#value it),
            inlineComment = #inlineComment it
          }) items
        }
    | TomlCst.DirtyInlineTable {multiline, indent, trailingComma, entries} =>
        ZInline {
          multiline = multiline,
          indent = indent,
          trailingComma = trailingComma,
          dirty = true,
          entries = List.map (fn e => {
            leadingTrivia = #leadingTrivia e,
            keyParts = #keyParts e,
            keyRaw = #keyRaw e,
            eqRaw = #eqRaw e,
            node = cstValToZnode (#value e),
            inlineComment = #inlineComment e
          }) entries
        }
    | _ => ZScalar cv

  fun znodeToValue (nd : znode) : Toml.value =
    case nd of
      ZScalar cv => TomlCst.evalCstVal cv
    | ZArray {items, ...} =>
        Toml.Array (List.map (fn it => znodeToValue (#node it)) items)
    | ZInline {entries, ...} =>
        let
          fun insDotted ([], _, kvs) = kvs
            | insDotted ([k], vv, kvs) =
                let
                  fun repl [] = [(k, vv)]
                    | repl ((k0, v0) :: rest) = if k0 = k then (k, vv) :: rest else (k0, v0) :: repl rest
                in repl kvs end
            | insDotted (k :: ks, vv, kvs) =
                let
                  fun upd [] = [(k, Toml.Table (insDotted (ks, vv, [])))]
                    | upd ((k0, Toml.Table sub) :: rest) =
                        if k0 = k then (k0, Toml.Table (insDotted (ks, vv, sub))) :: rest
                        else (k0, Toml.Table sub) :: upd rest
                    | upd (kv :: rest) = kv :: upd rest
                in upd kvs end
        in
          Toml.Table (List.foldl (fn (e, acc) => insDotted (#keyParts e, znodeToValue (#node e), acc)) [] entries)
        end
    | ZTable {children, ...} =>
        Toml.Table (List.map (fn ch => (#key ch, znodeToValue (#node ch))) children)
    | ZAot {elems, ...} =>
        Toml.Array (List.map znodeToValue elems)

  fun znodeToCstVal (d : TomlCst.doc, nd : znode) : TomlCst.cst_val =
    case nd of
      ZScalar cv => cv
    | ZArray {layout, indent, trailingComma, items, ...} =>
        TomlCst.DirtyArray {
          layout = layout,
          indent = indent,
          trailingComma = trailingComma,
          items = List.map (fn it => {
            leadingTrivia = #leadingTrivia it,
            value = znodeToCstVal (d, #node it),
            inlineComment = #inlineComment it
          }) items
        }
    | ZInline {multiline, indent, trailingComma, entries, ...} =>
        TomlCst.DirtyInlineTable {
          multiline = multiline,
          indent = indent,
          trailingComma = trailingComma,
          entries = List.map (fn e => {
            leadingTrivia = #leadingTrivia e,
            keyParts = #keyParts e,
            keyRaw = #keyRaw e,
            eqRaw = #eqRaw e,
            value = znodeToCstVal (d, #node e),
            inlineComment = #inlineComment e
          }) entries
        }
    | ZTable _ => TomlCst.makeFreshVal (d, znodeToValue nd)
    | ZAot _ => TomlCst.makeFreshVal (d, znodeToValue nd)

  fun expandArray (d : TomlCst.doc, indent : string, nd : znode)
      : (TomlCst.array_layout * string * bool * zarr_item list) option =
    case nd of
      ZArray {layout, indent = ind, trailingComma, items, ...} =>
        SOME (layout, ind, trailingComma, items)
    | ZScalar (TomlCst.CleanVal {span = (lo, hi), value = Toml.Array _}) =>
        (case TomlCst.expandCleanArray (#cfg d, #source d, lo, hi, indent) of
           TomlCst.DirtyArray {layout, indent = ind, trailingComma, items} =>
             SOME (layout, ind, trailingComma,
                   List.map (fn it => {
                     leadingTrivia = #leadingTrivia it,
                     node = cstValToZnode (#value it),
                     inlineComment = #inlineComment it
                   }) items)
         | _ => NONE)
    | ZScalar (TomlCst.DirtyScalar {value = Toml.Array xs, ...}) =>
        SOME (TomlCst.SingleLine, indent, false,
              List.map (fn x => {
                leadingTrivia = "",
                node = ZScalar (TomlCst.makeFreshVal (d, x)),
                inlineComment = NONE
              }) xs)
    | _ => NONE

  fun expandInlineTable (d : TomlCst.doc, indent : string, nd : znode)
      : (bool * string * bool * zinline_entry list) option =
    case nd of
      ZInline {multiline, indent = ind, trailingComma, entries, ...} =>
        SOME (multiline, ind, trailingComma, entries)
    | ZScalar (TomlCst.CleanVal {span = (lo, hi), value = Toml.Table _}) =>
        (case TomlCst.expandCleanInlineTable (#cfg d, #source d, lo, hi, indent) of
           TomlCst.DirtyInlineTable {multiline, indent = ind, trailingComma, entries} =>
             SOME (multiline, ind, trailingComma,
                   List.map (fn e => {
                     leadingTrivia = #leadingTrivia e,
                     keyParts = #keyParts e,
                     keyRaw = #keyRaw e,
                     eqRaw = #eqRaw e,
                     node = cstValToZnode (#value e),
                     inlineComment = #inlineComment e
                   }) entries)
         | _ => NONE)
    | ZScalar (TomlCst.DirtyScalar {value = Toml.Table kvs, ...}) =>
        SOME (false, indent, false,
              List.map (fn (k, v) => {
                leadingTrivia = "",
                keyParts = [k],
                keyRaw = TomlEmitter.formatKey k,
                eqRaw = " = ",
                node = ZScalar (TomlCst.makeFreshVal (d, v)),
                inlineComment = NONE
              }) kvs)
    | _ => NONE

  (* ---- Build CST-backed znode tree once on fromDoc ---- *)

  fun buildRootTree (d : TomlCst.doc) : znode =
    let
      fun emptyTbl secOpt =
        ZTable {secOpt = secOpt, dirtySec = false, dirtyTree = false, children = []}

      (* Insert a child into a ZTable, preserving insertion order and merging subtables. *)
      fun insertInTable (ZTable {secOpt, dirtySec, dirtyTree, children}, segs, childNodeFn) =
            (case segs of
               [] => ZTable {secOpt = secOpt, dirtySec = dirtySec, dirtyTree = dirtyTree, children = children}
             | [TomlPath.Key k] =>
                 let
                   fun upd [] = [{key = k, entryMeta = NONE, node = childNodeFn NONE}]
                     | upd ((ch as {key, entryMeta, node}) :: rest) =
                         if key = k then
                           {key = key, entryMeta = entryMeta, node = childNodeFn (SOME node)} :: rest
                         else ch :: upd rest
                 in
                   ZTable {secOpt = secOpt, dirtySec = dirtySec, dirtyTree = dirtyTree, children = upd children}
                 end
             | TomlPath.Key k :: rest =>
                 let
                   fun upd [] =
                         [{key = k, entryMeta = NONE, node = insertInTable (emptyTbl NONE, rest, childNodeFn)}]
                     | upd ((ch as {key, entryMeta, node}) :: restCh) =
                         if key = k then
                           {key = key, entryMeta = entryMeta, node = insertInTable (node, rest, childNodeFn)} :: restCh
                         else ch :: upd restCh
                 in
                   ZTable {secOpt = secOpt, dirtySec = dirtySec, dirtyTree = dirtyTree, children = upd children}
                 end
             | TomlPath.Index idx :: rest =>
                 (* Should not occur directly on ZTable *)
                 ZTable {secOpt = secOpt, dirtySec = dirtySec, dirtyTree = dirtyTree, children = children}
             | _ :: _ =>
                 ZTable {secOpt = secOpt, dirtySec = dirtySec, dirtyTree = dirtyTree, children = children})
        | insertInTable (ZAot {pathKeys, dirtyTree, elems}, TomlPath.Index idx :: rest, childNodeFn) =
            let
              fun ensureIdx (0, []) =
                    [if null rest then childNodeFn NONE else insertInTable (emptyTbl NONE, rest, childNodeFn)]
                | ensureIdx (0, el :: rs) =
                    (if null rest then childNodeFn (SOME el) else insertInTable (el, rest, childNodeFn)) :: rs
                | ensureIdx (n, []) = emptyTbl NONE :: ensureIdx (n - 1, [])
                | ensureIdx (n, el :: rs) = el :: ensureIdx (n - 1, rs)
            in
              ZAot {pathKeys = pathKeys, dirtyTree = dirtyTree, elems = ensureIdx (idx, elems)}
            end
        | insertInTable (other, _, _) = other

      fun insertEntryInTable (ZTable {secOpt, dirtySec, dirtyTree, children}, secId, e : TomlCst.cst_entry, keyParts) =
            (case keyParts of
               [] => ZTable {secOpt = secOpt, dirtySec = dirtySec, dirtyTree = dirtyTree, children = children}
             | [k] =>
                 let
                   val ch : table_child = {
                     key = k,
                     entryMeta = SOME {secId = secId, entry = e, dirty = false},
                     node = cstValToZnode (#value e)
                   }
                 in
                   ZTable {secOpt = secOpt, dirtySec = dirtySec, dirtyTree = dirtyTree, children = children @ [ch]}
                 end
             | k :: ks =>
                 let
                   fun upd [] =
                         [{key = k, entryMeta = NONE, node = insertEntryInTable (emptyTbl NONE, secId, e, ks)}]
                     | upd ((ch as {key, entryMeta, node}) :: rest) =
                         if key = k then
                           {key = key, entryMeta = entryMeta, node = insertEntryInTable (node, secId, e, ks)} :: rest
                         else ch :: upd rest
                 in
                   ZTable {secOpt = secOpt, dirtySec = dirtySec, dirtyTree = dirtyTree, children = upd children}
                 end)
        | insertEntryInTable (other, _, _, _) = other

      (* Fast O(N) insertion for a section's entries when all entries are single-key (common case) *)
      fun insertEntriesFast (tbl, secId, entries : TomlCst.cst_entry list) =
        let
          val allSingle = List.all (fn e => case #keyParts e of [_] => true | _ => false) entries
        in
          if allSingle then
            case tbl of
              ZTable {secOpt, dirtySec, dirtyTree, children} =>
                let
                  val newChs =
                    List.map (fn e =>
                      {key = hd (#keyParts e),
                       entryMeta = SOME {secId = secId, entry = e, dirty = false},
                       node = cstValToZnode (#value e)}) entries
                in
                  ZTable {secOpt = secOpt, dirtySec = dirtySec, dirtyTree = dirtyTree,
                          children = if null children then newChs else children @ newChs}
                end
            | _ => tbl
          else
            List.foldl (fn (e, acc) => insertEntryInTable (acc, secId, e, #keyParts e)) tbl entries
        end

      fun splitLast [] = NONE
        | splitLast [x] = SOME ([], x)
        | splitLast (x :: xs) = Option.map (fn (p, l) => (x :: p, l)) (splitLast xs)

      fun applySection (sec : TomlCst.cst_section, rootTbl : znode) : znode =
        case #kind sec of
          TomlCst.RootSection =>
            let
              val r0 =
                case rootTbl of
                  ZTable {children, ...} =>
                    ZTable {secOpt = SOME sec, dirtySec = false, dirtyTree = false, children = children}
                | _ => rootTbl
            in
              insertEntriesFast (r0, #id sec, #entries sec)
            end
        | TomlCst.StandardSection _ =>
            let
              val segs = #logicalPath sec
              fun mkSub existingOpt =
                let
                  val base =
                    case existingOpt of
                      SOME (ZTable {children, ...}) =>
                        ZTable {secOpt = SOME sec, dirtySec = false, dirtyTree = false, children = children}
                    | _ => emptyTbl (SOME sec)
                in
                  insertEntriesFast (base, #id sec, #entries sec)
                end
            in
              insertInTable (rootTbl, segs, mkSub)
            end
        | TomlCst.ArrayTableSection {path, ...} =>
            let
              val segs = #logicalPath sec
              val elemTbl = insertEntriesFast (emptyTbl (SOME sec), #id sec, #entries sec)
            in
              case splitLast segs of
                SOME (parentSegs, TomlPath.Index idx) =>
                  let
                    fun mkAot existingOpt =
                      let
                        val aot =
                          case existingOpt of
                            SOME (z as ZAot _) => z
                          | _ => ZAot {pathKeys = path, dirtyTree = false, elems = []}
                      in
                        insertInTable (aot, [TomlPath.Index idx], fn _ => elemTbl)
                      end
                  in
                    insertInTable (rootTbl, parentSegs, mkAot)
                  end
              | _ => rootTbl
            end
    in
      List.foldl applySection (emptyTbl NONE) (#sections d)
    end

  fun fromDoc (d : TomlDoc.doc) : cursor =
    {
      baseDoc = d,
      nextSecId = TomlCst.maxSectionId (#sections d) + 1,
      insertedDelta = 0,
      deletedDelta = 0,
      focus = buildRootTree d,
      focusDirty = false,
      frames = []
    }

  (* ---- Path & inspection ---- *)

  fun frameSeg (fr : frame) : TomlPath.segment =
    case fr of
      TableFrame {cur, ...} => TomlPath.Key (#key cur)
    | AotFrame {index, ...} => TomlPath.Index index
    | ArrayFrame {index, ...} => TomlPath.Index index
    | InlineFrame {cur, ...} => TomlPath.Key (List.last (#keyParts cur))

  fun pathOfFrames (frames : frame list) : TomlPath.path =
    TomlPath.fromSegments (List.map frameSeg (List.rev frames))

  fun path (c : cursor) : TomlPath.path = pathOfFrames (#frames c)

  fun currentValue (c : cursor) : Toml.value = znodeToValue (#focus c)

  fun currentKey (c : cursor) : string option =
    case #frames c of
      TableFrame {cur, ...} :: _ => SOME (#key cur)
    | InlineFrame {cur, ...} :: _ => SOME (List.last (#keyParts cur))
    | _ => NONE

  fun currentIndex (c : cursor) : int option =
    case #frames c of
      ArrayFrame {index, ...} :: _ => SOME index
    | AotFrame {index, ...} :: _ => SOME index
    | _ => NONE

  fun frameEntryIndent (frames : frame list) : string =
    case frames of
      TableFrame {cur = {entryMeta = SOME {entry, ...}, ...}, ...} :: _ => #indent entry
    | _ => ""

  (* ---- Zipper navigation (O(1) per step) ---- *)

  fun rebuildParent (focus : znode, focusDirty : bool, fr : frame) : znode * bool =
    case fr of
      TableFrame {secOpt, dirtySec, dirtyParent, leftRev, cur, right} =>
        let
          val anyDirty = focusDirty orelse dirtyParent orelse dirtySec
          val curMeta' =
            case #entryMeta cur of
              SOME {secId, entry, dirty} =>
                if focusDirty then
                  let
                    val entry' = TomlCst.dirtyEntry entry
                  in
                    SOME {secId = secId, entry = entry', dirty = true}
                  end
                else SOME {secId = secId, entry = entry, dirty = dirty}
            | NONE => NONE
          val cur' : table_child = {key = #key cur, entryMeta = curMeta', node = focus}
          val chs = List.revAppend (leftRev, cur' :: right)
        in
          (ZTable {secOpt = secOpt, dirtySec = dirtySec orelse focusDirty, dirtyTree = anyDirty, children = chs}, anyDirty)
        end
    | AotFrame {pathKeys, dirtyParent, leftRev, cur = _, right, ...} =>
        let
          val anyDirty = focusDirty orelse dirtyParent
        in
          (ZAot {pathKeys = pathKeys, dirtyTree = anyDirty, elems = List.revAppend (leftRev, focus :: right)}, anyDirty)
        end
    | ArrayFrame {layout, indent, trailingComma, dirtyParent, leftRev, cur, right, ...} =>
        let
          val anyDirty = focusDirty orelse dirtyParent
          val cur' : zarr_item = {leadingTrivia = #leadingTrivia cur, node = focus, inlineComment = #inlineComment cur}
        in
          (ZArray {layout = layout, indent = indent, trailingComma = trailingComma,
                   dirty = anyDirty, items = List.revAppend (leftRev, cur' :: right)}, anyDirty)
        end
    | InlineFrame {multiline, indent, trailingComma, dirtyParent, leftRev, cur, right} =>
        let
          val anyDirty = focusDirty orelse dirtyParent
          val cur' : zinline_entry = {
            leadingTrivia = #leadingTrivia cur, keyParts = #keyParts cur,
            keyRaw = #keyRaw cur, eqRaw = #eqRaw cur,
            node = focus, inlineComment = #inlineComment cur
          }
        in
          (ZInline {multiline = multiline, indent = indent, trailingComma = trailingComma,
                    dirty = anyDirty, entries = List.revAppend (leftRev, cur' :: right)}, anyDirty)
        end

  fun parent ({frames = [], ...} : cursor) : cursor option = NONE
    | parent ({baseDoc, nextSecId, insertedDelta, deletedDelta, focus, focusDirty, frames = fr :: rest} : cursor) =
        let
          val (parentNode, parentDirty) = rebuildParent (focus, focusDirty, fr)
        in
          SOME {
            baseDoc = baseDoc,
            nextSecId = nextSecId,
            insertedDelta = insertedDelta,
            deletedDelta = deletedDelta,
            focus = parentNode,
            focusDirty = parentDirty,
            frames = rest
          }
        end

  fun root (c : cursor) : cursor =
    case parent c of
      NONE => c
    | SOME p => root p

  fun downKey (c : cursor, target : string) : cursor option =
    case #focus c of
      ZTable {secOpt, dirtySec, dirtyTree, children} =>
        let
          fun find ([], _) = NONE
            | find (ch :: rest, leftRev) =
                if #key ch = target then
                  SOME {
                    baseDoc = #baseDoc c,
                    nextSecId = #nextSecId c,
                    insertedDelta = #insertedDelta c,
                    deletedDelta = #deletedDelta c,
                    focus = #node ch,
                    focusDirty = false,
                    frames = TableFrame {
                      secOpt = secOpt,
                      dirtySec = dirtySec,
                      dirtyParent = dirtyTree,
                      leftRev = leftRev,
                      cur = ch,
                      right = rest
                    } :: #frames c
                  }
                else find (rest, ch :: leftRev)
        in
          find (children, [])
        end
    | nd =>
        let val ind = frameEntryIndent (#frames c) in
          case expandInlineTable (#baseDoc c, ind, nd) of
            SOME (ml, ind', tc, entries) =>
              let
                fun find ([], _) = NONE
                  | find ((e : zinline_entry) :: rest, leftRev) =
                      if #keyParts e = [target] then
                        SOME {
                          baseDoc = #baseDoc c,
                          nextSecId = #nextSecId c,
                          insertedDelta = #insertedDelta c,
                          deletedDelta = #deletedDelta c,
                          focus = #node e,
                          focusDirty = false,
                          frames = InlineFrame {
                            multiline = ml, indent = ind', trailingComma = tc,
                            dirtyParent = false, leftRev = leftRev, cur = e, right = rest
                          } :: #frames c
                        }
                      else find (rest, e :: leftRev)
              in
                find (entries, [])
              end
          | NONE => NONE
        end

  fun downIndex (c : cursor, i : int) : cursor option =
    case #focus c of
      ZAot {pathKeys, dirtyTree, elems} =>
        let
          val n = List.length elems
          val target = if i < 0 then n + i else i
          fun find (_, [], _) = NONE
            | find (idx, x :: rest, leftRev) =
                if idx = target then
                  SOME {
                    baseDoc = #baseDoc c,
                    nextSecId = #nextSecId c,
                    insertedDelta = #insertedDelta c,
                    deletedDelta = #deletedDelta c,
                    focus = x,
                    focusDirty = false,
                    frames = AotFrame {
                      key = case #frames c of TableFrame {cur, ...} :: _ => #key cur | _ => "",
                      pathKeys = pathKeys,
                      dirtyParent = dirtyTree,
                      leftRev = leftRev,
                      cur = x,
                      right = rest,
                      index = idx
                    } :: #frames c
                  }
                else find (idx + 1, rest, x :: leftRev)
        in
          if target < 0 orelse target >= n then NONE
          else find (0, elems, [])
        end
    | nd =>
        let val ind = frameEntryIndent (#frames c) in
          case expandArray (#baseDoc c, ind, nd) of
            SOME (layout, ind', tc, items) =>
              let
                val n = List.length items
                val target = if i < 0 then n + i else i
                fun find (_, [], _) = NONE
                  | find (idx, it :: rest, leftRev) =
                      if idx = target then
                        SOME {
                          baseDoc = #baseDoc c,
                          nextSecId = #nextSecId c,
                          insertedDelta = #insertedDelta c,
                          deletedDelta = #deletedDelta c,
                          focus = #node it,
                          focusDirty = false,
                          frames = ArrayFrame {
                            layout = layout, indent = ind', trailingComma = tc,
                            dirtyParent = false, leftRev = leftRev, cur = it, right = rest,
                            index = idx
                          } :: #frames c
                        }
                      else find (idx + 1, rest, it :: leftRev)
              in
                if target < 0 orelse target >= n then NONE
                else find (0, items, [])
              end
          | NONE => NONE
        end

  fun firstChild (c : cursor) : cursor option =
    case #focus c of
      ZTable {secOpt, dirtySec, dirtyTree, children = ch :: rest} =>
        SOME {
          baseDoc = #baseDoc c,
          nextSecId = #nextSecId c,
          insertedDelta = #insertedDelta c,
          deletedDelta = #deletedDelta c,
          focus = #node ch,
          focusDirty = false,
          frames = TableFrame {
            secOpt = secOpt, dirtySec = dirtySec, dirtyParent = dirtyTree,
            leftRev = [], cur = ch, right = rest
          } :: #frames c
        }
    | ZAot {pathKeys, dirtyTree, elems = el :: rest} =>
        SOME {
          baseDoc = #baseDoc c,
          nextSecId = #nextSecId c,
          insertedDelta = #insertedDelta c,
          deletedDelta = #deletedDelta c,
          focus = el,
          focusDirty = false,
          frames = AotFrame {
            key = case #frames c of TableFrame {cur, ...} :: _ => #key cur | _ => "",
            pathKeys = pathKeys, dirtyParent = dirtyTree,
            leftRev = [], cur = el, right = rest, index = 0
          } :: #frames c
        }
    | nd =>
        let val ind = frameEntryIndent (#frames c) in
          case expandArray (#baseDoc c, ind, nd) of
            SOME (layout, ind', tc, it :: rest) =>
              SOME {
                baseDoc = #baseDoc c,
                nextSecId = #nextSecId c,
                insertedDelta = #insertedDelta c,
                deletedDelta = #deletedDelta c,
                focus = #node it,
                focusDirty = false,
                frames = ArrayFrame {
                  layout = layout, indent = ind', trailingComma = tc,
                  dirtyParent = false, leftRev = [], cur = it, right = rest, index = 0
                } :: #frames c
              }
          | _ =>
              (case expandInlineTable (#baseDoc c, ind, nd) of
                 SOME (ml, ind', tc, e :: rest) =>
                   SOME {
                     baseDoc = #baseDoc c,
                     nextSecId = #nextSecId c,
                     insertedDelta = #insertedDelta c,
                     deletedDelta = #deletedDelta c,
                     focus = #node e,
                     focusDirty = false,
                     frames = InlineFrame {
                       multiline = ml, indent = ind', trailingComma = tc,
                       dirtyParent = false, leftRev = [], cur = e, right = rest
                     } :: #frames c
                   }
               | _ => NONE)
        end

  fun lastChild (c : cursor) : cursor option =
    case #focus c of
      ZTable {secOpt, dirtySec, dirtyTree, children} =>
        (case List.rev children of
           [] => NONE
         | ch :: leftRev =>
             SOME {
               baseDoc = #baseDoc c,
               nextSecId = #nextSecId c,
               insertedDelta = #insertedDelta c,
               deletedDelta = #deletedDelta c,
               focus = #node ch,
               focusDirty = false,
               frames = TableFrame {
                 secOpt = secOpt, dirtySec = dirtySec, dirtyParent = dirtyTree,
                 leftRev = leftRev, cur = ch, right = []
               } :: #frames c
             })
    | ZAot {pathKeys, dirtyTree, elems} =>
        let val n = List.length elems in
          case List.rev elems of
            [] => NONE
          | el :: leftRev =>
              SOME {
                baseDoc = #baseDoc c,
                nextSecId = #nextSecId c,
                insertedDelta = #insertedDelta c,
                deletedDelta = #deletedDelta c,
                focus = el,
                focusDirty = false,
                frames = AotFrame {
                  key = case #frames c of TableFrame {cur, ...} :: _ => #key cur | _ => "",
                  pathKeys = pathKeys, dirtyParent = dirtyTree,
                  leftRev = leftRev, cur = el, right = [], index = n - 1
                } :: #frames c
              }
        end
    | nd =>
        let val ind = frameEntryIndent (#frames c) in
          case expandArray (#baseDoc c, ind, nd) of
            SOME (layout, ind', tc, items) =>
              let val n = List.length items in
                case List.rev items of
                  [] => NONE
                | it :: leftRev =>
                    SOME {
                      baseDoc = #baseDoc c,
                      nextSecId = #nextSecId c,
                      insertedDelta = #insertedDelta c,
                      deletedDelta = #deletedDelta c,
                      focus = #node it,
                      focusDirty = false,
                      frames = ArrayFrame {
                        layout = layout, indent = ind', trailingComma = tc,
                        dirtyParent = false, leftRev = leftRev, cur = it, right = [], index = n - 1
                      } :: #frames c
                    }
              end
          | NONE =>
              (case expandInlineTable (#baseDoc c, ind, nd) of
                 SOME (ml, ind', tc, entries) =>
                   (case List.rev entries of
                      [] => NONE
                    | e :: leftRev =>
                        SOME {
                          baseDoc = #baseDoc c,
                          nextSecId = #nextSecId c,
                          insertedDelta = #insertedDelta c,
                          deletedDelta = #deletedDelta c,
                          focus = #node e,
                          focusDirty = false,
                          frames = InlineFrame {
                            multiline = ml, indent = ind', trailingComma = tc,
                            dirtyParent = false, leftRev = leftRev, cur = e, right = []
                          } :: #frames c
                        })
               | NONE => NONE)
        end

  fun nextSibling ({frames = [], ...} : cursor) : cursor option = NONE
    | nextSibling ({baseDoc, nextSecId, insertedDelta, deletedDelta, focus, focusDirty,
                    frames = TableFrame {secOpt, dirtySec, dirtyParent, leftRev, cur, right = nxt :: rs} :: up} : cursor) =
        let
          val curMeta' =
            case #entryMeta cur of
              SOME {secId, entry, dirty} =>
                if focusDirty then SOME {secId = secId, entry = TomlCst.dirtyEntry entry, dirty = true}
                else SOME {secId = secId, entry = entry, dirty = dirty}
            | NONE => NONE
          val cur' : table_child = {key = #key cur, entryMeta = curMeta', node = focus}
        in
          SOME {
            baseDoc = baseDoc,
            nextSecId = nextSecId,
            insertedDelta = insertedDelta,
            deletedDelta = deletedDelta,
            focus = #node nxt,
            focusDirty = false,
            frames = TableFrame {
              secOpt = secOpt,
              dirtySec = dirtySec orelse focusDirty,
              dirtyParent = dirtyParent orelse focusDirty,
              leftRev = cur' :: leftRev,
              cur = nxt,
              right = rs
            } :: up
          }
        end
    | nextSibling ({baseDoc, nextSecId, insertedDelta, deletedDelta, focus, focusDirty,
                    frames = AotFrame {key, pathKeys, dirtyParent, leftRev, cur = _, right = nxt :: rs, index} :: up} : cursor) =
        SOME {
          baseDoc = baseDoc,
          nextSecId = nextSecId,
          insertedDelta = insertedDelta,
          deletedDelta = deletedDelta,
          focus = nxt,
          focusDirty = false,
          frames = AotFrame {
            key = key, pathKeys = pathKeys, dirtyParent = dirtyParent orelse focusDirty,
            leftRev = focus :: leftRev, cur = nxt, right = rs, index = index + 1
          } :: up
        }
    | nextSibling ({baseDoc, nextSecId, insertedDelta, deletedDelta, focus, focusDirty,
                    frames = ArrayFrame {layout, indent, trailingComma, dirtyParent, leftRev, cur, right = nxt :: rs, index} :: up} : cursor) =
        let
          val cur' : zarr_item = {leadingTrivia = #leadingTrivia cur, node = focus, inlineComment = #inlineComment cur}
        in
          SOME {
            baseDoc = baseDoc,
            nextSecId = nextSecId,
            insertedDelta = insertedDelta,
            deletedDelta = deletedDelta,
            focus = #node nxt,
            focusDirty = false,
            frames = ArrayFrame {
              layout = layout, indent = indent, trailingComma = trailingComma,
              dirtyParent = dirtyParent orelse focusDirty,
              leftRev = cur' :: leftRev, cur = nxt, right = rs, index = index + 1
            } :: up
          }
        end
    | nextSibling ({baseDoc, nextSecId, insertedDelta, deletedDelta, focus, focusDirty,
                    frames = InlineFrame {multiline, indent, trailingComma, dirtyParent, leftRev, cur, right = nxt :: rs} :: up} : cursor) =
        let
          val cur' : zinline_entry = {
            leadingTrivia = #leadingTrivia cur, keyParts = #keyParts cur,
            keyRaw = #keyRaw cur, eqRaw = #eqRaw cur,
            node = focus, inlineComment = #inlineComment cur
          }
        in
          SOME {
            baseDoc = baseDoc,
            nextSecId = nextSecId,
            insertedDelta = insertedDelta,
            deletedDelta = deletedDelta,
            focus = #node nxt,
            focusDirty = false,
            frames = InlineFrame {
              multiline = multiline, indent = indent, trailingComma = trailingComma,
              dirtyParent = dirtyParent orelse focusDirty,
              leftRev = cur' :: leftRev, cur = nxt, right = rs
            } :: up
          }
        end
    | nextSibling _ = NONE

  fun prevSibling ({frames = [], ...} : cursor) : cursor option = NONE
    | prevSibling ({baseDoc, nextSecId, insertedDelta, deletedDelta, focus, focusDirty,
                    frames = TableFrame {secOpt, dirtySec, dirtyParent, leftRev = prv :: ls, cur, right} :: up} : cursor) =
        let
          val curMeta' =
            case #entryMeta cur of
              SOME {secId, entry, dirty} =>
                if focusDirty then SOME {secId = secId, entry = TomlCst.dirtyEntry entry, dirty = true}
                else SOME {secId = secId, entry = entry, dirty = dirty}
            | NONE => NONE
          val cur' : table_child = {key = #key cur, entryMeta = curMeta', node = focus}
        in
          SOME {
            baseDoc = baseDoc,
            nextSecId = nextSecId,
            insertedDelta = insertedDelta,
            deletedDelta = deletedDelta,
            focus = #node prv,
            focusDirty = false,
            frames = TableFrame {
              secOpt = secOpt,
              dirtySec = dirtySec orelse focusDirty,
              dirtyParent = dirtyParent orelse focusDirty,
              leftRev = ls,
              cur = prv,
              right = cur' :: right
            } :: up
          }
        end
    | prevSibling ({baseDoc, nextSecId, insertedDelta, deletedDelta, focus, focusDirty,
                    frames = AotFrame {key, pathKeys, dirtyParent, leftRev = prv :: ls, cur = _, right, index} :: up} : cursor) =
        SOME {
          baseDoc = baseDoc,
          nextSecId = nextSecId,
          insertedDelta = insertedDelta,
          deletedDelta = deletedDelta,
          focus = prv,
          focusDirty = false,
          frames = AotFrame {
            key = key, pathKeys = pathKeys, dirtyParent = dirtyParent orelse focusDirty,
            leftRev = ls, cur = prv, right = focus :: right, index = index - 1
          } :: up
        }
    | prevSibling ({baseDoc, nextSecId, insertedDelta, deletedDelta, focus, focusDirty,
                    frames = ArrayFrame {layout, indent, trailingComma, dirtyParent, leftRev = prv :: ls, cur, right, index} :: up} : cursor) =
        let
          val cur' : zarr_item = {leadingTrivia = #leadingTrivia cur, node = focus, inlineComment = #inlineComment cur}
        in
          SOME {
            baseDoc = baseDoc,
            nextSecId = nextSecId,
            insertedDelta = insertedDelta,
            deletedDelta = deletedDelta,
            focus = #node prv,
            focusDirty = false,
            frames = ArrayFrame {
              layout = layout, indent = indent, trailingComma = trailingComma,
              dirtyParent = dirtyParent orelse focusDirty,
              leftRev = ls, cur = prv, right = cur' :: right, index = index - 1
            } :: up
          }
        end
    | prevSibling ({baseDoc, nextSecId, insertedDelta, deletedDelta, focus, focusDirty,
                    frames = InlineFrame {multiline, indent, trailingComma, dirtyParent, leftRev = prv :: ls, cur, right} :: up} : cursor) =
        let
          val cur' : zinline_entry = {
            leadingTrivia = #leadingTrivia cur, keyParts = #keyParts cur,
            keyRaw = #keyRaw cur, eqRaw = #eqRaw cur,
            node = focus, inlineComment = #inlineComment cur
          }
        in
          SOME {
            baseDoc = baseDoc,
            nextSecId = nextSecId,
            insertedDelta = insertedDelta,
            deletedDelta = deletedDelta,
            focus = #node prv,
            focusDirty = false,
            frames = InlineFrame {
              multiline = multiline, indent = indent, trailingComma = trailingComma,
              dirtyParent = dirtyParent orelse focusDirty,
              leftRev = ls, cur = prv, right = cur' :: right
            } :: up
          }
        end
    | prevSibling _ = NONE

  fun children (c : cursor) : cursor list =
    case firstChild c of
      NONE => []
    | SOME fc =>
        let
          fun collect (cur, acc) =
            case nextSibling cur of
              NONE => List.rev (cur :: acc)
            | SOME nxt => collect (nxt, cur :: acc)
        in
          collect (fc, [])
        end

  (* ---- O(1) Local Lossless CST Edits ---- *)

  fun replaceValue (v : Toml.value) (c : cursor) : cursor =
    let
      val newFocus = ZScalar (TomlCst.makeFreshVal (#baseDoc c, v))
    in
      {
        baseDoc = #baseDoc c,
        nextSecId = #nextSecId c,
        insertedDelta = #insertedDelta c,
        deletedDelta = #deletedDelta c,
        focus = newFocus,
        focusDirty = true,
        frames = #frames c
      }
    end

  fun modifyValue (f : Toml.value -> Toml.value) (c : cursor) : cursor =
    replaceValue (f (currentValue c)) c

  fun delete ({frames = [], ...} : cursor) : cursor option = NONE
    | delete ({baseDoc, nextSecId, insertedDelta, deletedDelta, focus = _, focusDirty = _, frames = fr :: up} : cursor) =
        let
          val parentFocus =
            case fr of
              TableFrame {secOpt, leftRev, right, ...} =>
                ZTable {secOpt = secOpt, dirtySec = true, dirtyTree = true, children = List.revAppend (leftRev, right)}
            | AotFrame {pathKeys, leftRev, right, ...} =>
                ZAot {pathKeys = pathKeys, dirtyTree = true, elems = List.revAppend (leftRev, right)}
            | ArrayFrame {layout, indent, trailingComma, leftRev, right, ...} =>
                ZArray {layout = layout, indent = indent, trailingComma = trailingComma,
                        dirty = true, items = List.revAppend (leftRev, right)}
            | InlineFrame {multiline, indent, trailingComma, leftRev, right, ...} =>
                ZInline {multiline = multiline, indent = indent, trailingComma = trailingComma,
                         dirty = true, entries = List.revAppend (leftRev, right)}
        in
          SOME {
            baseDoc = baseDoc,
            nextSecId = nextSecId,
            insertedDelta = insertedDelta,
            deletedDelta = deletedDelta + 1,
            focus = parentFocus,
            focusDirty = true,
            frames = up
          }
        end

  fun insertAfterArray (v : Toml.value) (c : cursor) : cursor =
    case #frames c of
      ArrayFrame {layout, indent, trailingComma, dirtyParent = _, leftRev, cur, right, index} :: up =>
        let
          val newItem : zarr_item = {
            leadingTrivia = "",
            node = ZScalar (TomlCst.makeFreshVal (#baseDoc c, v)),
            inlineComment = NONE
          }
        in
          {
            baseDoc = #baseDoc c,
            nextSecId = #nextSecId c,
            insertedDelta = #insertedDelta c + 1,
            deletedDelta = #deletedDelta c,
            focus = #focus c,
            focusDirty = #focusDirty c,
            frames = ArrayFrame {
              layout = layout, indent = indent, trailingComma = trailingComma,
              dirtyParent = true, leftRev = leftRev, cur = cur, right = newItem :: right, index = index
            } :: up
          }
        end
    | AotFrame {key, pathKeys, dirtyParent = _, leftRev, cur, right, index} :: up =>
        let
          val kvs = case v of Toml.Table ts => ts | _ => curError (TomlPos.Patch, "C101", "array-of-tables element must be a table")
          val nl = #defaultLineEnding (#baseDoc c)
          val nid = #nextSecId c
          val newSec : TomlCst.cst_section = {
            id = nid,
            cleanSectionSpan = NONE,
            kind = TomlCst.ArrayTableSection {
              cleanHeaderSpan = NONE,
              headerTrivia = nl,
              indent = "",
              path = pathKeys,
              elemIndex = index + 1,
              headerRaw = "[[" ^ TomlEmitter.formatDottedKey pathKeys ^ "]]",
              wsBeforeComment = "",
              inlineComment = NONE,
              headerLineEnding = nl
            },
            logicalPath = List.map TomlPath.Key pathKeys @ [TomlPath.Index (index + 1)],
            entries = []
          }
          val newChildren : table_child list =
            List.map (fn (ek, ev) =>
              let val ent = TomlCst.buildFreshEntry (#baseDoc c, "", [ek], ev)
              in {key = ek, entryMeta = SOME {secId = nid, entry = ent, dirty = true}, node = cstValToZnode (#value ent)} end) kvs
          val newElem = ZTable {secOpt = SOME newSec, dirtySec = true, dirtyTree = true, children = newChildren}
        in
          {
            baseDoc = #baseDoc c,
            nextSecId = nid + 1,
            insertedDelta = #insertedDelta c + 1,
            deletedDelta = #deletedDelta c,
            focus = #focus c,
            focusDirty = #focusDirty c,
            frames = AotFrame {
              key = key, pathKeys = pathKeys, dirtyParent = true,
              leftRev = leftRev, cur = cur, right = newElem :: right, index = index
            } :: up
          }
        end
    | _ =>
        curError (TomlPos.Patch, "C101", "insertAfterArray requires cursor focused on an array element")

  fun insertAfterKey (k : string, v : Toml.value) (c : cursor) : cursor =
    case #frames c of
      TableFrame {secOpt, dirtySec = _, dirtyParent = _, leftRev, cur, right} :: up =>
        let
          val d = #baseDoc c
          val nl = #defaultLineEnding d
          val (secId, cur', ind, keyParts) =
            case #entryMeta cur of
              SOME {secId, entry, dirty} =>
                let
                  val prefixParts =
                    case List.rev (#keyParts entry) of
                      _ :: prefRev => List.rev prefRev
                    | [] => []
                  val entry' =
                    if String.size (#lineEnding entry) = 0 then
                      {cleanLineSpan = NONE, headerTrivia = #headerTrivia entry, indent = #indent entry,
                       keyParts = #keyParts entry, keyRaw = #keyRaw entry, eqRaw = #eqRaw entry,
                       value = #value entry, wsBeforeComment = #wsBeforeComment entry,
                       inlineComment = #inlineComment entry, lineEnding = nl}
                    else entry
                  val dirty' = dirty orelse String.size (#lineEnding entry) = 0
                in
                  (secId,
                   {key = #key cur, entryMeta = SOME {secId = secId, entry = entry', dirty = dirty'}, node = #node cur},
                   #indent entry,
                   prefixParts @ [k])
                end
            | NONE =>
                let
                  val sid = case secOpt of SOME s => #id s | NONE => 0
                in
                  (sid, cur, "", [k])
                end
          val newEnt = TomlCst.buildFreshEntry (d, ind, keyParts, v)
          val newCh : table_child = {
            key = k,
            entryMeta = SOME {secId = secId, entry = newEnt, dirty = true},
            node = cstValToZnode (#value newEnt)
          }
        in
          {
            baseDoc = d,
            nextSecId = #nextSecId c,
            insertedDelta = #insertedDelta c + 1,
            deletedDelta = #deletedDelta c,
            focus = #focus c,
            focusDirty = #focusDirty c,
            frames = TableFrame {
              secOpt = secOpt,
              dirtySec = true,
              dirtyParent = true,
              leftRev = leftRev,
              cur = cur',
              right = newCh :: right
            } :: up
          }
        end
    | InlineFrame {multiline, indent, trailingComma, dirtyParent = _, leftRev, cur, right} :: up =>
        let
          val newEnt : zinline_entry = {
            leadingTrivia = "",
            keyParts = [k],
            keyRaw = TomlEmitter.formatKey k,
            eqRaw = " = ",
            node = ZScalar (TomlCst.makeFreshVal (#baseDoc c, v)),
            inlineComment = NONE
          }
        in
          {
            baseDoc = #baseDoc c,
            nextSecId = #nextSecId c,
            insertedDelta = #insertedDelta c + 1,
            deletedDelta = #deletedDelta c,
            focus = #focus c,
            focusDirty = #focusDirty c,
            frames = InlineFrame {
              multiline = multiline, indent = indent, trailingComma = trailingComma,
              dirtyParent = true, leftRev = leftRev, cur = cur, right = newEnt :: right
            } :: up
          }
        end
    | _ =>
        curError (TomlPos.Patch, "C102", "insertAfterKey requires cursor focused on a table entry")

  fun setHeaderComment (opt : string option) (c : cursor) : cursor =
    let
      val nl = #defaultLineEnding (#baseDoc c)
    in
      case #frames c of
        TableFrame {secOpt, dirtySec = _, dirtyParent = _, leftRev, cur, right} :: up =>
          (case #entryMeta cur of
             SOME {secId, entry, dirty = _} =>
               let
                 val blanks = TomlCst.keepLeadingBlanks (#headerTrivia entry, nl)
                 val newTriv = blanks ^ TomlCst.formatHeaderCommentBlock (#indent entry, nl, opt)
                 val entry' : TomlCst.cst_entry = {
                   cleanLineSpan = NONE, headerTrivia = newTriv, indent = #indent entry,
                   keyParts = #keyParts entry, keyRaw = #keyRaw entry, eqRaw = #eqRaw entry,
                   value = #value entry, wsBeforeComment = #wsBeforeComment entry,
                   inlineComment = #inlineComment entry, lineEnding = #lineEnding entry
                 }
                 val cur' : table_child = {
                   key = #key cur,
                   entryMeta = SOME {secId = secId, entry = entry', dirty = true},
                   node = #node cur
                 }
               in
                 {
                   baseDoc = #baseDoc c, nextSecId = #nextSecId c,
                   insertedDelta = #insertedDelta c, deletedDelta = #deletedDelta c,
                   focus = #focus c, focusDirty = #focusDirty c,
                   frames = TableFrame {
                     secOpt = secOpt, dirtySec = true, dirtyParent = true,
                     leftRev = leftRev, cur = cur', right = right
                   } :: up
                 }
               end
           | NONE =>
               (case #focus c of
                  ZTable {secOpt = SOME sec, dirtySec = _, dirtyTree = _, children} =>
                    let
                      val newKind =
                        case #kind sec of
                          TomlCst.StandardSection r =>
                            let val newTriv = TomlCst.keepLeadingBlanks (#headerTrivia r, nl) ^ TomlCst.formatHeaderCommentBlock (#indent r, nl, opt)
                            in TomlCst.StandardSection {cleanHeaderSpan = NONE, headerTrivia = newTriv, indent = #indent r,
                                                        path = #path r, headerRaw = #headerRaw r, wsBeforeComment = #wsBeforeComment r,
                                                        inlineComment = #inlineComment r, headerLineEnding = #headerLineEnding r} end
                        | TomlCst.ArrayTableSection r =>
                            let val newTriv = TomlCst.keepLeadingBlanks (#headerTrivia r, nl) ^ TomlCst.formatHeaderCommentBlock (#indent r, nl, opt)
                            in TomlCst.ArrayTableSection {cleanHeaderSpan = NONE, headerTrivia = newTriv, indent = #indent r,
                                                          path = #path r, elemIndex = #elemIndex r, headerRaw = #headerRaw r,
                                                          wsBeforeComment = #wsBeforeComment r, inlineComment = #inlineComment r,
                                                          headerLineEnding = #headerLineEnding r} end
                        | TomlCst.RootSection => TomlCst.RootSection
                      val sec' : TomlCst.cst_section = {
                        id = #id sec, cleanSectionSpan = NONE, kind = newKind,
                        logicalPath = #logicalPath sec, entries = #entries sec
                      }
                    in
                      {
                        baseDoc = #baseDoc c, nextSecId = #nextSecId c,
                        insertedDelta = #insertedDelta c, deletedDelta = #deletedDelta c,
                        focus = ZTable {secOpt = SOME sec', dirtySec = true, dirtyTree = true, children = children},
                        focusDirty = true, frames = #frames c
                      }
                    end
                | _ => curError (TomlPos.Patch, "PT20", "path not found for setHeaderComment")))
      | [] =>
          (case #focus c of
             ZTable {secOpt, dirtySec = _, dirtyTree = _, children = ch :: rest} =>
               (case #entryMeta ch of
                  SOME {secId, entry, dirty = _} =>
                    let
                      val blanks = TomlCst.keepLeadingBlanks (#headerTrivia entry, nl)
                      val newTriv = blanks ^ TomlCst.formatHeaderCommentBlock (#indent entry, nl, opt)
                      val entry' : TomlCst.cst_entry = {
                        cleanLineSpan = NONE, headerTrivia = newTriv, indent = #indent entry,
                        keyParts = #keyParts entry, keyRaw = #keyRaw entry, eqRaw = #eqRaw entry,
                        value = #value entry, wsBeforeComment = #wsBeforeComment entry,
                        inlineComment = #inlineComment entry, lineEnding = #lineEnding entry
                      }
                      val ch' : table_child = {key = #key ch, entryMeta = SOME {secId = secId, entry = entry', dirty = true}, node = #node ch}
                    in
                      {
                        baseDoc = #baseDoc c, nextSecId = #nextSecId c,
                        insertedDelta = #insertedDelta c, deletedDelta = #deletedDelta c,
                        focus = ZTable {secOpt = secOpt, dirtySec = true, dirtyTree = true, children = ch' :: rest},
                        focusDirty = true, frames = []
                      }
                    end
                | NONE => c)
           | _ => c)
      | _ => curError (TomlPos.Patch, "PT20", "setHeaderComment requires a section or table entry")
    end

  fun setInlineComment (opt : string option) (c : cursor) : cursor =
    let
      val (ws, stored) =
        case opt of
          NONE => ("", NONE)
        | SOME txt => ("  ", SOME (" " ^ txt))
    in
      case #frames c of
        TableFrame {secOpt, dirtySec = _, dirtyParent = _, leftRev, cur, right} :: up =>
          (case #entryMeta cur of
             SOME {secId, entry, dirty = _} =>
               let
                 val entry' : TomlCst.cst_entry = {
                   cleanLineSpan = NONE, headerTrivia = #headerTrivia entry, indent = #indent entry,
                   keyParts = #keyParts entry, keyRaw = #keyRaw entry, eqRaw = #eqRaw entry,
                   value = #value entry, wsBeforeComment = ws, inlineComment = stored,
                   lineEnding = #lineEnding entry
                 }
                 val cur' : table_child = {
                   key = #key cur,
                   entryMeta = SOME {secId = secId, entry = entry', dirty = true},
                   node = #node cur
                 }
               in
                 {
                   baseDoc = #baseDoc c, nextSecId = #nextSecId c,
                   insertedDelta = #insertedDelta c, deletedDelta = #deletedDelta c,
                   focus = #focus c, focusDirty = #focusDirty c,
                   frames = TableFrame {
                     secOpt = secOpt, dirtySec = true, dirtyParent = true,
                     leftRev = leftRev, cur = cur', right = right
                   } :: up
                 }
               end
           | NONE =>
               (case #focus c of
                  ZTable {secOpt = SOME sec, dirtySec = _, dirtyTree = _, children} =>
                    let
                      val newKind =
                        case #kind sec of
                          TomlCst.StandardSection r =>
                            TomlCst.StandardSection {cleanHeaderSpan = NONE, headerTrivia = #headerTrivia r, indent = #indent r,
                                                      path = #path r, headerRaw = #headerRaw r, wsBeforeComment = ws,
                                                      inlineComment = stored, headerLineEnding = #headerLineEnding r}
                        | TomlCst.ArrayTableSection r =>
                            TomlCst.ArrayTableSection {cleanHeaderSpan = NONE, headerTrivia = #headerTrivia r, indent = #indent r,
                                                        path = #path r, elemIndex = #elemIndex r, headerRaw = #headerRaw r,
                                                        wsBeforeComment = ws, inlineComment = stored, headerLineEnding = #headerLineEnding r}
                        | TomlCst.RootSection => TomlCst.RootSection
                      val sec' : TomlCst.cst_section = {
                        id = #id sec, cleanSectionSpan = NONE, kind = newKind,
                        logicalPath = #logicalPath sec, entries = #entries sec
                      }
                    in
                      {
                        baseDoc = #baseDoc c, nextSecId = #nextSecId c,
                        insertedDelta = #insertedDelta c, deletedDelta = #deletedDelta c,
                        focus = ZTable {secOpt = SOME sec', dirtySec = true, dirtyTree = true, children = children},
                        focusDirty = true, frames = #frames c
                      }
                    end
                | _ => curError (TomlPos.Patch, "PT21", "path not found for setInlineComment")))
      | _ => curError (TomlPos.Patch, "PT21", "setInlineComment requires a section or table entry")
    end

  (* ---- Zip back to TomlDoc.doc ---- *)

  fun toDoc (c : cursor) : TomlDoc.doc =
    let
      val r = root c
      val d = #baseDoc r
      val rootTbl = #focus r
    in
      if not (#focusDirty r) andalso #insertedDelta r = 0 andalso #deletedDelta r = 0 then
        d
      else
        let
          val secEntriesMap : TomlCst.cst_entry list IntMap.map ref = ref IntMap.empty
          val secMetaMap : (TomlCst.cst_section * bool) IntMap.map ref = ref IntMap.empty

          fun addEntry (sid : int, ent : TomlCst.cst_entry) =
            let
              val prev = case IntMap.find (!secEntriesMap, sid) of SOME es => es | NONE => []
            in
              secEntriesMap := IntMap.insert (!secEntriesMap, sid, ent :: prev)
            end

          fun addSecMeta (sec : TomlCst.cst_section, dirtySec : bool) =
            secMetaMap := IntMap.insert (!secMetaMap, #id sec, (sec, dirtySec))

          fun collectNode (nd : znode, curPath : TomlPath.segment list) : unit =
            case nd of
              ZTable {secOpt, dirtySec, children, ...} =>
                (case secOpt of
                   SOME sec => addSecMeta (sec, dirtySec)
                 | NONE => ();
                 List.app (fn ch =>
                   let
                     val nextPath = curPath @ [TomlPath.Key (#key ch)]
                   in
                     case #entryMeta ch of
                       SOME {secId, entry, dirty} =>
                         let
                           val ent' =
                             if dirty then
                               {cleanLineSpan = NONE, headerTrivia = #headerTrivia entry, indent = #indent entry,
                                keyParts = #keyParts entry, keyRaw = #keyRaw entry, eqRaw = #eqRaw entry,
                                value = znodeToCstVal (d, #node ch), wsBeforeComment = #wsBeforeComment entry,
                                inlineComment = #inlineComment entry, lineEnding = #lineEnding entry}
                             else entry
                         in
                           addEntry (secId, ent')
                         end
                     | NONE => collectNode (#node ch, nextPath)
                   end) children)
            | ZAot {elems, ...} =>
                let
                  fun goAot (_, []) = ()
                    | goAot (idx, el :: rest) =
                        (collectNode (el, curPath @ [TomlPath.Index idx]);
                         goAot (idx + 1, rest))
                in
                  goAot (0, elems)
                end
            | _ => ()

          val () = collectNode (rootTbl, [])

          fun findMeta sid = IntMap.find (!secMetaMap, sid)
          fun findEntries sid =
            case IntMap.find (!secEntriesMap, sid) of
              SOME esRev => List.rev esRev
            | NONE => []

          (* Preserve original section order, skipping deleted sections, keeping clean spans when untouched *)
          val origIds = IntMap.fromList (List.map (fn s => (#id s, ())) (#sections d))
          val rebuiltExisting =
            List.mapPartial (fn origSec =>
              case findMeta (#id origSec) of
                NONE => NONE
              | SOME (secFromTree, dirtySec) =>
                  let
                    val newEntries = findEntries (#id origSec)
                    val anyEntryDirty =
                      dirtySec orelse List.length newEntries <> List.length (#entries origSec)
                      orelse List.exists (fn e => not (isSome (#cleanLineSpan e))) newEntries
                  in
                    if not anyEntryDirty then SOME origSec
                    else
                      SOME {
                        id = #id secFromTree,
                        cleanSectionSpan = NONE,
                        kind = #kind secFromTree,
                        logicalPath = #logicalPath secFromTree,
                        entries = newEntries
                      }
                  end) (#sections d)

          (* Append any brand-new sections (e.g. from insertAfterArray on AoT) *)
          val extraSecs =
            List.mapPartial (fn (sid, (sec, _)) =>
              case IntMap.find (origIds, sid) of
                SOME () => NONE
              | NONE => SOME {
                  id = sid,
                  cleanSectionSpan = NONE,
                  kind = #kind sec,
                  logicalPath = #logicalPath sec,
                  entries = findEntries sid
                }) (IntMap.toList (!secMetaMap))
        in
          TomlCst.withDocSections (d, rebuiltExisting @ extraSecs, #insertedDelta r, #deletedDelta r)
        end
    end
end
