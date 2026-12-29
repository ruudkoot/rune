(* file: lib/sqlite/sqlite_btree_check.sml *)
(* Internal B-tree integrity_check and quick_check diagnostics for SqliteBtree. *)
structure SqliteBtreeCheck =
struct
  structure B = SqliteBtreeBalance

  fun runCheck (bt : B.btree_state, maxErrors : int, fullCheck : bool) : string list =
    let
      val p = #pager bt
      val limit = if maxErrors <= 0 then 2147483647 else maxErrors
      val errorsRev : string list ref = ref []
      val errCount : int ref = ref 0

      fun addErr (msg : string) : unit =
        if !errCount < limit then
          (errorsRev := msg :: !errorsRev;
           errCount := !errCount + 1)
        else ()

      fun hasRoom () : bool = !errCount < limit
    in
      B.withReadTx (p, fn () =>
        let
          val nPages = SqlitePager.pageCount p
        in
          if nPages = 0w0 then ["ok"]
          else
            let
              val pg1 = SqlitePager.getPage (p, 0w1)
              val hdrOpt =
                (SOME (SqliteFormat.decodeDbHeader pg1))
                handle SqliteFormat.FormatError m =>
                  (addErr ("Page 1: invalid database header: " ^ m); NONE)
            in
              case hdrOpt of
                NONE => List.rev (!errorsRev)
              | SOME hdr =>
                  let
                    val ps = #pageSize hdr
                    val u = B.usableSize hdr
                    val lbp = B.lockBytePage ps
                    val autoVac = B.isAutoVacuum hdr
                    val seenPages = ref (SqliteJournal.PageSet.empty)
                    val freePages = ref (SqliteJournal.PageSet.empty)

                    fun markSeen (pg : Word32.word) : unit =
                      seenPages := SqliteJournal.PageSet.add (!seenPages, pg)

                    fun isSeen (pg : Word32.word) : bool =
                      SqliteJournal.PageSet.member (!seenPages, pg)

                    fun isFree (pg : Word32.word) : bool =
                      SqliteJournal.PageSet.member (!freePages, pg)

                    fun inRange (pg : Word32.word) : bool =
                      pg >= 0w1 andalso Word32.<= (pg, nPages) andalso pg <> lbp

                    (* 1. Check in-header databaseSizePages if versionValidFor matches *)
                    val () =
                      if #versionValidFor hdr = #fileChangeCounter hdr
                         andalso #databaseSizePages hdr <> 0w0
                         andalso #databaseSizePages hdr <> nPages
                      then
                        addErr ("Page 1: databaseSizePages " ^
                          Word32.toString (#databaseSizePages hdr) ^
                          " <> actual pageCount " ^ Word32.toString nPages)
                      else ()

                    (* 2. Mark pointer-map pages if auto_vacuum *)
                    val () =
                      if autoVac then
                        let
                          val j = B.entriesPerPtrmap u
                          val step = Word32.fromInt (j + 1)
                          fun markPm (pm : Word32.word) : unit =
                            if Word32.> (pm, nPages) then ()
                            else
                              let
                                val effPm = if pm = lbp then Word32.+ (pm, 0w1) else pm
                              in
                                if Word32.<= (effPm, nPages) then markSeen effPm else ();
                                if Word32.< (Word32.- (0wxFFFFFFFF, pm), step) then ()
                                else markPm (Word32.+ (pm, step))
                              end
                        in
                          markPm 0w2
                        end
                      else ()

                    fun checkPtrmapEntry (pg : Word32.word, expType : int, expParent : Word32.word, ctx : string) : unit =
                      if not autoVac orelse pg <= 0w2 then ()
                      else
                        case B.readPtrmap (p, u, pg) of
                          NONE => addErr (ctx ^ ": missing pointer-map entry for page " ^ Word32.toString pg)
                        | SOME (pt, par) =>
                            if pt <> expType orelse par <> expParent then
                              addErr (ctx ^ ": pointer-map mismatch for page " ^ Word32.toString pg ^
                                " (got type=" ^ Int.toString pt ^ " parent=" ^ Word32.toString par ^
                                ", expected type=" ^ Int.toString expType ^ " parent=" ^ Word32.toString expParent ^ ")")
                            else ()

                    (* 3. Walk freelist *)
                    val maxLeaves = (u - 8) div 4
                    fun walkFreelist (trunk : Word32.word, counted : Word32.word) : Word32.word =
                      if not (hasRoom ()) orelse trunk = 0w0 then counted
                      else if not (inRange trunk) orelse trunk < 0w2 orelse (autoVac andalso B.isPtrmapPage (trunk, ps, u)) then
                        (addErr ("Freelist trunk page out of bounds: " ^ Word32.toString trunk); counted)
                      else if isFree trunk orelse isSeen trunk then
                        (addErr ("Freelist trunk cycle or duplicate page: " ^ Word32.toString trunk); counted)
                      else
                        let
                          val () = freePages := SqliteJournal.PageSet.add (!freePages, trunk)
                          val () = checkPtrmapEntry (trunk, B.ptrMapFree, 0w0, "Freelist trunk")
                          val tv = SqlitePager.getPage (p, trunk)
                          val nextTrunk = Binary.getU32BE (tv, 0)
                          val leafCountW = Binary.getU32BE (tv, 4)
                          val leafCount = Word32.toInt leafCountW handle Overflow => maxLeaves + 1
                        in
                          if leafCount < 0 orelse leafCount > maxLeaves then
                            (addErr ("Freelist trunk " ^ Word32.toString trunk ^ " invalid leafCount");
                             Word32.+ (counted, 0w1))
                          else
                            let
                              fun loopLeaves (i : int, c : Word32.word) : Word32.word =
                                if i >= leafCount orelse not (hasRoom ()) then c
                                else
                                  let
                                    val lp = Binary.getU32BE (tv, 8 + i * 4)
                                  in
                                    if not (inRange lp) orelse lp < 0w2 orelse (autoVac andalso B.isPtrmapPage (lp, ps, u)) then
                                      (addErr ("Freelist leaf page out of bounds: " ^ Word32.toString lp);
                                       loopLeaves (i + 1, c))
                                    else if isFree lp orelse isSeen lp then
                                      (addErr ("Freelist leaf duplicate page: " ^ Word32.toString lp);
                                       loopLeaves (i + 1, c))
                                    else
                                      (freePages := SqliteJournal.PageSet.add (!freePages, lp);
                                       checkPtrmapEntry (lp, B.ptrMapFree, 0w0, "Freelist leaf");
                                       loopLeaves (i + 1, Word32.+ (c, 0w1)))
                                  end
                              val afterLeaves = loopLeaves (0, Word32.+ (counted, 0w1))
                            in
                              walkFreelist (nextTrunk, afterLeaves)
                            end
                        end

                    val countedFree = walkFreelist (#firstFreelistTrunk hdr, 0w0)
                    val () =
                      if hasRoom () andalso countedFree <> #totalFreelistPages hdr then
                        addErr ("Freelist count mismatch: header=" ^
                          Word32.toString (#totalFreelistPages hdr) ^
                          " actual=" ^ Word32.toString countedFree)
                      else ()

                    fun checkOverflow (ownerPg : Word32.word, firstOv : Word32.word, plen : int, locLen : int) : Word8Vector.vector option =
                      let
                        val chunk = u - 4
                        val remTotal = plen - locLen
                        val maxPossible = IntInf.* (Word32.toLargeInt nPages, IntInf.fromInt chunk)
                      in
                        if remTotal < 0 orelse chunk <= 0 orelse IntInf.fromInt remTotal > maxPossible then
                          (addErr ("Page " ^ Word32.toString ownerPg ^ ": overflow payload exceeds database size"); NONE)
                        else
                      let
                        val expCount = (remTotal + chunk - 1) div chunk
                        val bufOpt = if fullCheck then SOME (ByteBuf.new (Int.min (plen, 65536))) else NONE
                        fun loop (pg : Word32.word, prevPgOpt : Word32.word option, rem : int, idx : int) : Word8Vector.vector option =
                          if not (hasRoom ()) then NONE
                          else if rem <= 0 then
                            if pg <> 0w0 then
                              (addErr ("Page " ^ Word32.toString ownerPg ^ ": extra overflow page " ^ Word32.toString pg); NONE)
                            else if idx <> expCount then
                              (addErr ("Page " ^ Word32.toString ownerPg ^ ": overflow count mismatch"); NONE)
                            else Option.map ByteBuf.toVector bufOpt
                          else if not (inRange pg) orelse pg < 0w2 orelse (autoVac andalso B.isPtrmapPage (pg, ps, u)) then
                            (addErr ("Page " ^ Word32.toString ownerPg ^ ": invalid overflow page " ^ Word32.toString pg); NONE)
                          else if isFree pg orelse isSeen pg then
                            (addErr ("Page " ^ Word32.toString ownerPg ^ ": overflow page " ^ Word32.toString pg ^ " shared or cyclic"); NONE)
                          else
                            let
                              val () = markSeen pg
                              val () =
                                case prevPgOpt of
                                  NONE => checkPtrmapEntry (pg, B.ptrMapOverflow1, ownerPg, "Overflow1")
                                | SOME prev => checkPtrmapEntry (pg, B.ptrMapOverflow2, prev, "Overflow2")
                              val ovVec = SqlitePager.getPage (p, pg)
                              val nx = Binary.getU32BE (ovVec, 0)
                              val takeN = Int.min (chunk, rem)
                              val () =
                                case bufOpt of
                                  SOME b =>
                                    ByteBuf.pushBytes (b, Word8VectorSlice.vector (Word8VectorSlice.slice (ovVec, 4, SOME takeN)))
                                | NONE => ()
                            in
                              loop (nx, SOME pg, rem - takeN, idx + 1)
                            end
                      in
                        loop (firstOv, NONE, remTotal, 0)
                      end
                      end

                    fun checkSubtree (pgno : Word32.word, expIsTable : bool, parentOpt : Word32.word option,
                                      minBound : Int64.int option, maxBound : Int64.int option,
                                      depth : int, leafDepthRef : int option ref) : unit =
                      if not (hasRoom ()) then ()
                      else if depth > 64 then
                        addErr ("Page " ^ Word32.toString pgno ^ ": B-tree depth exceeds maximum")
                      else if not (inRange pgno) then
                        addErr ("B-tree page out of range: " ^ Word32.toString pgno)
                      else if autoVac andalso B.isPtrmapPage (pgno, ps, u) then
                        addErr ("B-tree references pointer-map page " ^ Word32.toString pgno)
                      else if isFree pgno then
                        addErr ("B-tree page " ^ Word32.toString pgno ^ " is also on freelist")
                      else if isSeen pgno then
                        addErr ("B-tree page " ^ Word32.toString pgno ^ " referenced multiple times")
                      else
                        let
                          val () = markSeen pgno
                          val () =
                            case parentOpt of
                              NONE => checkPtrmapEntry (pgno, B.ptrMapRoot, 0w0, "Root")
                            | SOME par => checkPtrmapEntry (pgno, B.ptrMapBtree, par, "Btree child")
                          val pv = SqlitePager.getPage (p, pgno)
                          val hOff = B.hdrOffset pgno
                          val bhOpt =
                            (SOME (SqliteFormat.decodePageHeader (pv, hOff)))
                            handle SqliteFormat.FormatError m =>
                              (addErr ("Page " ^ Word32.toString pgno ^ ": invalid header: " ^ m); NONE)
                        in
                          case bhOpt of
                            NONE => ()
                          | SOME bh =>
                              let
                                val kind = #kind bh
                                val isTbl = B.isTableKind kind
                                val isInt = B.isInteriorKind kind
                                val hdrSz = B.headerSize kind
                                val ptrEnd = hOff + hdrSz + 2 * #cellCount bh
                                val cs = #cellContentStart bh
                              in
                                if isTbl <> expIsTable then
                                  addErr ("Page " ^ Word32.toString pgno ^ ": mismatched tree kind")
                                else if cs < ptrEnd orelse cs > u then
                                  addErr ("Page " ^ Word32.toString pgno ^ ": invalid cellContentStart " ^ Int.toString cs)
                                else
                                  let
                                    val () =
                                      if not isInt then
                                        case !leafDepthRef of
                                          NONE => leafDepthRef := SOME depth
                                        | SOME d =>
                                            if d <> depth then
                                              addErr ("Page " ^ Word32.toString pgno ^ ": uneven B-tree leaf depth")
                                            else ()
                                      else ()

                                    val intervals : (int * int) list ref = ref []
                                    val cellUsedBytes = ref 0
                                    val childrenRev : (Word32.word * Int64.int option * Int64.int option) list ref = ref []
                                    val prevRowidRef : Int64.int option ref = ref minBound

                                    fun checkCell i =
                                      if i >= #cellCount bh orelse not (hasRoom ()) then ()
                                      else
                                        let
                                          val ptr = B.getCellPointer (pv, hOff, hdrSz, i)
                                        in
                                          if ptr < cs orelse ptr >= u then
                                            addErr ("Page " ^ Word32.toString pgno ^ " cell " ^ Int.toString i ^
                                              ": pointer out of bounds")
                                          else
                                            let
                                              val cellOpt =
                                                (SOME (B.decodeMemCell (kind, u, pv, ptr)))
                                                handle B.BtreeError m =>
                                                  (addErr ("Page " ^ Word32.toString pgno ^ " cell " ^ Int.toString i ^
                                                    ": " ^ m); NONE)
                                            in
                                              case cellOpt of
                                                NONE => ()
                                              | SOME (mc, cLen) =>
                                                  (intervals := (ptr, ptr + cLen) :: !intervals;
                                                   cellUsedBytes := !cellUsedBytes + cLen;
                                                   (case mc of
                                                      B.LeafTableCell r =>
                                                        let
                                                          val rid = #rowid r
                                                          val () =
                                                            case !prevRowidRef of
                                                              NONE => ()
                                                            | SOME pr =>
                                                                if rid <= pr then
                                                                  addErr ("Page " ^ Word32.toString pgno ^
                                                                    ": out-of-order rowid")
                                                                else ()
                                                          val () =
                                                            case maxBound of
                                                              NONE => ()
                                                            | SOME mx =>
                                                                if rid > mx then
                                                                  addErr ("Page " ^ Word32.toString pgno ^
                                                                    ": rowid exceeds upper separator bound")
                                                                else ()
                                                          val () = prevRowidRef := SOME rid
                                                          val () =
                                                            if #overflow r <> 0w0 then
                                                              ignore (checkOverflow (pgno, #overflow r, #payloadLen r,
                                                                Word8Vector.length (#localBytes r)))
                                                            else ()
                                                        in
                                                          ()
                                                        end
                                                    | B.InteriorTableCell r =>
                                                        let
                                                          val rid = #rowid r
                                                          val () =
                                                            case !prevRowidRef of
                                                              NONE => ()
                                                            | SOME pr =>
                                                                if rid <= pr then
                                                                  addErr ("Page " ^ Word32.toString pgno ^
                                                                    ": out-of-order interior rowid")
                                                                else ()
                                                          val () =
                                                            case maxBound of
                                                              NONE => ()
                                                            | SOME mx =>
                                                                if rid > mx then
                                                                  addErr ("Page " ^ Word32.toString pgno ^
                                                                    ": interior rowid exceeds upper bound")
                                                                else ()
                                                          val () = childrenRev := (#leftChild r, !prevRowidRef, SOME rid) :: !childrenRev
                                                          val () = prevRowidRef := SOME rid
                                                        in
                                                          ()
                                                        end
                                                    | B.LeafIndexCell r =>
                                                        let
                                                          val ovPayloadOpt =
                                                            if #overflow r <> 0w0 then
                                                              checkOverflow (pgno, #overflow r, #payloadLen r,
                                                                Word8Vector.length (#localBytes r))
                                                            else SOME (#localBytes r)
                                                        in
                                                          if fullCheck andalso #payloadLen r > 0 then
                                                            case ovPayloadOpt of
                                                              NONE => ()
                                                            | SOME fullP =>
                                                                let
                                                                  val payload =
                                                                    if #overflow r <> 0w0 then
                                                                      Word8Vector.concat [#localBytes r, fullP]
                                                                    else fullP
                                                                in
                                                                  (ignore (SqliteFormat.decodeRecord (#textEncoding hdr, payload)))
                                                                  handle SqliteFormat.FormatError m =>
                                                                    addErr ("Page " ^ Word32.toString pgno ^
                                                                      " index record corrupt: " ^ m)
                                                                end
                                                          else ()
                                                        end
                                                    | B.InteriorIndexCell r =>
                                                        let
                                                          val () = childrenRev := (#leftChild r, NONE, NONE) :: !childrenRev
                                                          val ovPayloadOpt =
                                                            if #overflow r <> 0w0 then
                                                              checkOverflow (pgno, #overflow r, #payloadLen r,
                                                                Word8Vector.length (#localBytes r))
                                                            else SOME (#localBytes r)
                                                        in
                                                          if fullCheck andalso #payloadLen r > 0 then
                                                            case ovPayloadOpt of
                                                              NONE => ()
                                                            | SOME fullP =>
                                                                let
                                                                  val payload =
                                                                    if #overflow r <> 0w0 then
                                                                      Word8Vector.concat [#localBytes r, fullP]
                                                                    else fullP
                                                                in
                                                                  (ignore (SqliteFormat.decodeRecord (#textEncoding hdr, payload)))
                                                                  handle SqliteFormat.FormatError m =>
                                                                    addErr ("Page " ^ Word32.toString pgno ^
                                                                      " interior index record corrupt: " ^ m)
                                                                end
                                                          else ()
                                                        end);
                                                   checkCell (i + 1))
                                            end
                                        end

                                    val () = checkCell 0

                                    (* Check freeblocks *)
                                    val fbBytes = ref 0
                                    fun walkFb (fb : int, steps : int) : unit =
                                      if fb = 0 orelse not (hasRoom ()) then ()
                                      else if steps > u orelse fb < cs orelse fb + 4 > u then
                                        addErr ("Page " ^ Word32.toString pgno ^ ": invalid freeblock offset " ^ Int.toString fb)
                                      else
                                        let
                                          val nx = Binary.getU16BE (pv, fb)
                                          val sz = Binary.getU16BE (pv, fb + 2)
                                        in
                                          if sz < 4 orelse fb + sz > u then
                                            addErr ("Page " ^ Word32.toString pgno ^ ": invalid freeblock size")
                                          else if nx <> 0 andalso nx < fb + sz then
                                            addErr ("Page " ^ Word32.toString pgno ^ ": overlapping/unordered freeblock")
                                          else
                                            (intervals := (fb, fb + sz) :: !intervals;
                                             fbBytes := !fbBytes + sz;
                                             walkFb (nx, steps + 1))
                                        end
                                    val () = walkFb (#firstFreeblock bh, 0)

                                    (* Check non-overlap of cells + freeblocks *)
                                    val sortedIv = ListSort.sort (fn ((a1, _), (a2, _)) => Int.compare (a1, a2)) (!intervals)
                                    fun checkIv (ivs : (int * int) list) : unit =
                                      case ivs of
                                        (s1, e1) :: (s2, e2) :: rest =>
                                          if e1 > s2 then
                                            addErr ("Page " ^ Word32.toString pgno ^ ": overlapping cell/freeblock")
                                          else checkIv ((s2, e2) :: rest)
                                      | _ => ()
                                    val () = checkIv sortedIv

                                    (* Check space conservation *)
                                    val accounted = !cellUsedBytes + !fbBytes + #fragmentedFreeBytes bh
                                    val contentSpace = u - cs
                                    val () =
                                      if hasRoom () andalso accounted <> contentSpace then
                                        addErr ("Page " ^ Word32.toString pgno ^
                                          ": space accounting mismatch (" ^ Int.toString accounted ^
                                          " <> " ^ Int.toString contentSpace ^ ")")
                                      else ()

                                    (* Recurse into children *)
                                    val allChildren =
                                      case #rightMostChild bh of
                                        NONE => List.rev (!childrenRev)
                                      | SOME rmc =>
                                          let
                                            val rBoundMin = if isTbl then !prevRowidRef else NONE
                                            val rBoundMax = if isTbl then maxBound else NONE
                                          in
                                            List.rev ((rmc, rBoundMin, rBoundMax) :: !childrenRev)
                                          end
                                  in
                                    List.app (fn (ch, mn, mx) =>
                                      checkSubtree (ch, expIsTable, SOME pgno, mn, mx, depth + 1, leafDepthRef))
                                      allChildren
                                  end
                              end
                        end

                    (* 4. Check Page 1 B-tree if initialized *)
                    val () =
                      if Binary.getU8 (pg1, SqliteFormat.headerSize) <> 0 then
                        let
                          val ld = ref NONE
                        in
                          checkSubtree (0w1, true, NONE, NONE, NONE, 0, ld)
                        end
                      else markSeen 0w1

                    (* 4b. Check declared sqlite_schema roots first (handles child < root) *)
                    val () =
                      if hasRoom () andalso Binary.getU8 (pg1, SqliteFormat.headerSize) <> 0 then
                        let
                          val maxPgI64 = Int64.fromLarge (Word32.toLargeInt nPages)
                          val schemaRootsRev : Word32.word list ref = ref []
                          val () =
                            (SqliteBtreeVacuum.foldTreeEntries (p, u, 0w1, fn (_, payload) =>
                               let
                                 val vals = SqliteFormat.decodeRecord (#textEncoding hdr, payload)
                               in
                                 case vals of
                                   [_, _, _, SqliteValue.Int rPg, _] =>
                                     if rPg > (1 : Int64.int) andalso rPg <= maxPgI64 then
                                       schemaRootsRev := Word32.fromLargeInt (Int64.toLarge rPg) :: !schemaRootsRev
                                     else ()
                                 | _ => ()
                               end handle SqliteFormat.FormatError _ => ()))
                            handle B.BtreeError _ => ()
                                 | SqliteFormat.FormatError _ => ()
                        in
                          List.app (fn rp =>
                            if hasRoom () andalso inRange rp andalso not (isFree rp) andalso not (isSeen rp)
                               andalso not (autoVac andalso B.isPtrmapPage (rp, ps, u))
                            then
                              let
                                val pv = SqlitePager.getPage (p, rp)
                                val tag = Binary.getU8 (pv, 0)
                              in
                                if tag = 0x02 orelse tag = 0x05 orelse tag = 0x0A orelse tag = 0x0D then
                                  let
                                    val isTbl = tag = 0x05 orelse tag = 0x0D
                                    val ld = ref NONE
                                  in
                                    checkSubtree (rp, isTbl, NONE, NONE, NONE, 0, ld)
                                  end
                                else ()
                              end
                            else ()) (List.rev (!schemaRootsRev))
                        end
                      else ()

                    (* 5. Check all other root B-tree pages (preferring true roots over child pages) *)
                    val nonRootHints = ref SqliteJournal.PageSet.empty
                    val () =
                      if hasRoom () andalso Word32.>= (nPages, 0w2) then
                        let
                          fun scanHints (pg : Word32.word) : unit =
                            if Word32.> (pg, nPages) then ()
                            else
                              let
                                val () =
                                  if pg = lbp orelse isFree pg orelse isSeen pg
                                     orelse (autoVac andalso B.isPtrmapPage (pg, ps, u))
                                  then ()
                                  else
                                    (let
                                       val pv = SqlitePager.getPage (p, pg)
                                       val (bh, cells) = B.readPageCells (pv, 0, u)
                                       val () =
                                         List.app (fn c =>
                                           (case B.cellLeftChild c of
                                              SOME ch => nonRootHints := SqliteJournal.PageSet.add (!nonRootHints, ch)
                                            | NONE => ();
                                            let val ov = B.cellOverflow c
                                            in if ov <> 0w0 then nonRootHints := SqliteJournal.PageSet.add (!nonRootHints, ov)
                                               else ()
                                            end)) cells
                                     in
                                       case #rightMostChild bh of
                                         SOME rmc => nonRootHints := SqliteJournal.PageSet.add (!nonRootHints, rmc)
                                       | NONE => ()
                                     end handle B.BtreeError _ => () | SqliteFormat.FormatError _ => ())
                              in
                                if pg = nPages then ()
                                else scanHints (Word32.+ (pg, 0w1))
                              end
                        in
                          scanHints 0w2
                        end
                      else ()

                    fun scanOtherRoots (onlyNonHinted : bool) (pg : Word32.word) : unit =
                      if Word32.> (pg, nPages) orelse not (hasRoom ()) then ()
                      else
                        let
                          val skip =
                            pg = lbp orelse isFree pg orelse isSeen pg
                            orelse (autoVac andalso B.isPtrmapPage (pg, ps, u))
                            orelse (onlyNonHinted andalso SqliteJournal.PageSet.member (!nonRootHints, pg))
                            orelse (onlyNonHinted andalso autoVac andalso
                                    (case B.readPtrmap (p, u, pg) of
                                       SOME (pt, _) => pt <> B.ptrMapRoot
                                     | NONE => false))
                          val () =
                            if skip then ()
                            else
                              let
                                val pv = SqlitePager.getPage (p, pg)
                                val tag = Binary.getU8 (pv, 0)
                              in
                                if tag = 0x02 orelse tag = 0x05 orelse tag = 0x0A orelse tag = 0x0D then
                                  let
                                    val isTbl = tag = 0x05 orelse tag = 0x0D
                                    val ld = ref NONE
                                  in
                                    checkSubtree (pg, isTbl, NONE, NONE, NONE, 0, ld)
                                  end
                                else ()
                              end
                        in
                          if pg = nPages then ()
                          else scanOtherRoots onlyNonHinted (Word32.+ (pg, 0w1))
                        end

                    val () = if Word32.>= (nPages, 0w2) then scanOtherRoots true 0w2 else ()
                    val () = if Word32.>= (nPages, 0w2) then scanOtherRoots false 0w2 else ()

                    (* 6. Check for unreferenced pages *)
                    fun checkOrphans (pg : Word32.word) : unit =
                      if Word32.> (pg, nPages) orelse not (hasRoom ()) then ()
                      else
                        (if pg <> lbp andalso not (isSeen pg) andalso not (isFree pg) then
                           addErr ("Page " ^ Word32.toString pg ^ " is never used")
                         else ();
                         if pg = nPages then ()
                         else checkOrphans (Word32.+ (pg, 0w1)))
                    val () = checkOrphans 0w1
                  in
                    if !errCount = 0 then ["ok"]
                    else List.rev (!errorsRev)
                  end
            end
        end)
    end

  fun integrityCheck (bt : B.btree_state, maxErrors : int) : string list =
    runCheck (bt, maxErrors, true)

  fun quickCheck (bt : B.btree_state, maxErrors : int) : string list =
    runCheck (bt, maxErrors, false)
end
