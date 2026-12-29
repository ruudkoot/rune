(* file: lib/sqlite/sqlite_btree.sml *)
(* SQLite 3 B-tree storage engine supporting table and index B-trees,
   `WITHOUT ROWID` tables, overflow chains, freelist and `auto_vacuum`
   pointer-map pages, `VACUUM`, and `PRAGMA integrity_check`.

   Implements: SQLITE_BTREE *)
structure SqliteBtree :> SQLITE_BTREE =
struct
  structure B = SqliteBtreeBalance
  structure V = SqliteBtreeVacuum
  structure C = SqliteBtreeCheck

  datatype tree_kind = datatype B.tree_kind
  datatype auto_vacuum = datatype B.auto_vacuum
  datatype seek_result = datatype B.seek_result

  type key_cmp = B.key_cmp
  type btree = B.btree_state

  exception BtreeError = B.BtreeError

  datatype cursor_pos =
      PosInvalid
    | PosBeforeFirst
    | PosAfterLast
    | PosAt of (Word32.word * int) list
    | PosDeletedRowid of Int64.int
    | PosDeletedIndex of SqliteValue.value list

  type cursor =
    {bt : btree,
     root : Word32.word,
     kind : tree_kind,
     cmp : key_cmp,
     writable : bool,
     closed : bool ref,
     pos : cursor_pos ref,
     cachedVer : Int64.int ref,
     cachedRowid : Int64.int option ref,
     cachedKey : SqliteValue.value list option ref}

  fun defaultKeyCmp (a : SqliteValue.value list, b : SqliteValue.value list) : order =
    case (a, b) of
      ([], []) => EQUAL
    | ([], _) => LESS
    | (_, []) => GREATER
    | (x :: xs, y :: ys) =>
        (case SqliteValue.compare (x, y) of
           EQUAL => defaultKeyCmp (xs, ys)
         | ord => ord)

  fun openBtree (p : SqlitePager.pager) : btree =
    {pager = p,
     version = ref (0 : Int64.int),
     pendingAutoVac = ref NONE}

  fun pager (bt : btree) : SqlitePager.pager = #pager bt

  fun createTable (bt : btree, kind : tree_kind) : SqlitePager.page_no =
    let
      val p = #pager bt
    in
      B.withWriteTx (p, fn () =>
        let
          val () = B.ensurePage1Initialized p
          val hs = B.loadHdrState p
          val rootPg = B.initTableRoot (p, hs, kind)
        in
          B.flushHdrState (p, hs);
          B.bumpVersion bt;
          rootPg
        end)
    end

  fun dropTable (bt : btree, root : SqlitePager.page_no) : unit =
    let
      val p = #pager bt
    in
      if root = 0w1 then raise BtreeError "cannot drop page 1"
      else if root = 0w0 then raise BtreeError "invalid root page 0"
      else
        B.withWriteTx (p, fn () =>
          let
            val () =
              if Word32.> (root, SqlitePager.pageCount p) then
                raise BtreeError "dropTable root page out of bounds"
              else ()
            val hs = B.loadHdrState p
            val u = B.usableSize (!(#hdr hs))
            val _ = B.freeSubtree (p, hs, u, root, true)
          in
            B.flushHdrState (p, hs);
            V.autoVacuumCompactIfFull bt;
            B.bumpVersion bt
          end)
    end

  fun clearTable (bt : btree, root : SqlitePager.page_no) : Int64.int =
    let
      val p = #pager bt
    in
      if root = 0w0 then raise BtreeError "invalid root page 0"
      else
        B.withWriteTx (p, fn () =>
          if SqlitePager.pageCount p = 0w0 orelse Word32.> (root, SqlitePager.pageCount p) then
            (0 : Int64.int)
          else
            let
              val hs = B.loadHdrState p
              val hdr = !(#hdr hs)
              val ps = #pageSize hdr
              val u = B.usableSize hdr
              val hOff = B.hdrOffset root
              val pv = SqlitePager.getPage (p, root)
              val bh = B.wrapFormat (fn () => SqliteFormat.decodePageHeader (pv, hOff))
              val emptyKind =
                if B.isTableKind (#kind bh) then SqliteFormat.LeafTable
                else SqliteFormat.LeafIndex
              val deleted = B.freeSubtree (p, hs, u, root, false)
              val preOpt = if root = 0w1 then SOME pv else NONE
              val emptyPg = B.makeEmptyPage (ps, u, hOff, preOpt, emptyKind, NONE)
            in
              SqlitePager.writePage (p, root, emptyPg);
              B.flushHdrState (p, hs);
              V.autoVacuumCompactIfFull bt;
              B.bumpVersion bt;
              deleted
            end)
    end

  fun openCursor {tree : btree,
                  root : SqlitePager.page_no,
                  kind : tree_kind,
                  cmp : key_cmp option,
                  writable : bool} : cursor =
    let
      val () =
        if writable andalso SqlitePagerInternal.isReadOnly (#pager tree) then
          raise BtreeError "cannot open writable cursor on read-only pager"
        else ()
    in
      {bt = tree,
       root = root,
       kind = kind,
       cmp = (case cmp of SOME f => f | NONE => defaultKeyCmp),
       writable = writable,
       closed = ref false,
       pos = ref PosInvalid,
       cachedVer = ref (!(#version tree)),
       cachedRowid = ref NONE,
       cachedKey = ref NONE}
    end

  fun closeCursor (c : cursor) : unit =
    (#closed c := true;
     #pos c := PosInvalid;
     #cachedRowid c := NONE;
     #cachedKey c := NONE)

  fun ensureOpen (c : cursor) : unit =
    if !(#closed c) then raise BtreeError "cursor is closed" else ()

  fun readHdrAndUsable (p : SqlitePager.pager) : SqliteFormat.db_header * int =
    let
      val hdr = B.wrapFormat (fn () => SqlitePager.dbHeader p)
    in
      (hdr, B.usableSize hdr)
    end

  fun rootExists (p : SqlitePager.pager, root : Word32.word) : bool =
    let
      val nPages = SqlitePager.pageCount p
    in
      if nPages = 0w0 orelse root = 0w0 orelse Word32.> (root, nPages) then false
      else if root = 0w1 then
        let val pg1 = SqlitePager.getPage (p, 0w1)
        in Binary.getU8 (pg1, SqliteFormat.headerSize) <> 0
        end
      else true
    end

  fun loadValidatedPage (p : SqlitePager.pager, u : int, pg : Word32.word)
        : Word8Vector.vector * int * SqliteFormat.btree_page_header * int =
    let
      val nPages = SqlitePager.pageCount p
      val lbp = B.lockBytePage (SqlitePager.pageSize p)
      val () =
        if pg = 0w0 orelse Word32.> (pg, nPages) orelse pg = lbp then
          raise BtreeError "corrupt B-tree page pointer"
        else ()
      val page = SqlitePager.getPage (p, pg)
      val hOff = B.hdrOffset pg
      val bh = B.wrapFormat (fn () => SqliteFormat.decodePageHeader (page, hOff))
      val () = B.validateCellArray (page, hOff, u, bh)
      val hdrSz = B.headerSize (#kind bh)
    in
      (page, hOff, bh, hdrSz)
    end

  fun cellPayloadAt (p : SqlitePager.pager, u : int, pg : Word32.word, idx : int) : Word8Vector.vector =
    let
      val (page, hOff, bh, hdrSz) = loadValidatedPage (p, u, pg)
      val off = B.getCellPointer (page, hOff, hdrSz, idx)
      val (mc, _) = B.decodeMemCell (#kind bh, u, page, off)
    in
      case mc of
        B.LeafTableCell r => B.readOverflowChain (p, u, #overflow r, #payloadLen r, #localBytes r)
      | B.LeafIndexCell r => B.readOverflowChain (p, u, #overflow r, #payloadLen r, #localBytes r)
      | B.InteriorIndexCell r => B.readOverflowChain (p, u, #overflow r, #payloadLen r, #localBytes r)
      | B.InteriorTableCell _ => raise BtreeError "interior table cell has no payload"
    end

  fun cellRecordAt (p : SqlitePager.pager, hdr : SqliteFormat.db_header, u : int,
                    pg : Word32.word, idx : int) : SqliteValue.value list =
    let
      val payload = cellPayloadAt (p, u, pg, idx)
    in
      B.wrapFormat (fn () => SqliteFormat.decodeRecord (#textEncoding hdr, payload))
    end

  fun cellRowidAt (p : SqlitePager.pager, u : int, pg : Word32.word, idx : int) : Int64.int =
    let
      val (page, hOff, bh, hdrSz) = loadValidatedPage (p, u, pg)
      val off = B.getCellPointer (page, hOff, hdrSz, idx)
    in
      B.decodeCellRowid (#kind bh, u, page, off)
    end

  fun updateCachedPos (c : cursor, newPos : cursor_pos) : unit =
    (#pos c := newPos;
     #cachedVer c := !(#version (#bt c));
     case newPos of
       PosAt ((pg, idx) :: _) =>
         let
           val p = #pager (#bt c)
           val (hdr, u) = readHdrAndUsable p
         in
           case #kind c of
             TableTree =>
               (#cachedRowid c := SOME (cellRowidAt (p, u, pg, idx));
                #cachedKey c := NONE)
           | IndexTree =>
               (#cachedKey c := SOME (cellRecordAt (p, hdr, u, pg, idx));
                #cachedRowid c := NONE)
         end
     | _ =>
         (#cachedRowid c := NONE;
          #cachedKey c := NONE))

  fun seekRowidInternal (c : cursor, target : Int64.int) : seek_result * (Word32.word * int) list * int =
    let
      val p = #pager (#bt c)
      val (_, u) = readHdrAndUsable p
      fun descend (pg : Word32.word, parents : (Word32.word * int) list,
                   seen : SqliteJournal.PageSet.set, depth : int)
            : seek_result * (Word32.word * int) list * int =
        if depth > 64 orelse SqliteJournal.PageSet.member (seen, pg) then
          raise BtreeError "B-tree cycle or excessive depth in seekRowid"
        else
        let
          val (page, hOff, bh, hdrSz) = loadValidatedPage (p, u, pg)
          val n = #cellCount bh
          val idx =
            BinarySearch.partitionPoint (fn mid =>
              let
                val off = B.getCellPointer (page, hOff, hdrSz, mid)
                val k = B.decodeCellRowid (#kind bh, u, page, off)
              in
                Int64.< (k, target)
              end) (0, n)
        in
          case #kind bh of
            SqliteFormat.InteriorTable =>
              let
                val ch = B.getChildPgno (page, hOff, hdrSz, bh, idx)
              in
                descend (ch, (pg, idx) :: parents, SqliteJournal.PageSet.add (seen, pg), depth + 1)
              end
          | SqliteFormat.LeafTable =>
              if n = 0 then (Empty, (pg, 0) :: parents, 0)
              else
                if idx < n then
                  let val rid = cellRowidAt (p, u, pg, idx)
                  in
                    if rid = target then (Exact, (pg, idx) :: parents, idx)
                    else (After, (pg, idx) :: parents, idx)
                  end
                else
                  (Before, (pg, n - 1) :: parents, n)
          | _ => raise BtreeError "expected TableTree page kind"
        end
    in
      if not (rootExists (p, #root c)) then (Empty, [], 0)
      else descend (#root c, [], SqliteJournal.PageSet.empty, 0)
    end

  fun seekIndexInternal (c : cursor, target : SqliteValue.value list)
        : seek_result * (Word32.word * int) list * int =
    let
      val p = #pager (#bt c)
      val (hdr, u) = readHdrAndUsable p
      val cmpFn = #cmp c
      fun descend (pg : Word32.word, parents : (Word32.word * int) list,
                   seen : SqliteJournal.PageSet.set, depth : int)
            : seek_result * (Word32.word * int) list * int =
        if depth > 64 orelse SqliteJournal.PageSet.member (seen, pg) then
          raise BtreeError "B-tree cycle or excessive depth in seekIndex"
        else
        let
          val (page, hOff, bh, hdrSz) = loadValidatedPage (p, u, pg)
          val n = #cellCount bh
          val hitOpt = ref (NONE : int option)
          val idx =
            BinarySearch.partitionPoint (fn mid =>
              let val vals = cellRecordAt (p, hdr, u, pg, mid)
              in
                case cmpFn (vals, target) of
                  EQUAL => (hitOpt := SOME mid; false)
                | LESS => true
                | GREATER => false
              end) (0, n)
          val eqOpt = !hitOpt
        in
          case #kind bh of
            SqliteFormat.InteriorIndex =>
              (case eqOpt of
                 SOME eqIdx => (Exact, (pg, eqIdx) :: parents, eqIdx)
               | NONE =>
                   let val ch = B.getChildPgno (page, hOff, hdrSz, bh, idx)
                   in descend (ch, (pg, idx) :: parents, SqliteJournal.PageSet.add (seen, pg), depth + 1)
                   end)
          | SqliteFormat.LeafIndex =>
              if n = 0 then (Empty, (pg, 0) :: parents, 0)
              else
                (case eqOpt of
                   SOME eqIdx => (Exact, (pg, eqIdx) :: parents, eqIdx)
                 | NONE =>
                     if idx < n then (After, (pg, idx) :: parents, idx)
                     else (Before, (pg, n - 1) :: parents, n))
          | _ => raise BtreeError "expected IndexTree page kind"
        end
    in
      if not (rootExists (p, #root c)) then (Empty, [], 0)
      else descend (#root c, [], SqliteJournal.PageSet.empty, 0)
    end

  fun syncCursor (c : cursor) : unit =
    (ensureOpen c;
     if !(#cachedVer c) = !(#version (#bt c)) then ()
     else
       case !(#pos c) of
         PosAt _ =>
           (case (#kind c, !(#cachedRowid c), !(#cachedKey c)) of
              (TableTree, SOME rid, _) =>
                let val (res, st, _) = seekRowidInternal (c, rid)
                in
                  case res of
                    Exact => updateCachedPos (c, PosAt st)
                  | _ => (#pos c := PosDeletedRowid rid; #cachedVer c := !(#version (#bt c)))
                end
            | (IndexTree, _, SOME k) =>
                let val (res, st, _) = seekIndexInternal (c, k)
                in
                  case res of
                    Exact => updateCachedPos (c, PosAt st)
                  | _ => (#pos c := PosDeletedIndex k; #cachedVer c := !(#version (#bt c)))
                end
            | _ => (#pos c := PosInvalid; #cachedVer c := !(#version (#bt c))))
       | _ => #cachedVer c := !(#version (#bt c)))

  fun descendLeftMost (p : SqlitePager.pager, pg : Word32.word, parents : (Word32.word * int) list)
        : (Word32.word * int) list option =
    let
      val (_, u) = readHdrAndUsable p
      fun go (cur : Word32.word, pars : (Word32.word * int) list,
              seen : SqliteJournal.PageSet.set, depth : int) : (Word32.word * int) list option =
        if depth > 64 orelse SqliteJournal.PageSet.member (seen, cur) then
          raise BtreeError "B-tree cycle or excessive depth in descendLeftMost"
        else
          let
            val (page, hOff, bh, hdrSz) = loadValidatedPage (p, u, cur)
            val n = #cellCount bh
            val seen1 = SqliteJournal.PageSet.add (seen, cur)
          in
            if not (B.isInteriorKind (#kind bh)) then
              if n = 0 then NONE else SOME ((cur, 0) :: pars)
            else
              let
                fun tryChild i =
                  if i > n then NONE
                  else
                    let
                      val ch = B.getChildPgno (page, hOff, hdrSz, bh, i)
                    in
                      case go (ch, (cur, i) :: pars, seen1, depth + 1) of
                        SOME st => SOME st
                      | NONE =>
                          if #kind bh = SqliteFormat.InteriorIndex andalso i < n then
                            SOME ((cur, i) :: pars)
                          else tryChild (i + 1)
                    end
              in
                tryChild 0
              end
          end
      val initSeen =
        List.foldl (fn ((ancPg, _), s) => SqliteJournal.PageSet.add (s, ancPg))
          SqliteJournal.PageSet.empty parents
    in
      go (pg, parents, initSeen, List.length parents)
    end

  fun descendRightMost (p : SqlitePager.pager, pg : Word32.word, parents : (Word32.word * int) list)
        : (Word32.word * int) list option =
    let
      val (_, u) = readHdrAndUsable p
      fun go (cur : Word32.word, pars : (Word32.word * int) list,
              seen : SqliteJournal.PageSet.set, depth : int) : (Word32.word * int) list option =
        if depth > 64 orelse SqliteJournal.PageSet.member (seen, cur) then
          raise BtreeError "B-tree cycle or excessive depth in descendRightMost"
        else
          let
            val (page, hOff, bh, hdrSz) = loadValidatedPage (p, u, cur)
            val n = #cellCount bh
            val seen1 = SqliteJournal.PageSet.add (seen, cur)
          in
            if not (B.isInteriorKind (#kind bh)) then
              if n = 0 then NONE else SOME ((cur, n - 1) :: pars)
            else
              let
                fun tryChild i =
                  if i < 0 then NONE
                  else
                    let
                      val ch = B.getChildPgno (page, hOff, hdrSz, bh, i)
                    in
                      case go (ch, (cur, i) :: pars, seen1, depth + 1) of
                        SOME st => SOME st
                      | NONE =>
                          if #kind bh = SqliteFormat.InteriorIndex andalso i > 0 then
                            SOME ((cur, i - 1) :: pars)
                          else tryChild (i - 1)
                    end
              in
                tryChild n
              end
          end
      val initSeen =
        List.foldl (fn ((ancPg, _), s) => SqliteJournal.PageSet.add (s, ancPg))
          SqliteJournal.PageSet.empty parents
    in
      go (pg, parents, initSeen, List.length parents)
    end

  fun first (c : cursor) : bool =
    (ensureOpen c;
     let
       val p = #pager (#bt c)
     in
       if not (rootExists (p, #root c)) then
         (updateCachedPos (c, PosInvalid); false)
       else
         case descendLeftMost (p, #root c, []) of
           SOME st => (updateCachedPos (c, PosAt st); true)
         | NONE => (updateCachedPos (c, PosInvalid); false)
     end)

  fun last (c : cursor) : bool =
    (ensureOpen c;
     let
       val p = #pager (#bt c)
     in
       if not (rootExists (p, #root c)) then
         (updateCachedPos (c, PosInvalid); false)
       else
         case descendRightMost (p, #root c, []) of
           SOME st => (updateCachedPos (c, PosAt st); true)
         | NONE => (updateCachedPos (c, PosInvalid); false)
     end)

  fun nextFromStack (p : SqlitePager.pager, kind : tree_kind, stack : (Word32.word * int) list)
        : (Word32.word * int) list option =
    case stack of
      [] => NONE
    | (pg, idx) :: rest =>
        let
          val page = SqlitePager.getPage (p, pg)
          val hOff = B.hdrOffset pg
          val bh = B.wrapFormat (fn () => SqliteFormat.decodePageHeader (page, hOff))
          val hdrSz = B.headerSize (#kind bh)
          val n = #cellCount bh
        in
          case kind of
            TableTree =>
              if not (B.isInteriorKind (#kind bh)) then
                if idx + 1 < n then SOME ((pg, idx + 1) :: rest)
                else popUpTable (p, rest)
              else popUpTable (p, stack)
          | IndexTree =>
              if B.isInteriorKind (#kind bh) then
                let
                  val ch = B.getChildPgno (page, hOff, hdrSz, bh, idx + 1)
                in
                  case descendLeftMost (p, ch, (pg, idx + 1) :: rest) of
                    SOME st => SOME st
                  | NONE =>
                      if idx + 1 < n then SOME ((pg, idx + 1) :: rest)
                      else popUpIndex (p, rest)
                end
              else if idx + 1 < n then
                SOME ((pg, idx + 1) :: rest)
              else
                popUpIndex (p, rest)
        end

  and popUpTable (p : SqlitePager.pager, parents : (Word32.word * int) list)
        : (Word32.word * int) list option =
    case parents of
      [] => NONE
    | (ancPg, ancIdx) :: ancRest =>
        let
          val page = SqlitePager.getPage (p, ancPg)
          val hOff = B.hdrOffset ancPg
          val bh = B.wrapFormat (fn () => SqliteFormat.decodePageHeader (page, hOff))
          val hdrSz = B.headerSize (#kind bh)
          val n = #cellCount bh
          fun trySib i =
            if i > n then popUpTable (p, ancRest)
            else
              let
                val ch = B.getChildPgno (page, hOff, hdrSz, bh, i)
              in
                case descendLeftMost (p, ch, (ancPg, i) :: ancRest) of
                  SOME st => SOME st
                | NONE => trySib (i + 1)
              end
        in
          trySib (ancIdx + 1)
        end

  and popUpIndex (p : SqlitePager.pager, parents : (Word32.word * int) list)
        : (Word32.word * int) list option =
    case parents of
      [] => NONE
    | (ancPg, ancIdx) :: ancRest =>
        let
          val page = SqlitePager.getPage (p, ancPg)
          val hOff = B.hdrOffset ancPg
          val bh = B.wrapFormat (fn () => SqliteFormat.decodePageHeader (page, hOff))
          val n = #cellCount bh
        in
          if ancIdx < n then SOME ((ancPg, ancIdx) :: ancRest)
          else popUpIndex (p, ancRest)
        end

  fun prevFromStack (p : SqlitePager.pager, kind : tree_kind, stack : (Word32.word * int) list)
        : (Word32.word * int) list option =
    case stack of
      [] => NONE
    | (pg, idx) :: rest =>
        let
          val page = SqlitePager.getPage (p, pg)
          val hOff = B.hdrOffset pg
          val bh = B.wrapFormat (fn () => SqliteFormat.decodePageHeader (page, hOff))
          val hdrSz = B.headerSize (#kind bh)
        in
          case kind of
            TableTree =>
              if not (B.isInteriorKind (#kind bh)) then
                if idx > 0 then SOME ((pg, idx - 1) :: rest)
                else popDownTable (p, rest)
              else popDownTable (p, stack)
          | IndexTree =>
              if B.isInteriorKind (#kind bh) then
                let
                  val ch = B.getChildPgno (page, hOff, hdrSz, bh, idx)
                in
                  case descendRightMost (p, ch, (pg, idx) :: rest) of
                    SOME st => SOME st
                  | NONE =>
                      if idx > 0 then SOME ((pg, idx - 1) :: rest)
                      else popDownIndex (p, rest)
                end
              else if idx > 0 then
                SOME ((pg, idx - 1) :: rest)
              else
                popDownIndex (p, rest)
        end

  and popDownTable (p : SqlitePager.pager, parents : (Word32.word * int) list)
        : (Word32.word * int) list option =
    case parents of
      [] => NONE
    | (ancPg, ancIdx) :: ancRest =>
        let
          val page = SqlitePager.getPage (p, ancPg)
          val hOff = B.hdrOffset ancPg
          val bh = B.wrapFormat (fn () => SqliteFormat.decodePageHeader (page, hOff))
          val hdrSz = B.headerSize (#kind bh)
          fun trySib i =
            if i < 0 then popDownTable (p, ancRest)
            else
              let
                val ch = B.getChildPgno (page, hOff, hdrSz, bh, i)
              in
                case descendRightMost (p, ch, (ancPg, i) :: ancRest) of
                  SOME st => SOME st
                | NONE => trySib (i - 1)
              end
        in
          trySib (ancIdx - 1)
        end

  and popDownIndex (p : SqlitePager.pager, parents : (Word32.word * int) list)
        : (Word32.word * int) list option =
    case parents of
      [] => NONE
    | (ancPg, ancIdx) :: ancRest =>
        if ancIdx > 0 then SOME ((ancPg, ancIdx - 1) :: ancRest)
        else popDownIndex (p, ancRest)

  fun next (c : cursor) : bool =
    (syncCursor c;
     let
       val p = #pager (#bt c)
     in
       case !(#pos c) of
         PosInvalid => false
       | PosAfterLast => false
       | PosBeforeFirst => first c
       | PosAt st =>
           (case nextFromStack (p, #kind c, st) of
              SOME nst => (updateCachedPos (c, PosAt nst); true)
            | NONE => (updateCachedPos (c, PosAfterLast); false))
       | PosDeletedRowid rid =>
           let val (res, st, _) = seekRowidInternal (c, rid)
           in
             case res of
               Empty => (updateCachedPos (c, PosAfterLast); false)
             | Exact => (updateCachedPos (c, PosAt st); true)
             | After => (updateCachedPos (c, PosAt st); true)
             | Before =>
                 (case nextFromStack (p, TableTree, st) of
                    SOME nst => (updateCachedPos (c, PosAt nst); true)
                  | NONE => (updateCachedPos (c, PosAfterLast); false))
           end
       | PosDeletedIndex key =>
           let val (res, st, _) = seekIndexInternal (c, key)
           in
             case res of
               Empty => (updateCachedPos (c, PosAfterLast); false)
             | Exact => (updateCachedPos (c, PosAt st); true)
             | After => (updateCachedPos (c, PosAt st); true)
             | Before =>
                 (case nextFromStack (p, IndexTree, st) of
                    SOME nst => (updateCachedPos (c, PosAt nst); true)
                  | NONE => (updateCachedPos (c, PosAfterLast); false))
           end
     end)

  fun prev (c : cursor) : bool =
    (syncCursor c;
     let
       val p = #pager (#bt c)
     in
       case !(#pos c) of
         PosInvalid => false
       | PosBeforeFirst => false
       | PosAfterLast => last c
       | PosAt st =>
           (case prevFromStack (p, #kind c, st) of
              SOME pst => (updateCachedPos (c, PosAt pst); true)
            | NONE => (updateCachedPos (c, PosBeforeFirst); false))
       | PosDeletedRowid rid =>
           let val (res, st, _) = seekRowidInternal (c, rid)
           in
             case res of
               Empty => (updateCachedPos (c, PosBeforeFirst); false)
             | Exact => (updateCachedPos (c, PosAt st); true)
             | Before => (updateCachedPos (c, PosAt st); true)
             | After =>
                 (case prevFromStack (p, TableTree, st) of
                    SOME pst => (updateCachedPos (c, PosAt pst); true)
                  | NONE => (updateCachedPos (c, PosBeforeFirst); false))
           end
       | PosDeletedIndex key =>
           let val (res, st, _) = seekIndexInternal (c, key)
           in
             case res of
               Empty => (updateCachedPos (c, PosBeforeFirst); false)
             | Exact => (updateCachedPos (c, PosAt st); true)
             | Before => (updateCachedPos (c, PosAt st); true)
             | After =>
                 (case prevFromStack (p, IndexTree, st) of
                    SOME pst => (updateCachedPos (c, PosAt pst); true)
                  | NONE => (updateCachedPos (c, PosBeforeFirst); false))
           end
     end)

  fun seekRowid (c : cursor, rowid : Int64.int) : seek_result =
    (ensureOpen c;
     if #kind c <> TableTree then raise BtreeError "seekRowid requires TableTree cursor"
     else
       let
         val (res, st, _) = seekRowidInternal (c, rowid)
       in
         case res of
           Empty => (updateCachedPos (c, PosInvalid); Empty)
         | _ => (updateCachedPos (c, PosAt st); res)
       end)

  fun seekIndex (c : cursor, key : SqliteValue.value list) : seek_result =
    (ensureOpen c;
     if #kind c <> IndexTree then raise BtreeError "seekIndex requires IndexTree cursor"
     else
       let
         val (res, st, _) = seekIndexInternal (c, key)
       in
         case res of
           Empty => (updateCachedPos (c, PosInvalid); Empty)
         | _ => (updateCachedPos (c, PosAt st); res)
       end)

  fun currentRowid (c : cursor) : Int64.int =
    (syncCursor c;
     if #kind c <> TableTree then raise BtreeError "currentRowid requires TableTree cursor"
     else
       case !(#pos c) of
         PosAt ((pg, idx) :: _) =>
           let
             val p = #pager (#bt c)
             val (_, u) = readHdrAndUsable p
           in
             cellRowidAt (p, u, pg, idx)
           end
       | _ => raise BtreeError "cursor is not positioned on a valid row")

  fun currentPayload (c : cursor) : Word8Vector.vector =
    (syncCursor c;
     case !(#pos c) of
       PosAt ((pg, idx) :: _) =>
         let
           val p = #pager (#bt c)
           val (_, u) = readHdrAndUsable p
         in
           cellPayloadAt (p, u, pg, idx)
         end
     | _ => raise BtreeError "cursor is not positioned on a valid entry")

  fun currentRecord (c : cursor) : SqliteValue.value list =
    (syncCursor c;
     case !(#pos c) of
       PosAt ((pg, idx) :: _) =>
         let
           val p = #pager (#bt c)
           val (hdr, u) = readHdrAndUsable p
         in
           cellRecordAt (p, hdr, u, pg, idx)
         end
     | _ => raise BtreeError "cursor is not positioned on a valid entry")

  fun buildLeafCell (p : SqlitePager.pager, hs : B.hdr_state, u : int,
                     ownerPg : Word32.word, kind : SqliteFormat.page_kind,
                     rowidOpt : Int64.int option, payload : Word8Vector.vector) : B.mem_cell =
    let
      val plen = Word8Vector.length payload
      val locLen = B.localPayloadSize (kind, u, plen)
      val loc = Word8VectorSlice.vector (Word8VectorSlice.slice (payload, 0, SOME locLen))
      val ov =
        if plen > locLen then B.writeOverflowChain (p, hs, u, ownerPg, payload, locLen)
        else 0w0
    in
      case rowidOpt of
        SOME rid => B.LeafTableCell {rowid = rid, payloadLen = plen, localBytes = loc, overflow = ov}
      | NONE => B.LeafIndexCell {payloadLen = plen, localBytes = loc, overflow = ov}
    end

  fun insertTable (c : cursor, rowid : Int64.int, payload : Word8Vector.vector) : unit =
    (ensureOpen c;
     if not (#writable c) then raise BtreeError "insertTable requires writable cursor"
     else if #kind c <> TableTree then raise BtreeError "insertTable requires TableTree cursor"
     else
       let
         val bt = #bt c
         val p = #pager bt
       in
         B.withWriteTx (p, fn () =>
           let
             val () = B.ensurePage1Initialized p
             val hs = B.loadHdrState p
             val u = B.usableSize (!(#hdr hs))
             val (res, stack, insertIdx) = seekRowidInternal (c, rowid)
             val freedOldOv = ref false
             val () =
               case (res, stack) of
                 (Exact, (leafPg, idx) :: parents) =>
                   let
                     val page0 = SqlitePager.getPage (p, leafPg)
                     val hOff = B.hdrOffset leafPg
                     val hdrSz = B.headerSize SqliteFormat.LeafTable
                     val off = B.getCellPointer (page0, hOff, hdrSz, idx)
                     val (oldCell, _) = B.decodeMemCell (SqliteFormat.LeafTable, u, page0, off)
                     val oldOv = B.cellOverflow oldCell
                     val () =
                       if oldOv <> 0w0 then
                         (B.freeOverflowChain (p, hs, oldOv); freedOldOv := true)
                       else ()
                     val page1 = B.deleteCellOnPage (SqlitePager.getPage (p, leafPg), hOff, u, idx)
                     val () = SqlitePager.writePage (p, leafPg, page1)
                     val newCell = buildLeafCell (p, hs, u, leafPg, SqliteFormat.LeafTable, SOME rowid, payload)
                   in
                     B.insertCellAt (p, hs, (leafPg, idx) :: parents, newCell)
                   end
               | (_, (leafPg, _) :: parents) =>
                   let
                     val newCell = buildLeafCell (p, hs, u, leafPg, SqliteFormat.LeafTable, SOME rowid, payload)
                   in
                     B.insertCellAt (p, hs, (leafPg, insertIdx) :: parents, newCell)
                   end
               | (_, []) => raise BtreeError "missing root page in insertTable"
           in
             B.flushHdrState (p, hs);
             if !freedOldOv then V.autoVacuumCompactIfFull bt else ();
             B.bumpVersion bt;
             let val (_, newSt, _) = seekRowidInternal (c, rowid)
             in updateCachedPos (c, PosAt newSt)
             end
           end)
       end)

  fun insertIndex (c : cursor, key : SqliteValue.value list, payload : Word8Vector.vector) : unit =
    (ensureOpen c;
     if not (#writable c) then raise BtreeError "insertIndex requires writable cursor"
     else if #kind c <> IndexTree then raise BtreeError "insertIndex requires IndexTree cursor"
     else
       let
         val bt = #bt c
         val p = #pager bt
       in
         B.withWriteTx (p, fn () =>
           let
             val () = B.ensurePage1Initialized p
             val hs = B.loadHdrState p
             val u = B.usableSize (!(#hdr hs))
             val (res, stack, insertIdx) = seekIndexInternal (c, key)
             val freedOldOv = ref false
             val () =
               case (res, stack) of
                 (Exact, (matchPg, idx) :: parents) =>
                   let
                     val page0 = SqlitePager.getPage (p, matchPg)
                     val hOff = B.hdrOffset matchPg
                     val bh = B.wrapFormat (fn () => SqliteFormat.decodePageHeader (page0, hOff))
                     val hdrSz = B.headerSize (#kind bh)
                     val off = B.getCellPointer (page0, hOff, hdrSz, idx)
                     val (oldCell, _) = B.decodeMemCell (#kind bh, u, page0, off)
                     val oldOv = B.cellOverflow oldCell
                     val () =
                       if oldOv <> 0w0 then
                         (B.freeOverflowChain (p, hs, oldOv); freedOldOv := true)
                       else ()
                     val page1 = B.deleteCellOnPage (SqlitePager.getPage (p, matchPg), hOff, u, idx)
                     val () = SqlitePager.writePage (p, matchPg, page1)
                     val plen = Word8Vector.length payload
                     val locLen = B.localPayloadSize (#kind bh, u, plen)
                     val loc = Word8VectorSlice.vector (Word8VectorSlice.slice (payload, 0, SOME locLen))
                     val ov =
                       if plen > locLen then B.writeOverflowChain (p, hs, u, matchPg, payload, locLen)
                       else 0w0
                     val newCell =
                       case oldCell of
                         B.InteriorIndexCell r =>
                           B.InteriorIndexCell
                             {leftChild = #leftChild r, payloadLen = plen, localBytes = loc, overflow = ov}
                       | _ =>
                           B.LeafIndexCell {payloadLen = plen, localBytes = loc, overflow = ov}
                   in
                     B.insertCellAt (p, hs, (matchPg, idx) :: parents, newCell)
                   end
               | (_, (leafPg, _) :: parents) =>
                   let
                     val newCell = buildLeafCell (p, hs, u, leafPg, SqliteFormat.LeafIndex, NONE, payload)
                   in
                     B.insertCellAt (p, hs, (leafPg, insertIdx) :: parents, newCell)
                   end
               | (_, []) => raise BtreeError "missing root page in insertIndex"
           in
             B.flushHdrState (p, hs);
             if !freedOldOv then V.autoVacuumCompactIfFull bt else ();
             B.bumpVersion bt;
             let val (_, newSt, _) = seekIndexInternal (c, key)
             in updateCachedPos (c, PosAt newSt)
             end
           end)
       end)

  fun findPathToLeafByKey (p : SqlitePager.pager, hdr : SqliteFormat.db_header, u : int,
                           cmpFn : key_cmp, root : Word32.word, targetLeaf : Word32.word,
                           predKey : SqliteValue.value list) : (Word32.word * int) list =
    let
      fun descend (pg : Word32.word, parents : (Word32.word * int) list,
                   seen : SqliteJournal.PageSet.set, depth : int) : (Word32.word * int) list =
        if pg = targetLeaf then parents
        else if depth > 64 orelse SqliteJournal.PageSet.member (seen, pg) then
          raise BtreeError "B-tree cycle or excessive depth in findPathToLeafByKey"
        else
          let
            val (page, hOff, bh, hdrSz) = loadValidatedPage (p, u, pg)
            val n = #cellCount bh
            val () = if not (B.isInteriorKind (#kind bh)) then raise BtreeError "lost predecessor leaf" else ()
            fun findSlot (lo : int, hi : int) : int =
              if lo >= hi then lo
              else
                let
                  val mid = lo + (hi - lo) div 2
                  val vals = cellRecordAt (p, hdr, u, pg, mid)
                in
                  case cmpFn (vals, predKey) of
                    LESS => findSlot (mid + 1, hi)
                  | _ => findSlot (lo, mid)
                end
            val idx = findSlot (0, n)
            val ch = B.getChildPgno (page, hOff, hdrSz, bh, idx)
          in
            descend (ch, (pg, idx) :: parents, SqliteJournal.PageSet.add (seen, pg), depth + 1)
          end
    in
      descend (root, [], SqliteJournal.PageSet.empty, 0)
    end

  fun deleteCurrent (c : cursor) : unit =
    (syncCursor c;
     if not (#writable c) then raise BtreeError "deleteCurrent requires writable cursor"
     else
       case !(#pos c) of
         PosAt (stack as ((pg, idx) :: parents)) =>
           let
             val bt = #bt c
             val p = #pager bt
             val (hdr0, u0) = readHdrAndUsable p
             val deletedPos =
               case #kind c of
                 TableTree => PosDeletedRowid (cellRowidAt (p, u0, pg, idx))
               | IndexTree => PosDeletedIndex (cellRecordAt (p, hdr0, u0, pg, idx))
           in
             B.withWriteTx (p, fn () =>
               let
                 val hs = B.loadHdrState p
                 val hdr = !(#hdr hs)
                 val u = B.usableSize hdr
                 val page0 = SqlitePager.getPage (p, pg)
                 val hOff = B.hdrOffset pg
                 val bh = B.wrapFormat (fn () => SqliteFormat.decodePageHeader (page0, hOff))
                 val hdrSz = B.headerSize (#kind bh)
                 val off = B.getCellPointer (page0, hOff, hdrSz, idx)
                 val (targetCell, _) = B.decodeMemCell (#kind bh, u, page0, off)
               in
                 if not (B.isInteriorKind (#kind bh)) then
                   let
                     val ov = B.cellOverflow targetCell
                     val () = if ov <> 0w0 then B.freeOverflowChain (p, hs, ov) else ()
                     val page1 = B.deleteCellOnPage (page0, hOff, u, idx)
                   in
                     SqlitePager.writePage (p, pg, page1);
                     B.maybeRebalanceAfterDelete (p, hs, parents, pg)
                   end
                 else
                   let
                     val leftCh =
                       case B.cellLeftChild targetCell of
                         SOME ch => ch
                       | NONE => raise BtreeError "InteriorIndex cell missing leftChild"
                     fun findRightMostLeaf (curPg : Word32.word, seen : SqliteJournal.PageSet.set, depth : int)
                           : Word32.word * int =
                       if depth > 64 orelse SqliteJournal.PageSet.member (seen, curPg) then
                         raise BtreeError "B-tree cycle or excessive depth in deleteCurrent"
                       else
                         let
                           val (_, _, cbh, _) = loadValidatedPage (p, u, curPg)
                         in
                           case #rightMostChild cbh of
                             SOME rmc => findRightMostLeaf (rmc, SqliteJournal.PageSet.add (seen, curPg), depth + 1)
                           | NONE => (curPg, #cellCount cbh - 1)
                         end
                     val (predLeaf, predIdx) = findRightMostLeaf (leftCh, SqliteJournal.PageSet.singleton pg, 0)
                     val () = if predIdx < 0 then raise BtreeError "empty subtree in InteriorIndex" else ()
                     val predKey = cellRecordAt (p, hdr, u, predLeaf, predIdx)
                     val predPage = SqlitePager.getPage (p, predLeaf)
                     val predHdrSz = B.headerSize SqliteFormat.LeafIndex
                     val predOff = B.getCellPointer (predPage, 0, predHdrSz, predIdx)
                     val (predCell, _) = B.decodeMemCell (SqliteFormat.LeafIndex, u, predPage, predOff)
                     val predPageAfter = B.deleteCellOnPage (predPage, 0, u, predIdx)
                     val () = SqlitePager.writePage (p, predLeaf, predPageAfter)

                     val targetOv = B.cellOverflow targetCell
                     val () = if targetOv <> 0w0 then B.freeOverflowChain (p, hs, targetOv) else ()
                     val page1 = B.deleteCellOnPage (SqlitePager.getPage (p, pg), hOff, u, idx)
                     val () = SqlitePager.writePage (p, pg, page1)

                     val replCell = B.toInteriorIndexCell (predCell, leftCh)
                     val replOv = B.cellOverflow replCell
                     val () =
                       if replOv <> 0w0 andalso B.isAutoVacuum (!(#hdr hs)) then
                         B.writePtrmap (p, !(#hdr hs), replOv, B.ptrMapOverflow1, pg)
                       else ()
                     val () = B.insertCellAt (p, hs, (pg, idx) :: parents, replCell)
                     val predParents = findPathToLeafByKey (p, !(#hdr hs), u, #cmp c, #root c, predLeaf, predKey)
                   in
                     B.maybeRebalanceAfterDelete (p, hs, predParents, predLeaf)
                   end;
                 B.flushHdrState (p, hs);
                 V.autoVacuumCompactIfFull bt;
                 B.bumpVersion bt;
                 #pos c := deletedPos;
                 #cachedVer c := !(#version bt);
                 #cachedRowid c := NONE;
                 #cachedKey c := NONE
               end)
           end
       | _ => raise BtreeError "deleteCurrent requires cursor positioned on a valid entry")

  fun countEntries (bt : btree, root : SqlitePager.page_no) : Int64.int =
    let
      val p = #pager bt
    in
      B.withReadTx (p, fn () =>
        if not (rootExists (p, root)) then (0 : Int64.int)
        else
          let
            val (_, u) = readHdrAndUsable p
            fun countSub (pg : Word32.word, seen : SqliteJournal.PageSet.set, depth : int)
                  : Int64.int * SqliteJournal.PageSet.set =
              if depth > 64 orelse SqliteJournal.PageSet.member (seen, pg) then
                raise BtreeError "cycle or excessive depth detected in countEntries"
              else
                let
                  val seen1 = SqliteJournal.PageSet.add (seen, pg)
                  val (page, hOff, bh, hdrSz) = loadValidatedPage (p, u, pg)
                  val n = #cellCount bh
                in
                  if not (B.isInteriorKind (#kind bh)) then
                    (Int64.fromInt n, seen1)
                  else
                    let
                      val selfCount : Int64.int =
                        if B.isTableKind (#kind bh) then 0 else Int64.fromInt n
                      fun sumChildren (i : int, acc : Int64.int, s : SqliteJournal.PageSet.set)
                            : Int64.int * SqliteJournal.PageSet.set =
                        if i > n then (acc, s)
                        else
                          let
                            val ch = B.getChildPgno (page, hOff, hdrSz, bh, i)
                            val (subC, s') = countSub (ch, s, depth + 1)
                          in
                            sumChildren (i + 1, acc + subC, s')
                          end
                    in
                      sumChildren (0, selfCount, seen1)
                    end
                end
            val (total, _) = countSub (root, SqliteJournal.PageSet.empty, 0)
          in
            total
          end)
    end

  fun setAutoVacuum (bt : btree, mode : auto_vacuum) : unit =
    V.setAutoVacuum (bt, mode)

  fun incrementalVacuum (bt : btree, maxPages : int) : int =
    V.incrementalVacuum (bt, maxPages)

  fun vacuum (bt : btree, destPath : string option) : unit =
    V.vacuum (bt, destPath)

  fun integrityCheck (bt : btree, maxErrors : int) : string list =
    C.integrityCheck (bt, maxErrors)

  fun quickCheck (bt : btree, maxErrors : int) : string list =
    C.quickCheck (bt, maxErrors)
end
