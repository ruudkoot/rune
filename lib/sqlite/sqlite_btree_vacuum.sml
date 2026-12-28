(* file: lib/sqlite/sqlite_btree_vacuum.sml *)
(* Internal B-tree auto_vacuum, incremental_vacuum, and VACUUM / VACUUM INTO
   engine for SqliteBtree. *)
structure SqliteBtreeVacuum =
struct
  structure B = SqliteBtreeBalance

  fun currentAutoVacuum (hdr : SqliteFormat.db_header) : B.auto_vacuum =
    if #largestRootPage hdr = 0w0 then B.VacuumNone
    else if #incrementalVacuum hdr = 0w0 then B.VacuumFull
    else B.VacuumIncremental

  fun setAutoVacuum (bt : B.btree_state, mode : B.auto_vacuum) : unit =
    let
      val p = #pager bt
    in
      B.withWriteTx (p, fn () =>
        let
          val () = B.ensurePage1Initialized p
          val hs = B.loadHdrState p
          val hdr = !(#hdr hs)
          val nPages = SqlitePager.pageCount p
          val pg1 = SqlitePager.getPage (p, 0w1)
          val bh1 = B.wrapFormat (fn () => SqliteFormat.decodePageHeader (pg1, SqliteFormat.headerSize))
          val isFresh = nPages <= 0w1 andalso #cellCount bh1 = 0
        in
          if isFresh then
            let
              val (lr, iv) =
                case mode of
                  B.VacuumNone => (0w0, 0w0)
                | B.VacuumFull => (0w1, 0w0)
                | B.VacuumIncremental => (0w1, 0w1)
            in
              #hdr hs := B.withAutoVacFields (hdr, lr, iv);
              #dirty hs := true;
              #pendingAutoVac bt := NONE;
              B.flushHdrState (p, hs);
              B.bumpVersion bt
            end
          else if B.isAutoVacuum hdr andalso
                  (mode = B.VacuumFull orelse mode = B.VacuumIncremental)
          then
            let
              val iv = if mode = B.VacuumIncremental then 0w1 else 0w0
            in
              #hdr hs := B.withAutoVacFields (hdr, #largestRootPage hdr, iv);
              #dirty hs := true;
              #pendingAutoVac bt := NONE;
              B.flushHdrState (p, hs);
              B.bumpVersion bt
            end
          else
            #pendingAutoVac bt := SOME mode
        end)
    end

  fun relocatePage (p : SqlitePager.pager, hs : B.hdr_state,
                    fromPg : Word32.word, toPg : Word32.word,
                    ptype : int, par : Word32.word) : unit =
    let
      val hdr = !(#hdr hs)
      val ps = #pageSize hdr
      val u = B.usableSize hdr
      val oldVec = SqlitePager.getPage (p, fromPg)
    in
      if ptype = B.ptrMapOverflow1 then
        let
          val ph = SqlitePager.getPage (p, par)
          val pOff = B.hdrOffset par
          val (pbh, pcells) = B.readPageCells (ph, pOff, u)
          val updated =
            List.map (fn c =>
              case c of
                B.LeafTableCell r =>
                  if #overflow r = fromPg then
                    B.LeafTableCell {rowid = #rowid r, payloadLen = #payloadLen r,
                                     localBytes = #localBytes r, overflow = toPg}
                  else c
              | B.LeafIndexCell r =>
                  if #overflow r = fromPg then
                    B.LeafIndexCell {payloadLen = #payloadLen r, localBytes = #localBytes r, overflow = toPg}
                  else c
              | B.InteriorIndexCell r =>
                  if #overflow r = fromPg then
                    B.InteriorIndexCell {leftChild = #leftChild r, payloadLen = #payloadLen r,
                                         localBytes = #localBytes r, overflow = toPg}
                  else c
              | B.InteriorTableCell _ => c) pcells
          val np = B.buildFreshPage (ps, u, pOff, if pOff > 0 then SOME ph else NONE,
                                     #kind pbh, #rightMostChild pbh, updated)
        in
          SqlitePager.writePage (p, par, np)
        end
      else if ptype = B.ptrMapOverflow2 then
        let
          val pv = SqlitePager.getPage (p, par)
          val parr = Word8Array.array (ps, 0w0)
        in
          Word8Array.copyVec {src = pv, dst = parr, di = 0};
          Binary.setU32BE (parr, 0, toPg);
          SqlitePager.writePage (p, par, Word8Array.vector parr)
        end
      else if ptype = B.ptrMapBtree then
        let
          val ph = SqlitePager.getPage (p, par)
          val pOff = B.hdrOffset par
          val (pbh, pcells) = B.readPageCells (ph, pOff, u)
          val newRmc =
            case #rightMostChild pbh of
              SOME r => if r = fromPg then SOME toPg else SOME r
            | NONE => NONE
          val updated =
            List.map (fn c =>
              case B.cellLeftChild c of
                SOME ch => if ch = fromPg then B.setCellLeftChild (c, toPg) else c
              | NONE => c) pcells
          val np = B.buildFreshPage (ps, u, pOff, if pOff > 0 then SOME ph else NONE,
                                     #kind pbh, newRmc, updated)
        in
          SqlitePager.writePage (p, par, np)
        end
      else ();
      SqlitePager.writePage (p, toPg, oldVec);
      B.writePtrmap (p, !(#hdr hs), toPg, ptype, par);
      if ptype = B.ptrMapOverflow1 orelse ptype = B.ptrMapOverflow2 then
        let
          val nx = Binary.getU32BE (oldVec, 0)
        in
          if nx <> 0w0 then B.writePtrmap (p, !(#hdr hs), nx, B.ptrMapOverflow2, toPg) else ()
        end
      else if ptype = B.ptrMapBtree then
        let
          val (cbh, ccells) = B.readPageCells (oldVec, 0, u)
        in
          B.updatePtrmapForNewPage (p, !(#hdr hs), toPg, #kind cbh, #rightMostChild cbh, ccells, SOME par)
        end
      else ()
    end

  fun incrementalVacuum (bt : B.btree_state, maxPages : int) : int =
    let
      val p = #pager bt
    in
      B.withWriteTx (p, fn () =>
        if SqlitePager.pageCount p <= 0w1 then 0
        else
          let
            val hs = B.loadHdrState p
            val hdr0 = !(#hdr hs)
            val ps = #pageSize hdr0
            val u = B.usableSize hdr0
            val lbp = B.lockBytePage ps
            val limit = if maxPages <= 0 then 2147483647 else maxPages
            fun step (reclaimed : int) : int =
              let
                val curHdr = !(#hdr hs)
                val nPages = SqlitePager.pageCount p
              in
                if reclaimed >= limit
                   orelse #totalFreelistPages curHdr = 0w0
                   orelse #firstFreelistTrunk curHdr = 0w0
                   orelse nPages <= 0w2
                then
                  reclaimed
                else if nPages = lbp then
                  (SqlitePager.truncatePages (p, Word32.- (nPages, 0w1));
                   step reclaimed)
                else if B.isPtrmapPage (nPages, ps, u) then
                  (SqlitePager.truncatePages (p, Word32.- (nPages, 0w1));
                   step reclaimed)
                else
                  case B.readPtrmap (p, u, nPages) of
                    NONE => reclaimed
                  | SOME (ptype, par) =>
                      if ptype = B.ptrMapRoot then reclaimed
                      else if ptype = B.ptrMapFree then
                        let
                          val _ = B.removePageFromFreelist (p, hs, nPages)
                        in
                          SqlitePager.truncatePages (p, Word32.- (nPages, 0w1));
                          step (reclaimed + 1)
                        end
                      else
                        let
                          val dest = B.allocPage (p, hs, ptype, par)
                        in
                          relocatePage (p, hs, nPages, dest, ptype, par);
                          SqlitePager.truncatePages (p, Word32.- (nPages, 0w1));
                          step (reclaimed + 1)
                        end
              end
            fun stripTrailingMeta () =
              let
                val nPages = SqlitePager.pageCount p
              in
                if nPages > 0w2 andalso (nPages = lbp orelse B.isPtrmapPage (nPages, ps, u)) then
                  (SqlitePager.truncatePages (p, Word32.- (nPages, 0w1));
                   stripTrailingMeta ())
                else ()
              end
          in
            if not (B.isAutoVacuum hdr0) then 0
            else
              let
                val n = step 0
                val () = stripTrailingMeta ()
                val curN = SqlitePager.pageCount p
                val curH = !(#hdr hs)
                val () =
                  if B.isAutoVacuum curH andalso Word32.> (#largestRootPage curH, curN) then
                    let val clamped = if Word32.< (curN, 0w1) then 0w1 else curN
                    in #hdr hs := B.withAutoVacFields (curH, clamped, #incrementalVacuum curH);
                       #dirty hs := true
                    end
                  else ()
              in
                B.flushHdrState (p, hs);
                if n > 0 then B.bumpVersion bt else ();
                n
              end
          end)
    end

  fun autoVacuumCompactIfFull (bt : B.btree_state) : unit =
    let
      val p = #pager bt
    in
      if SqlitePager.pageCount p <= 0w1 then ()
      else
        let
          val hdr = B.wrapFormat (fn () => SqlitePager.dbHeader p)
        in
          if B.isAutoVacuum hdr andalso #incrementalVacuum hdr = 0w0 andalso #totalFreelistPages hdr > 0w0 then
            ignore (incrementalVacuum (bt, 0))
          else ()
        end
    end

  fun collectFreelistPages (p : SqlitePager.pager, hdr : SqliteFormat.db_header) : SqliteJournal.PageSet.set =
    let
      val nPages = SqlitePager.pageCount p
      val u = B.usableSize hdr
      val maxLeaves = (u - 8) div 4
      fun walk (trunk : Word32.word, seen : SqliteJournal.PageSet.set, steps : int) : SqliteJournal.PageSet.set =
        if trunk = 0w0 then seen
        else if steps > Word32.toInt nPages + 1 orelse trunk < 0w2 orelse Word32.> (trunk, nPages) then seen
        else if SqliteJournal.PageSet.member (seen, trunk) then seen
        else
          let
            val tv = SqlitePager.getPage (p, trunk)
            val nextTrunk = Binary.getU32BE (tv, 0)
            val leafCount = Word32.toInt (Word32.min (Word32.fromInt maxLeaves, Binary.getU32BE (tv, 4)))
            fun addLeaves (i : int, s : SqliteJournal.PageSet.set) =
              if i >= leafCount then s
              else
                let val lp = Binary.getU32BE (tv, 8 + i * 4)
                in addLeaves (i + 1, SqliteJournal.PageSet.add (s, lp))
                end
            val seen1 = addLeaves (0, SqliteJournal.PageSet.add (seen, trunk))
          in
            walk (nextTrunk, seen1, steps + 1)
          end
    in
      walk (#firstFreelistTrunk hdr, SqliteJournal.PageSet.empty, 0)
    end

  fun discoverNonRootPages (p : SqlitePager.pager, hdr : SqliteFormat.db_header,
                            pgno : Word32.word, visited : SqliteJournal.PageSet.set,
                            nonRoots : SqliteJournal.PageSet.set)
        : SqliteJournal.PageSet.set * SqliteJournal.PageSet.set =
    if pgno = 0w0 orelse Word32.> (pgno, SqlitePager.pageCount p) orelse
       SqliteJournal.PageSet.member (visited, pgno)
    then (visited, nonRoots)
    else
      let
        val u = B.usableSize hdr
        val pv = SqlitePager.getPage (p, pgno)
        val (bh, cells) = B.readPageCells (pv, B.hdrOffset pgno, u)
        val visited1 = SqliteJournal.PageSet.add (visited, pgno)
        fun markOv (ov : Word32.word, nr : SqliteJournal.PageSet.set) : SqliteJournal.PageSet.set =
          let
            fun loop (cur : Word32.word, s : SqliteJournal.PageSet.set, steps : int) =
              if cur = 0w0 orelse Word32.> (cur, SqlitePager.pageCount p) orelse cur < 0w2 orelse
                 steps > Word32.toInt (SqlitePager.pageCount p) orelse SqliteJournal.PageSet.member (s, cur)
              then s
              else
                let
                  val ovVec = SqlitePager.getPage (p, cur)
                  val nx = Binary.getU32BE (ovVec, 0)
                in
                  loop (nx, SqliteJournal.PageSet.add (s, cur), steps + 1)
                end
          in
            loop (ov, nr, 0)
          end
        val (vis2, nr2) =
          List.foldl (fn (c, (vAcc, nrAcc)) =>
            let
              val nr1 =
                let val ov = B.cellOverflow c
                in if ov <> 0w0 then markOv (ov, nrAcc) else nrAcc
                end
            in
              case B.cellLeftChild c of
                SOME ch =>
                  discoverNonRootPages (p, hdr, ch, vAcc, SqliteJournal.PageSet.add (nr1, ch))
              | NONE => (vAcc, nr1)
            end) (visited1, nonRoots) cells
      in
        case #rightMostChild bh of
          SOME rmc => discoverNonRootPages (p, hdr, rmc, vis2, SqliteJournal.PageSet.add (nr2, rmc))
        | NONE => (vis2, nr2)
      end

  fun readFullCellPayload (p : SqlitePager.pager, u : int, c : B.mem_cell) : Word8Vector.vector =
    case c of
      B.LeafTableCell r => B.readOverflowChain (p, u, #overflow r, #payloadLen r, #localBytes r)
    | B.LeafIndexCell r => B.readOverflowChain (p, u, #overflow r, #payloadLen r, #localBytes r)
    | B.InteriorIndexCell r => B.readOverflowChain (p, u, #overflow r, #payloadLen r, #localBytes r)
    | B.InteriorTableCell _ => Byte.stringToBytes ""

  fun foldTreeEntries (p : SqlitePager.pager, u : int, pgno : Word32.word,
                       f : Int64.int option * Word8Vector.vector -> unit) : unit =
    let
      val nPages = SqlitePager.pageCount p
      val lbp = B.lockBytePage (SqlitePager.pageSize p)
      fun walk (cur : Word32.word, seen : SqliteJournal.PageSet.set, depth : int)
            : SqliteJournal.PageSet.set =
        if depth > 64 orelse SqliteJournal.PageSet.member (seen, cur) then
          raise B.BtreeError "cycle or excessive depth in B-tree"
        else if cur = 0w0 orelse Word32.> (cur, nPages) orelse cur = lbp then
          raise B.BtreeError "corrupt page pointer in B-tree"
        else
          let
            val seen1 = SqliteJournal.PageSet.add (seen, cur)
            val page = SqlitePager.getPage (p, cur)
            val (bh, cells) = B.readPageCells (page, B.hdrOffset cur, u)
          in
            case #kind bh of
              SqliteFormat.LeafTable =>
                (List.app (fn c =>
                   case c of
                     B.LeafTableCell r => f (SOME (#rowid r), readFullCellPayload (p, u, c))
                   | _ => raise B.BtreeError "unexpected cell in LeafTable") cells;
                 seen1)
            | SqliteFormat.InteriorTable =>
                let
                  val seen2 =
                    List.foldl (fn (c, s) =>
                      case c of
                        B.InteriorTableCell r => walk (#leftChild r, s, depth + 1)
                      | _ => raise B.BtreeError "unexpected cell in InteriorTable") seen1 cells
                in
                  case #rightMostChild bh of
                    SOME rmc => walk (rmc, seen2, depth + 1)
                  | NONE => seen2
                end
            | SqliteFormat.LeafIndex =>
                (List.app (fn c => f (NONE, readFullCellPayload (p, u, c))) cells;
                 seen1)
            | SqliteFormat.InteriorIndex =>
                let
                  val seen2 =
                    List.foldl (fn (c, s) =>
                      case c of
                        B.InteriorIndexCell r =>
                          let val s' = walk (#leftChild r, s, depth + 1)
                          in f (NONE, readFullCellPayload (p, u, c)); s'
                          end
                      | _ => raise B.BtreeError "unexpected cell in InteriorIndex") seen1 cells
                in
                  case #rightMostChild bh of
                    SOME rmc => walk (rmc, seen2, depth + 1)
                  | NONE => seen2
                end
          end
      val _ = walk (pgno, SqliteJournal.PageSet.empty, 0)
    in
      ()
    end

  type level_buf =
    {cells : B.mem_cell list ref,
     bytes : int ref}

  fun bulkLoadTree (srcP : SqlitePager.pager, srcU : int, srcRoot : Word32.word,
                    dstP : SqlitePager.pager, dstHs : B.hdr_state, dstRoot : Word32.word,
                    isTable : bool, mapSchemaRoot : (Word32.word -> Word32.word) option) : unit =
    let
      val dstHdr = !(#hdr dstHs)
      val dstPs = #pageSize dstHdr
      val dstU = B.usableSize dstHdr
      val enc = #textEncoding dstHdr
      val leafKind = if isTable then SqliteFormat.LeafTable else SqliteFormat.LeafIndex
      val intKind = if isTable then SqliteFormat.InteriorTable else SqliteFormat.InteriorIndex
      val leafCap = dstU - B.headerSize leafKind
      val intCap = dstU - B.headerSize intKind

      val levels : level_buf list ref = ref [{cells = ref [], bytes = ref 0}]

      fun getLevel (lvl : int) : level_buf =
        let
          fun nth (ls : level_buf list, i : int) =
            case ls of
              [] =>
                let val nb = {cells = ref [], bytes = ref 0}
                in levels := !levels @ [nb]; nb
                end
            | x :: xs => if i = 0 then x else nth (xs, i - 1)
        in
          nth (!levels, lvl)
        end

      fun flushLevel (lvl : int, rmcOpt : Word32.word option, isFinal : bool) : Word32.word =
        let
          val buf = getLevel lvl
          val cs = List.rev (!(#cells buf))
          val kind = if lvl = 0 then leafKind else intKind
          val pg =
            if isFinal andalso lvl = List.length (!levels) - 1 then dstRoot
            else B.allocPage (dstP, dstHs, B.ptrMapBtree, 0w0)
          val hOff = B.hdrOffset pg
          val preOpt = if pg = 0w1 then SOME (SqlitePager.getPage (dstP, 0w1)) else NONE
          val pv = B.buildFreshPage (dstPs, dstU, hOff, preOpt, kind, rmcOpt, cs)
        in
          SqlitePager.writePage (dstP, pg, pv);
          B.updatePtrmapForNewPage (dstP, !(#hdr dstHs), pg, kind, rmcOpt, cs,
            if pg = dstRoot then NONE else SOME 0w0);
          #cells buf := [];
          #bytes buf := 0;
          pg
        end

      fun pushCell (lvl : int, cell : B.mem_cell, rmcForPrev : Word32.word option) : unit =
        let
          val buf = getLevel lvl
          val cap = if lvl = 0 then leafCap else intCap
          val cNeed = 2 + B.cellByteSize cell
        in
          if !(#bytes buf) + cNeed <= cap orelse null (!(#cells buf)) then
            (#cells buf := cell :: !(#cells buf);
             #bytes buf := !(#bytes buf) + cNeed)
          else if isTable then
            if lvl = 0 then
              let
                val divRowid =
                  case !(#cells buf) of
                    B.LeafTableCell r :: _ => #rowid r
                  | _ => raise B.BtreeError "empty leaf buffer in bulkLoad"
                val flushedPg = flushLevel (lvl, NONE, false)
                val divCell = B.InteriorTableCell {leftChild = flushedPg, rowid = divRowid}
              in
                pushCell (lvl + 1, divCell, NONE);
                #cells buf := [cell];
                #bytes buf := cNeed
              end
            else
              let
                val (lastCell, restRev) =
                  case !(#cells buf) of
                    x :: xs => (x, xs)
                  | [] => raise B.BtreeError "empty interior buffer in bulkLoad"
                val (divRowid, newRmc) =
                  case lastCell of
                    B.InteriorTableCell r => (#rowid r, #leftChild r)
                  | _ => raise B.BtreeError "expected InteriorTableCell"
                val () = #cells buf := restRev
                val flushedPg = flushLevel (lvl, SOME newRmc, false)
                val divCell = B.InteriorTableCell {leftChild = flushedPg, rowid = divRowid}
              in
                pushCell (lvl + 1, divCell, NONE);
                #cells buf := [cell];
                #bytes buf := cNeed
              end
          else
            let
              val (lastCell, restRev) =
                case !(#cells buf) of
                  x :: xs => (x, xs)
                | [] => raise B.BtreeError "empty index buffer in bulkLoad"
              val () = #cells buf := restRev
              val newRmc =
                if lvl = 0 then NONE
                else B.cellLeftChild lastCell
              val flushedPg = flushLevel (lvl, newRmc, false)
              val divCell = B.toInteriorIndexCell (lastCell, flushedPg)
            in
              pushCell (lvl + 1, divCell, rmcForPrev);
              #cells buf := [cell];
              #bytes buf := cNeed
            end
        end

      fun rewriteSchemaPayload (rawPayload : Word8Vector.vector) : Word8Vector.vector =
        case mapSchemaRoot of
          NONE => rawPayload
        | SOME mapper =>
            let
              val vals = SqliteFormat.decodeRecord (enc, rawPayload)
            in
              case vals of
                [t, nm, tbl, SqliteValue.Int rPg, sql] =>
                  if rPg > (0 : Int64.int) then
                    let
                      val newR = mapper (Word32.fromLargeInt (Int64.toLarge rPg))
                    in
                      SqliteFormat.encodeRecord (enc,
                        [t, nm, tbl, SqliteValue.Int (Int64.fromLarge (Word32.toLargeInt newR)), sql])
                    end
                  else rawPayload
              | _ => rawPayload
            end

      fun onEntry (ridOpt : Int64.int option, rawPayload : Word8Vector.vector) : unit =
        let
          val payload = rewriteSchemaPayload rawPayload
          val plen = Word8Vector.length payload
          val locLen = B.localPayloadSize (leafKind, dstU, plen)
          val loc = Word8VectorSlice.vector (Word8VectorSlice.slice (payload, 0, SOME locLen))
          val ov =
            if plen > locLen then
              B.writeOverflowChain (dstP, dstHs, dstU, dstRoot, payload, locLen)
            else 0w0
          val cell =
            case ridOpt of
              SOME rid => B.LeafTableCell {rowid = rid, payloadLen = plen, localBytes = loc, overflow = ov}
            | NONE => B.LeafIndexCell {payloadLen = plen, localBytes = loc, overflow = ov}
        in
          pushCell (0, cell, NONE)
        end

      val () = foldTreeEntries (srcP, srcU, srcRoot, onEntry)

      val numLevels = List.length (!levels)
      fun flushAll (lvl : int, childRmcOpt : Word32.word option) : unit =
        if lvl >= numLevels then ()
        else
          let
            val rmcHere = if lvl = 0 then NONE else childRmcOpt
            val isTop = lvl = numLevels - 1
            val topKind = if lvl = 0 then leafKind else intKind
            val topBuf = getLevel lvl
            val exceedsPage1 =
              isTop andalso dstRoot = 0w1 andalso
              !(#bytes topBuf) > dstU - SqliteFormat.headerSize - B.headerSize topKind
          in
            if exceedsPage1 then
              let
                val chPg = flushLevel (lvl, rmcHere, false)
                val pre1 = SOME (SqlitePager.getPage (dstP, 0w1))
                val r1 = B.makeEmptyPage (dstPs, dstU, SqliteFormat.headerSize, pre1, intKind, SOME chPg)
              in
                SqlitePager.writePage (dstP, 0w1, r1)
              end
            else
              let
                val pg = flushLevel (lvl, rmcHere, isTop)
              in
                if isTop then ()
                else flushAll (lvl + 1, SOME pg)
              end
          end

      fun fixAllParentPtrmaps (pg : Word32.word, parentOpt : Word32.word option,
                               seen : SqliteJournal.PageSet.set, depth : int) : SqliteJournal.PageSet.set =
        if not (B.isAutoVacuum (!(#hdr dstHs))) then seen
        else if depth > 64 orelse SqliteJournal.PageSet.member (seen, pg) then
          raise B.BtreeError "cycle or excessive depth in fixAllParentPtrmaps"
        else
          let
            val seen1 = SqliteJournal.PageSet.add (seen, pg)
            val pv = SqlitePager.getPage (dstP, pg)
            val (bh, cells) = B.readPageCells (pv, B.hdrOffset pg, dstU)
            val () = B.updatePtrmapForNewPage (dstP, !(#hdr dstHs), pg, #kind bh, #rightMostChild bh, cells, parentOpt)
            val seen2 =
              List.foldl (fn (c, s) =>
                case B.cellLeftChild c of
                  SOME ch => fixAllParentPtrmaps (ch, SOME pg, s, depth + 1)
                | NONE => s) seen1 cells
          in
            case #rightMostChild bh of
              SOME rmc => fixAllParentPtrmaps (rmc, SOME pg, seen2, depth + 1)
            | NONE => seen2
          end
    in
      flushAll (0, NONE);
      ignore (fixAllParentPtrmaps (dstRoot, NONE, SqliteJournal.PageSet.empty, 0))
    end

  fun copyDatabaseCompact (bt : B.btree_state, dstP : SqlitePager.pager,
                           targetAutoVac : B.auto_vacuum) : unit =
    let
      val srcP = #pager bt
      val () = B.ensurePage1Initialized srcP
      val srcHdr = B.wrapFormat (fn () => SqlitePager.dbHeader srcP)
      val srcPs = #pageSize srcHdr
      val srcU = B.usableSize srcHdr
      val nPages = SqlitePager.pageCount srcP

      (* Initialize destination Page 1 *)
      val () = B.ensurePage1Initialized dstP
      val dstHs = B.loadHdrState dstP
      val (lrInit, ivInit) =
        case targetAutoVac of
          B.VacuumNone => (0w0, 0w0)
        | B.VacuumFull => (0w1, 0w0)
        | B.VacuumIncremental => (0w1, 0w1)
      val dstHdr0 : SqliteFormat.db_header =
        {pageSize = srcPs,
         writeVersion = if SqlitePager.journalMode dstP = SqlitePager.JournalWal then 2 else 1,
         readVersion = if SqlitePager.journalMode dstP = SqlitePager.JournalWal then 2 else 1,
         reservedSpace = #reservedSpace srcHdr,
         maxEmbeddedPayloadFrac = #maxEmbeddedPayloadFrac srcHdr,
         minEmbeddedPayloadFrac = #minEmbeddedPayloadFrac srcHdr,
         leafPayloadFrac = #leafPayloadFrac srcHdr,
         fileChangeCounter = #fileChangeCounter srcHdr,
         databaseSizePages = 0w1,
         firstFreelistTrunk = 0w0,
         totalFreelistPages = 0w0,
         schemaCookie = #schemaCookie srcHdr,
         schemaFormat = #schemaFormat srcHdr,
         defaultCacheSize = #defaultCacheSize srcHdr,
         largestRootPage = lrInit,
         textEncoding = #textEncoding srcHdr,
         userVersion = #userVersion srcHdr,
         incrementalVacuum = ivInit,
         applicationId = #applicationId srcHdr,
         versionValidFor = #versionValidFor srcHdr,
         sqliteVersionNumber = #sqliteVersionNumber srcHdr}
      val () = #hdr dstHs := dstHdr0
      val () = #dirty dstHs := true
      val () = B.flushHdrState (dstP, dstHs)

      (* Check Page 1 schema rows *)
      val schemaRootsRev : (Word32.word * bool) list ref = ref []
      val schemaRootSet = ref SqliteJournal.PageSet.empty
      val hasSchemaRows = ref false
      val lbp = B.lockBytePage srcPs
      val maxPgI64 = Int64.fromLarge (Word32.toLargeInt nPages)
      val () =
        foldTreeEntries (srcP, srcU, 0w1, fn (_, payload) =>
          let
            val vals = SqliteFormat.decodeRecord (#textEncoding srcHdr, payload)
          in
            case vals of
              [_, _, _, SqliteValue.Int rPg, _] =>
                if rPg > (1 : Int64.int) andalso rPg <= maxPgI64 then
                  let
                    val rp = Word32.fromLargeInt (Int64.toLarge rPg)
                  in
                    if rp = lbp orelse SqliteJournal.PageSet.member (!schemaRootSet, rp) then ()
                    else
                      let
                        val pv = SqlitePager.getPage (srcP, rp)
                        val bh = B.wrapFormat (fn () => SqliteFormat.decodePageHeader (pv, 0))
                      in
                        hasSchemaRows := true;
                        schemaRootSet := SqliteJournal.PageSet.add (!schemaRootSet, rp);
                        schemaRootsRev := (rp, B.isTableKind (#kind bh)) :: !schemaRootsRev
                      end
                  end
                else ()
            | _ => ()
          end)

      (* Discover all roots (two-pass when no sqlite_schema rows so child < root works) *)
      val freelistSet = collectFreelistPages (srcP, srcHdr)
      val (_, nonRoots1) = discoverNonRootPages (srcP, srcHdr, 0w1, SqliteJournal.PageSet.empty, SqliteJournal.PageSet.empty)

      fun isMetaOrFree (pg : Word32.word) : bool =
        pg = lbp orelse SqliteJournal.PageSet.member (freelistSet, pg) orelse
        (B.isAutoVacuum srcHdr andalso B.isPtrmapPage (pg, srcPs, srcU))

      fun collectAllNonRoots (pg : Word32.word, vis : SqliteJournal.PageSet.set, nr : SqliteJournal.PageSet.set)
            : SqliteJournal.PageSet.set =
        if Word32.> (pg, nPages) then nr
        else
          let
            val (vis', nr') =
              if isMetaOrFree pg orelse SqliteJournal.PageSet.member (nr, pg) then (vis, nr)
              else
                (discoverNonRootPages (srcP, srcHdr, pg, vis, nr)
                 handle B.BtreeError _ => (vis, nr)
                      | SqliteFormat.FormatError _ => (vis, nr))
          in
            if pg = nPages then nr'
            else collectAllNonRoots (Word32.+ (pg, 0w1), vis', nr')
          end

      fun scanRoots (pg : Word32.word, nr : SqliteJournal.PageSet.set,
                     roots : (Word32.word * bool) list) : (Word32.word * bool) list =
        if Word32.> (pg, nPages) then List.rev roots
        else
          let
            val nextRoots =
              if isMetaOrFree pg orelse SqliteJournal.PageSet.member (nr, pg) then roots
              else
                let
                  val pv = SqlitePager.getPage (srcP, pg)
                  val bh = B.wrapFormat (fn () => SqliteFormat.decodePageHeader (pv, 0))
                in
                  (pg, B.isTableKind (#kind bh)) :: roots
                end
          in
            if pg = nPages then List.rev nextRoots
            else scanRoots (Word32.+ (pg, 0w1), nr, nextRoots)
          end

      val allRoots =
        if !hasSchemaRows then
          ListSort.sort (fn ((a, _), (b, _)) => Word32.compare (a, b)) (List.rev (!schemaRootsRev))
        else if Word32.< (nPages, 0w2) then []
        else
          let
            val fullNr = collectAllNonRoots (0w2, SqliteJournal.PageSet.empty, nonRoots1)
          in
            scanRoots (0w2, fullNr, [])
          end

      val isContiguousFromStart =
        let
          fun expectedStart () = if targetAutoVac <> B.VacuumNone then 0w3 else 0w2
          fun checkSeq (rs : (Word32.word * bool) list, nextExp : Word32.word) : bool =
            case rs of
              [] => true
            | (r, _) :: rest =>
                let
                  fun skipMeta p =
                    if p = lbp orelse (targetAutoVac <> B.VacuumNone andalso B.isPtrmapPage (p, srcPs, srcU))
                    then skipMeta (Word32.+ (p, 0w1))
                    else p
                  val exp = skipMeta nextExp
                in
                  r = exp andalso checkSeq (rest, Word32.+ (exp, 0w1))
                end
        in
          checkSeq (allRoots, expectedStart ())
        end

      val preserveRoots = not (!hasSchemaRows) andalso isContiguousFromStart andalso
                          (B.isAutoVacuum srcHdr = (targetAutoVac <> B.VacuumNone))

      val rootMapping : (Word32.word * Word32.word * bool) list =
        List.map (fn (oldR, isTbl) =>
          let
            val kind = if isTbl then B.TableTree else B.IndexTree
            val newR =
              if preserveRoots then
                let val allocR = B.initTableRoot (dstP, dstHs, kind)
                in if allocR <> oldR then raise B.BtreeError "unexpected root numbering mismatch" else allocR
                end
              else B.initTableRoot (dstP, dstHs, kind)
          in
            (oldR, newR, isTbl)
          end) allRoots

      fun mapRoot (oldR : Word32.word) : Word32.word =
        case List.find (fn (oR, _, _) => oR = oldR) rootMapping of
          SOME (_, nR, _) => nR
        | NONE => oldR

      val schemaMapper = if !hasSchemaRows then SOME mapRoot else NONE
    in
      bulkLoadTree (srcP, srcU, 0w1, dstP, dstHs, 0w1, true, schemaMapper);
      List.app (fn (oldR, newR, isTbl) =>
        bulkLoadTree (srcP, srcU, oldR, dstP, dstHs, newR, isTbl, NONE)) rootMapping;
      B.flushHdrState (dstP, dstHs)
    end

  fun vacuum (bt : B.btree_state, destOpt : string option) : unit =
    let
      val srcP = #pager bt
    in
      case destOpt of
        SOME destPath =>
          B.withReadTx (srcP, fn () =>
            let
              val () =
                if SqlitePager.pageCount srcP = 0w0 then ()
                else ()
              val srcHdr =
                if SqlitePager.pageCount srcP = 0w0 then
                  SqliteFormat.defaultHeader {pageSize = SqlitePager.pageSize srcP, encoding = SqliteValue.Utf8}
                else B.wrapFormat (fn () => SqlitePager.dbHeader srcP)
              val vfs = SqlitePagerInternal.vfs srcP
              val () =
                if SqliteVfs.fileExists (vfs, destPath) then
                  raise B.BtreeError "output file already exists"
                else ()
              val dstP = SqlitePager.openPager
                {vfs = vfs,
                 path = destPath,
                 readOnly = false,
                 create = true,
                 pageSize = #pageSize srcHdr,
                 cachePages = 64,
                 journalMode = SqlitePager.JournalOff,
                 synchronous = SqlitePager.SyncFull,
                 lockingMode = SqlitePager.LockingNormal,
                 walAutoCheckpoint = 0,
                 busyTimeoutMs = SqlitePagerInternal.busyTimeoutMs srcP}
            in
              (if SqlitePager.pageCount srcP = 0w0 then
                 (SqlitePager.beginWrite dstP;
                  B.ensurePage1Initialized dstP;
                  SqlitePager.commit dstP;
                  SqlitePager.closePager dstP)
               else
                 (SqlitePager.beginWrite dstP;
                  copyDatabaseCompact (bt, dstP, currentAutoVacuum srcHdr);
                  SqlitePager.commit dstP;
                  SqlitePager.closePager dstP))
              handle ex => (SqlitePager.closePager dstP handle SqlitePager.PagerError _ => (); raise ex)
            end)
      | NONE =>
          B.withWriteTx (srcP, fn () =>
            let
              val () = B.ensurePage1Initialized srcP
              val srcHdr = B.wrapFormat (fn () => SqlitePager.dbHeader srcP)
              val targetAutoVac =
                case !(#pendingAutoVac bt) of
                  SOME m => m
                | NONE => currentAutoVacuum srcHdr
              val srcPath = SqlitePagerInternal.dbPath srcP
              val isMem = SqliteJournal.isMemPath srcPath
              val vfs = SqlitePagerInternal.vfs srcP
              val tmpPath = if isMem then ":memory:" else srcPath ^ "-vacuum-tmp"
              val () =
                if not isMem andalso SqliteVfs.fileExists (vfs, tmpPath) then
                  SqliteVfs.deleteFile (vfs, tmpPath, false)
                  handle SqliteVfs.VfsError _ => ()
                else ()
              val tmpP = SqlitePager.openPager
                {vfs = vfs,
                 path = tmpPath,
                 readOnly = false,
                 create = true,
                 pageSize = #pageSize srcHdr,
                 cachePages = 64,
                 journalMode = SqlitePager.JournalOff,
                 synchronous = SqlitePager.SyncOff,
                 lockingMode = SqlitePager.LockingNormal,
                 walAutoCheckpoint = 0,
                 busyTimeoutMs = 0}
              fun cleanupTmp () =
                ((SqlitePager.closePager tmpP handle SqlitePager.PagerError _ => ());
                 if not isMem andalso SqliteVfs.fileExists (vfs, tmpPath) then
                   (SqliteVfs.deleteFile (vfs, tmpPath, false) handle SqliteVfs.VfsError _ => ())
                 else ())
            in
              (SqlitePager.beginWrite tmpP;
               copyDatabaseCompact (bt, tmpP, targetAutoVac);
               SqlitePager.commit tmpP;
               let
                 val dstN = SqlitePager.pageCount tmpP
                 val isWal = SqlitePager.journalMode srcP = SqlitePager.JournalWal
                 val lbp = B.lockBytePage (#pageSize srcHdr)
                 fun copyPages pg =
                   if Word32.> (pg, dstN) then ()
                   else
                     (if pg <> lbp then
                        let
                          val pv = SqlitePager.getPage (tmpP, pg)
                          val pvFinal =
                            if pg = 0w1 then
                              let
                                val dh = B.wrapFormat (fn () => SqliteFormat.decodeDbHeader pv)
                                val fixedH : SqliteFormat.db_header =
                                  {pageSize = #pageSize dh,
                                   writeVersion = if isWal then 2 else 1,
                                   readVersion = if isWal then 2 else 1,
                                   reservedSpace = #reservedSpace dh,
                                   maxEmbeddedPayloadFrac = #maxEmbeddedPayloadFrac dh,
                                   minEmbeddedPayloadFrac = #minEmbeddedPayloadFrac dh,
                                   leafPayloadFrac = #leafPayloadFrac dh,
                                   fileChangeCounter = #fileChangeCounter srcHdr,
                                   databaseSizePages = dstN,
                                   firstFreelistTrunk = 0w0,
                                   totalFreelistPages = 0w0,
                                   schemaCookie = #schemaCookie dh,
                                   schemaFormat = #schemaFormat dh,
                                   defaultCacheSize = #defaultCacheSize dh,
                                   largestRootPage = #largestRootPage dh,
                                   textEncoding = #textEncoding dh,
                                   userVersion = #userVersion dh,
                                   incrementalVacuum = #incrementalVacuum dh,
                                   applicationId = #applicationId dh,
                                   versionValidFor = #fileChangeCounter srcHdr,
                                   sqliteVersionNumber = #sqliteVersionNumber dh}
                                val hb = SqliteFormat.encodeDbHeader fixedH
                                val arr = Word8Array.array (#pageSize dh, 0w0)
                              in
                                Word8Array.copyVec {src = pv, dst = arr, di = 0};
                                Word8Array.copyVec {src = hb, dst = arr, di = 0};
                                Word8Array.vector arr
                              end
                            else pv
                        in
                          SqlitePager.writePage (srcP, pg, pvFinal)
                        end
                      else ();
                      copyPages (Word32.+ (pg, 0w1)))
               in
                 copyPages 0w1;
                 SqlitePager.truncatePages (srcP, dstN);
                 #pendingAutoVac bt := NONE;
                 B.bumpVersion bt
               end;
               cleanupTmp ())
              handle ex => (cleanupTmp (); raise ex)
            end)
    end
end
