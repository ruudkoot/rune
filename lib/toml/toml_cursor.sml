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
      : (TomlCst.array_layout * string * bool * bool * zarr_item list) option =
    case nd of
      ZArray {layout, indent = ind, trailingComma, dirty, items} =>
        SOME (layout, ind, trailingComma, dirty, items)
    | ZScalar (TomlCst.CleanVal {span = (lo, hi), value = Toml.Array _}) =>
        (case TomlCst.expandCleanArray (#cfg d, #source d, lo, hi, indent) of
           TomlCst.DirtyArray {layout, indent = ind, trailingComma, items} =>
             SOME (layout, ind, trailingComma, false,
                   List.map (fn it => {
                     leadingTrivia = #leadingTrivia it,
                     node = cstValToZnode (#value it),
                     inlineComment = #inlineComment it
                   }) items)
         | _ => NONE)
    | ZScalar (TomlCst.DirtyScalar {value = Toml.Array xs, ...}) =>
        SOME (TomlCst.SingleLine, indent, false, true,
              List.map (fn x => {
                leadingTrivia = "",
                node = ZScalar (TomlCst.makeFreshVal (d, x)),
                inlineComment = NONE
              }) xs)
    | _ => NONE

  fun expandInlineTable (d : TomlCst.doc, indent : string, nd : znode)
      : (bool * string * bool * bool * zinline_entry list) option =
    case nd of
      ZInline {multiline, indent = ind, trailingComma, dirty, entries} =>
        SOME (multiline, ind, trailingComma, dirty, entries)
    | ZScalar (TomlCst.CleanVal {span = (lo, hi), value = Toml.Table _}) =>
        (case TomlCst.expandCleanInlineTable (#cfg d, #source d, lo, hi, indent) of
           TomlCst.DirtyInlineTable {multiline, indent = ind, trailingComma, entries} =>
             SOME (multiline, ind, trailingComma, false,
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
        SOME (false, indent, false, true,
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

  fun frameSegs (fr : frame) : TomlPath.segment list =
    case fr of
      TableFrame {cur, ...} => [TomlPath.Key (#key cur)]
    | AotFrame {index, ...} => [TomlPath.Index index]
    | ArrayFrame {index, ...} => [TomlPath.Index index]
    | InlineFrame {cur, ...} => List.map TomlPath.Key (#keyParts cur)

  fun pathOfFrames (frames : frame list) : TomlPath.path =
    TomlPath.fromSegments (List.concat (List.map frameSegs (List.rev frames)))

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
          val dp = dirtyTree orelse #focusDirty c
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
                      dirtySec = dirtySec orelse #focusDirty c,
                      dirtyParent = dp,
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
            SOME (ml, ind', tc, dirty, entries) =>
              let
                val dp = dirty orelse #focusDirty c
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
                            dirtyParent = dp, leftRev = leftRev, cur = e, right = rest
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
          val dp = dirtyTree orelse #focusDirty c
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
                      dirtyParent = dp,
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
            SOME (layout, ind', tc, dirty, items) =>
              let
                val dp = dirty orelse #focusDirty c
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
                            dirtyParent = dp, leftRev = leftRev, cur = it, right = rest,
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
            secOpt = secOpt, dirtySec = dirtySec orelse #focusDirty c,
            dirtyParent = dirtyTree orelse #focusDirty c,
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
            pathKeys = pathKeys, dirtyParent = dirtyTree orelse #focusDirty c,
            leftRev = [], cur = el, right = rest, index = 0
          } :: #frames c
        }
    | nd =>
        let val ind = frameEntryIndent (#frames c) in
          case expandArray (#baseDoc c, ind, nd) of
            SOME (layout, ind', tc, dirty, it :: rest) =>
              SOME {
                baseDoc = #baseDoc c,
                nextSecId = #nextSecId c,
                insertedDelta = #insertedDelta c,
                deletedDelta = #deletedDelta c,
                focus = #node it,
                focusDirty = false,
                frames = ArrayFrame {
                  layout = layout, indent = ind', trailingComma = tc,
                  dirtyParent = dirty orelse #focusDirty c,
                  leftRev = [], cur = it, right = rest, index = 0
                } :: #frames c
              }
          | _ =>
              (case expandInlineTable (#baseDoc c, ind, nd) of
                 SOME (ml, ind', tc, dirty, e :: rest) =>
                   SOME {
                     baseDoc = #baseDoc c,
                     nextSecId = #nextSecId c,
                     insertedDelta = #insertedDelta c,
                     deletedDelta = #deletedDelta c,
                     focus = #node e,
                     focusDirty = false,
                     frames = InlineFrame {
                       multiline = ml, indent = ind', trailingComma = tc,
                       dirtyParent = dirty orelse #focusDirty c,
                       leftRev = [], cur = e, right = rest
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
                 secOpt = secOpt, dirtySec = dirtySec orelse #focusDirty c,
                 dirtyParent = dirtyTree orelse #focusDirty c,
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
                  pathKeys = pathKeys, dirtyParent = dirtyTree orelse #focusDirty c,
                  leftRev = leftRev, cur = el, right = [], index = n - 1
                } :: #frames c
              }
        end
    | nd =>
        let val ind = frameEntryIndent (#frames c) in
          case expandArray (#baseDoc c, ind, nd) of
            SOME (layout, ind', tc, dirty, items) =>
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
                        dirtyParent = dirty orelse #focusDirty c,
                        leftRev = leftRev, cur = it, right = [], index = n - 1
                      } :: #frames c
                    }
              end
          | NONE =>
              (case expandInlineTable (#baseDoc c, ind, nd) of
                 SOME (ml, ind', tc, dirty, entries) =>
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
                            dirtyParent = dirty orelse #focusDirty c,
                            leftRev = leftRev, cur = e, right = []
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

  fun buildTableChildren (d : TomlCst.doc, secId : int, ind : string, kvs : Toml.table) : table_child list =
    let
      val () = TomlCst.checkTableKvs kvs
    in
      List.map (fn (ek, ev) =>
        let val ent = TomlCst.buildFreshEntry (d, ind, [ek], ev) in
          {key = ek, entryMeta = SOME {secId = secId, entry = ent, dirty = true}, node = cstValToZnode (#value ent)}
        end) kvs
    end

  fun replaceValue (v : Toml.value) (c : cursor) : cursor =
    let
      val d = #baseDoc c
    in
      case #frames c of
        [] =>
          (case v of
             Toml.Table kvs =>
               let
                 val secOpt =
                   case #focus c of
                     ZTable {secOpt = so, ...} => so
                   | _ => NONE
                 val sid = case secOpt of SOME s => #id s | NONE => 0
                 val chs = buildTableChildren (d, sid, "", kvs)
               in
                 {baseDoc = d, nextSecId = #nextSecId c,
                  insertedDelta = #insertedDelta c, deletedDelta = #deletedDelta c,
                  focus = ZTable {secOpt = secOpt, dirtySec = true, dirtyTree = true, children = chs},
                  focusDirty = true, frames = []}
               end
           | _ => curError (TomlPos.Patch, "PT09", "TOML root value must be a table"))
      | AotFrame _ :: _ =>
          (case (v, #focus c) of
             (Toml.Table kvs, ZTable {secOpt = SOME sec, ...}) =>
               let
                 val ind = TomlCst.detectSectionIndent sec
                 val chs = buildTableChildren (d, #id sec, ind, kvs)
               in
                 {baseDoc = d, nextSecId = #nextSecId c,
                  insertedDelta = #insertedDelta c, deletedDelta = #deletedDelta c,
                  focus = ZTable {secOpt = SOME sec, dirtySec = true, dirtyTree = true, children = chs},
                  focusDirty = true, frames = #frames c}
               end
           | (Toml.Table _, _) =>
               curError (TomlPos.Patch, "C101", "array-of-tables element has no backing section")
           | _ => curError (TomlPos.Patch, "C101", "array-of-tables element must be a table"))
      | TableFrame {secOpt, dirtySec = _, dirtyParent = _, leftRev, cur = {key, entryMeta = NONE, ...}, right} :: up =>
          (case (v, #focus c) of
             (Toml.Table kvs, ZTable {secOpt = SOME sec, ...}) =>
               let
                 val ind = TomlCst.detectSectionIndent sec
                 val chs = buildTableChildren (d, #id sec, ind, kvs)
               in
                 {baseDoc = d, nextSecId = #nextSecId c,
                  insertedDelta = #insertedDelta c, deletedDelta = #deletedDelta c,
                  focus = ZTable {secOpt = SOME sec, dirtySec = true, dirtyTree = true, children = chs},
                  focusDirty = true, frames = #frames c}
               end
           | _ =>
               let
                 val (sid, ind, keyParts) =
                   case secOpt of
                     SOME s => (#id s, TomlCst.detectSectionIndent s, [key])
                   | NONE =>
                       let
                         val upSegs = TomlPath.segments (pathOfFrames up)
                         val ks =
                           case TomlCst.allKeys upSegs of
                             SOME pks => pks @ [key]
                           | NONE => curError (TomlPos.Patch, "PT10", "cannot replace non-key table with scalar")
                       in
                         (0, "", ks)
                       end
                 val newEnt = TomlCst.buildFreshEntry (d, ind, keyParts, v)
                 val cur' : table_child = {
                   key = key,
                   entryMeta = SOME {secId = sid, entry = newEnt, dirty = true},
                   node = cstValToZnode (#value newEnt)
                 }
               in
                 {baseDoc = d, nextSecId = #nextSecId c,
                  insertedDelta = #insertedDelta c, deletedDelta = #deletedDelta c,
                  focus = #node cur',
                  focusDirty = true,
                  frames = TableFrame {
                    secOpt = secOpt, dirtySec = true, dirtyParent = true,
                    leftRev = leftRev, cur = cur', right = right
                  } :: up}
               end)
      | _ =>
          let
            val newFocus = ZScalar (TomlCst.makeFreshVal (d, v))
          in
            {
              baseDoc = d,
              nextSecId = #nextSecId c,
              insertedDelta = #insertedDelta c,
              deletedDelta = #deletedDelta c,
              focus = newFocus,
              focusDirty = true,
              frames = #frames c
            }
          end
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
          val () = TomlCst.checkTableKvs kvs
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
    let
      val () = TomlEmitter.validateUtf8 k
    in
      case #frames c of
        TableFrame {secOpt, dirtySec = _, dirtyParent = _, leftRev, cur, right} :: up =>
          let
            val () =
              if #key cur = k
                 orelse List.exists (fn ch => #key ch = k) leftRev
                 orelse List.exists (fn ch => #key ch = k) right then
                curError (TomlPos.DuplicateKey, "C103", "duplicate key in insertAfterKey: " ^ k)
              else ()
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
                  (case secOpt of
                     SOME s => (#id s, cur, TomlCst.detectSectionIndent s, [k])
                   | NONE =>
                       let
                         val upSegs = TomlPath.segments (pathOfFrames up)
                         val ks =
                           case TomlCst.allKeys upSegs of
                             SOME pks => pks @ [k]
                           | NONE => [k]
                       in
                         (0, cur, "", ks)
                       end)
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
            val () =
              if #keyParts cur = [k]
                 orelse List.exists (fn e => #keyParts e = [k]) leftRev
                 orelse List.exists (fn e => #keyParts e = [k]) right then
                curError (TomlPos.DuplicateKey, "C103", "duplicate key in insertAfterKey: " ^ k)
              else ()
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
    end

  fun setHeaderComment (opt : string option) (c : cursor) : cursor =
    let
      val () = Option.app (TomlEmitter.validateCommentText true) opt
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
      val () = Option.app (TomlEmitter.validateCommentText false) opt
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

  fun ensureEntriesNewlines (nl : string, entries : TomlCst.cst_entry list) : TomlCst.cst_entry list =
    let
      fun go [] = []
        | go [last] = [last]
        | go (e :: rest) =
            let
              val e' =
                if String.size (#lineEnding e) > 0 then e
                else {cleanLineSpan = NONE, headerTrivia = #headerTrivia e, indent = #indent e,
                      keyParts = #keyParts e, keyRaw = #keyRaw e, eqRaw = #eqRaw e,
                      value = #value e, wsBeforeComment = #wsBeforeComment e,
                      inlineComment = #inlineComment e, lineEnding = nl}
            in
              e' :: go rest
            end
    in
      go entries
    end

  fun ensureInterSectionNewlines (nl : string, secs : TomlCst.cst_section list) : TomlCst.cst_section list =
    case secs of
      [] => []
    | [last] => [last]
    | s :: rest => TomlCst.ensureSectionEndsWithNl (nl, s) :: ensureInterSectionNewlines (nl, rest)

  fun toDoc (c : cursor) : TomlDoc.doc =
    let
      val r = root c
      val d = #baseDoc r
      val nl = #defaultLineEnding d
      val rootTbl = #focus r
    in
      if not (#focusDirty r) andalso #insertedDelta r = 0 andalso #deletedDelta r = 0 then
        d
      else
        let
          val origPosMap =
            let
              fun build (_, [], m) = m
                | build (i, s :: rs, m) = build (i + 1, rs, IntMap.insert (m, #id s, i))
            in
              build (0, #sections d, IntMap.empty)
            end
          val secEntriesMap : TomlCst.cst_entry list IntMap.map ref = ref IntMap.empty
          val secMetaMap : (TomlCst.cst_section * bool * TomlPath.segment list * int option) IntMap.map ref = ref IntMap.empty
          val anchoredNew : int list IntMap.map ref = ref IntMap.empty
          val unanchoredNew : int list ref = ref []

          fun lastOrigSecOf (nd : znode) : int option =
            let
              fun pickBetter (aOpt, bOpt) =
                case (aOpt, bOpt) of
                  (NONE, x) => x
                | (x, NONE) => x
                | (SOME a, SOME b) =>
                    (case (IntMap.find (origPosMap, a), IntMap.find (origPosMap, b)) of
                       (SOME pa, SOME pb) => if pb > pa then SOME b else SOME a
                     | (NONE, SOME _) => SOME b
                     | _ => SOME a)
            in
              case nd of
                ZTable {secOpt, children, ...} =>
                  let
                    val selfOpt =
                      case secOpt of
                        SOME s => if isSome (IntMap.find (origPosMap, #id s)) then SOME (#id s) else NONE
                      | NONE => NONE
                  in
                    List.foldl (fn (ch, acc) => pickBetter (acc, lastOrigSecOf (#node ch))) selfOpt children
                  end
              | ZAot {elems, ...} =>
                  List.foldl (fn (el, acc) => pickBetter (acc, lastOrigSecOf el)) NONE elems
              | _ => NONE
            end

          fun addEntry (sid : int, ent : TomlCst.cst_entry) =
            let
              val prev = case IntMap.find (!secEntriesMap, sid) of SOME es => es | NONE => []
            in
              secEntriesMap := IntMap.insert (!secEntriesMap, sid, ent :: prev)
            end

          fun addSecMeta (sec : TomlCst.cst_section, dirtySec : bool, curPath : TomlPath.segment list, aotIdxOpt : int option) =
            secMetaMap := IntMap.insert (!secMetaMap, #id sec, (sec, dirtySec, curPath, aotIdxOpt))

          fun recordNewAfter (anchorOpt : int option, newSid : int) =
            case anchorOpt of
              SOME aid =>
                let
                  val prev = case IntMap.find (!anchoredNew, aid) of SOME xs => xs | NONE => []
                in
                  anchoredNew := IntMap.insert (!anchoredNew, aid, newSid :: prev)
                end
            | NONE => unanchoredNew := newSid :: !unanchoredNew

          fun collectNode (nd : znode, curPath : TomlPath.segment list, aotIdxOpt : int option) : unit =
            case nd of
              ZTable {secOpt, dirtySec, children, ...} =>
                (case secOpt of
                   SOME sec => addSecMeta (sec, dirtySec, curPath, aotIdxOpt)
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
                     | NONE => collectNode (#node ch, nextPath, NONE)
                   end) children)
            | ZAot {elems, ...} =>
                let
                  fun goAot (_, _, []) = ()
                    | goAot (idx, lastSidOpt, el :: rest) =
                        let
                          val elSidOpt =
                            case el of
                              ZTable {secOpt = SOME s, ...} => SOME (#id s)
                            | _ => NONE
                          val isNew =
                            case elSidOpt of
                              SOME sid => not (isSome (IntMap.find (origPosMap, sid)))
                            | NONE => false
                          val () =
                            case (isNew, elSidOpt) of
                              (true, SOME sid) => recordNewAfter (lastSidOpt, sid)
                            | _ => ()
                          val nextLast =
                            if isNew then elSidOpt
                            else
                              case lastOrigSecOf el of
                                SOME sid => SOME sid
                              | NONE => lastSidOpt
                        in
                          collectNode (el, curPath @ [TomlPath.Index idx], SOME idx);
                          goAot (idx + 1, nextLast, rest)
                        end
                in
                  goAot (0, NONE, elems)
                end
            | _ => ()

          val () = collectNode (rootTbl, [], NONE)

          fun findMeta sid = IntMap.find (!secMetaMap, sid)
          fun findEntries sid =
            case IntMap.find (!secEntriesMap, sid) of
              SOME esRev => List.rev esRev
            | NONE => []

          fun updateSectionMeta (sec : TomlCst.cst_section, curPath : TomlPath.segment list, aotIdxOpt : int option) : TomlCst.cst_section =
            let
              val newKind =
                case (#kind sec, aotIdxOpt) of
                  (TomlCst.ArrayTableSection r, SOME idx) =>
                    if #elemIndex r = idx then #kind sec
                    else TomlCst.ArrayTableSection {
                      cleanHeaderSpan = #cleanHeaderSpan r, headerTrivia = #headerTrivia r,
                      indent = #indent r, path = #path r, elemIndex = idx,
                      headerRaw = #headerRaw r, wsBeforeComment = #wsBeforeComment r,
                      inlineComment = #inlineComment r, headerLineEnding = #headerLineEnding r
                    }
                | _ => #kind sec
            in
              {id = #id sec, cleanSectionSpan = #cleanSectionSpan sec,
               kind = newKind, logicalPath = curPath, entries = #entries sec}
            end

          fun buildExtraChain (sid : int) : TomlCst.cst_section list =
            let
              val selfList =
                case findMeta sid of
                  NONE => []
                | SOME (sec, _, curPath, aotIdxOpt) =>
                    let
                      val s0 = updateSectionMeta (sec, curPath, aotIdxOpt)
                      val ents = ensureEntriesNewlines (nl, findEntries sid)
                    in
                      [{id = #id s0, cleanSectionSpan = NONE, kind = #kind s0,
                        logicalPath = #logicalPath s0, entries = ents}]
                    end
              val chained =
                case IntMap.find (!anchoredNew, sid) of
                  NONE => []
                | SOME childIdsRev => List.concat (List.map buildExtraChain (List.rev childIdsRev))
            in
              selfList @ chained
            end

          (* Preserve original section order, splicing newly inserted AoT sections right after their anchor *)
          val rebuiltWithAnchored =
            List.concat (List.map (fn origSec =>
              let
                val baseList =
                  case findMeta (#id origSec) of
                    NONE => []
                  | SOME (secFromTree, dirtySec, curPath, aotIdxOpt) =>
                      let
                        val newEntries = ensureEntriesNewlines (nl, findEntries (#id origSec))
                        val anyEntryDirty =
                          dirtySec orelse List.length newEntries <> List.length (#entries origSec)
                          orelse List.exists (fn e => not (isSome (#cleanLineSpan e))) newEntries
                        val sMeta = updateSectionMeta (if anyEntryDirty then secFromTree else origSec, curPath, aotIdxOpt)
                      in
                        if not anyEntryDirty then [sMeta]
                        else
                          [{id = #id sMeta, cleanSectionSpan = NONE, kind = #kind sMeta,
                            logicalPath = #logicalPath sMeta, entries = newEntries}]
                      end
                val afterList =
                  case IntMap.find (!anchoredNew, #id origSec) of
                    NONE => []
                  | SOME newIdsRev => List.concat (List.map buildExtraChain (List.rev newIdsRev))
              in
                baseList @ afterList
              end) (#sections d))

          val trailingExtra =
            List.concat (List.map buildExtraChain (List.rev (!unanchoredNew)))
          val finalSecs = ensureInterSectionNewlines (nl, rebuiltWithAnchored @ trailingExtra)
        in
          TomlCst.withDocSections (d, finalSecs, #insertedDelta r, #deletedDelta r)
        end
    end
end
