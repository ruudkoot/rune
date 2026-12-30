(* file: lib/sqlite/sqlite_btree_balance.sml *)
(* Internal B-tree low-level storage, cell codecs, freeblock allocation,
   overflow chains, freelist management, pointer-map maintenance, and
   multi-sibling page balancing for SqliteBtree. *)
structure SqliteBtreeBalance =
struct
  datatype tree_kind =
      TableTree
    | IndexTree

  datatype auto_vacuum =
      VacuumNone
    | VacuumFull
    | VacuumIncremental

  datatype seek_result =
      Exact
    | Before
    | After
    | Empty

  type key_cmp = SqliteValue.value list * SqliteValue.value list -> order

  exception BtreeError of string

  type btree_state =
    {pager : SqlitePager.pager,
     version : Int64.int ref,
     pendingAutoVac : auto_vacuum option ref}

  datatype mem_cell =
      LeafTableCell of
        {rowid : Int64.int,
         payloadLen : int,
         localBytes : Word8Vector.vector,
         overflow : Word32.word}
    | InteriorTableCell of
        {leftChild : Word32.word,
         rowid : Int64.int}
    | LeafIndexCell of
        {payloadLen : int,
         localBytes : Word8Vector.vector,
         overflow : Word32.word}
    | InteriorIndexCell of
        {leftChild : Word32.word,
         payloadLen : int,
         localBytes : Word8Vector.vector,
         overflow : Word32.word}

  val ptrMapRoot : int = 1
  val ptrMapFree : int = 2
  val ptrMapOverflow1 : int = 3
  val ptrMapOverflow2 : int = 4
  val ptrMapBtree : int = 5

  fun bumpVersion (bt : btree_state) : unit =
    #version bt := !(#version bt) + (1 : Int64.int)

  fun usableSize (hdr : SqliteFormat.db_header) : int =
    #pageSize hdr - #reservedSpace hdr

  fun hdrOffset (pgno : Word32.word) : int =
    if pgno = 0w1 then SqliteFormat.headerSize else 0

  fun headerSize (kind : SqliteFormat.page_kind) : int =
    case kind of
      SqliteFormat.InteriorIndex => 12
    | SqliteFormat.InteriorTable => 12
    | SqliteFormat.LeafIndex => 8
    | SqliteFormat.LeafTable => 8

  fun isInteriorKind (kind : SqliteFormat.page_kind) : bool =
    case kind of
      SqliteFormat.InteriorIndex => true
    | SqliteFormat.InteriorTable => true
    | SqliteFormat.LeafIndex => false
    | SqliteFormat.LeafTable => false

  fun isTableKind (kind : SqliteFormat.page_kind) : bool =
    case kind of
      SqliteFormat.InteriorTable => true
    | SqliteFormat.LeafTable => true
    | SqliteFormat.InteriorIndex => false
    | SqliteFormat.LeafIndex => false

  fun maxLocal (kind : SqliteFormat.page_kind, u : int) : int =
    case kind of
      SqliteFormat.LeafTable => u - 35
    | SqliteFormat.LeafIndex => ((u - 12) * 64) div 255 - 23
    | SqliteFormat.InteriorIndex => ((u - 12) * 64) div 255 - 23
    | SqliteFormat.InteriorTable => 0

  fun minLocal (kind : SqliteFormat.page_kind, u : int) : int =
    case kind of
      SqliteFormat.InteriorTable => 0
    | _ => ((u - 12) * 32) div 255 - 23

  fun localPayloadSize (kind : SqliteFormat.page_kind, u : int, payloadLen : int) : int =
    let
      val mx = maxLocal (kind, u)
    in
      if payloadLen <= mx then payloadLen
      else
        let
          val mn = minLocal (kind, u)
          val k = mn + ((payloadLen - mn) mod (u - 4))
        in
          if k <= mx then k else mn
        end
    end

  fun lockBytePage (ps : int) : Word32.word =
    SqliteJournal.lockBytePage ps

  fun entriesPerPtrmap (u : int) : int =
    u div 5

  fun isAutoVacuum (hdr : SqliteFormat.db_header) : bool =
    #largestRootPage hdr <> 0w0

  fun ptrmapSlot (pgno : Word32.word, ps : int, u : int) : (Word32.word * int) option =
    if pgno <= 0w2 orelse pgno = lockBytePage ps then NONE
    else
      let
        val j = IntInf.fromInt (entriesPerPtrmap u)
        val step = j + 1
        val p = Word32.toLargeInt pgno
        val lbp = Word32.toLargeInt (lockBytePage ps)
        val k = (p - 2) div step
        val pm0 = k * step + 2
        val pm = if pm0 = lbp then pm0 + 1 else pm0
      in
        if pm = p then NONE
        else if p < pm then NONE
        else
          let
            val slot = IntInf.toInt (p - pm - 1)
          in
            if slot < 0 orelse slot >= entriesPerPtrmap u then NONE
            else SOME (Word32.fromLargeInt pm, slot)
          end
      end

  fun isPtrmapPage (pgno : Word32.word, ps : int, u : int) : bool =
    if pgno < 0w2 orelse pgno = lockBytePage ps then false
    else
      let
        val j = IntInf.fromInt (entriesPerPtrmap u)
        val step = j + 1
        val p = Word32.toLargeInt pgno
        val lbp = Word32.toLargeInt (lockBytePage ps)
        val k = (p - 2) div step
        val pm0 = k * step + 2
        val pm = if pm0 = lbp then pm0 + 1 else pm0
      in
        pm = p
      end

  fun wrapFormat (f : unit -> 'a) : 'a =
    f ()
    handle SqliteFormat.FormatError m => raise BtreeError m
         | SqlitePager.PagerError (SqliteVfs.IoCorrupt, m) => raise BtreeError m

  fun withReadTx (p : SqlitePager.pager, f : unit -> 'a) : 'a =
    if SqlitePagerInternal.inRead p orelse SqlitePagerInternal.inWrite p then f ()
    else
      (SqlitePager.beginRead p;
       let
         val res = f ()
       in
         SqlitePager.endRead p;
         res
       end
       handle ex => (SqlitePager.endRead p handle SqlitePager.PagerError _ => (); raise ex))

  fun withWriteTx (p : SqlitePager.pager, f : unit -> 'a) : 'a =
    if SqlitePagerInternal.inWrite p then f ()
    else
      (SqlitePager.beginWrite p;
       let
         val res = f ()
       in
         SqlitePager.commit p;
         res
       end
       handle ex => (SqlitePager.rollback p handle SqlitePager.PagerError _ => (); raise ex))

  fun withDbSize (hdr : SqliteFormat.db_header, nPages : Word32.word) : SqliteFormat.db_header =
    {pageSize = #pageSize hdr,
     writeVersion = #writeVersion hdr,
     readVersion = #readVersion hdr,
     reservedSpace = #reservedSpace hdr,
     maxEmbeddedPayloadFrac = #maxEmbeddedPayloadFrac hdr,
     minEmbeddedPayloadFrac = #minEmbeddedPayloadFrac hdr,
     leafPayloadFrac = #leafPayloadFrac hdr,
     fileChangeCounter = #fileChangeCounter hdr,
     databaseSizePages = nPages,
     firstFreelistTrunk = #firstFreelistTrunk hdr,
     totalFreelistPages = #totalFreelistPages hdr,
     schemaCookie = #schemaCookie hdr,
     schemaFormat = #schemaFormat hdr,
     defaultCacheSize = #defaultCacheSize hdr,
     largestRootPage = #largestRootPage hdr,
     textEncoding = #textEncoding hdr,
     userVersion = #userVersion hdr,
     incrementalVacuum = #incrementalVacuum hdr,
     applicationId = #applicationId hdr,
     versionValidFor = #versionValidFor hdr,
     sqliteVersionNumber = #sqliteVersionNumber hdr}

  fun withFreelist (hdr : SqliteFormat.db_header, trunk : Word32.word, total : Word32.word) : SqliteFormat.db_header =
    {pageSize = #pageSize hdr,
     writeVersion = #writeVersion hdr,
     readVersion = #readVersion hdr,
     reservedSpace = #reservedSpace hdr,
     maxEmbeddedPayloadFrac = #maxEmbeddedPayloadFrac hdr,
     minEmbeddedPayloadFrac = #minEmbeddedPayloadFrac hdr,
     leafPayloadFrac = #leafPayloadFrac hdr,
     fileChangeCounter = #fileChangeCounter hdr,
     databaseSizePages = #databaseSizePages hdr,
     firstFreelistTrunk = trunk,
     totalFreelistPages = total,
     schemaCookie = #schemaCookie hdr,
     schemaFormat = #schemaFormat hdr,
     defaultCacheSize = #defaultCacheSize hdr,
     largestRootPage = #largestRootPage hdr,
     textEncoding = #textEncoding hdr,
     userVersion = #userVersion hdr,
     incrementalVacuum = #incrementalVacuum hdr,
     applicationId = #applicationId hdr,
     versionValidFor = #versionValidFor hdr,
     sqliteVersionNumber = #sqliteVersionNumber hdr}

  fun withAutoVacFields (hdr : SqliteFormat.db_header, largestRoot : Word32.word, incrVac : Word32.word)
        : SqliteFormat.db_header =
    {pageSize = #pageSize hdr,
     writeVersion = #writeVersion hdr,
     readVersion = #readVersion hdr,
     reservedSpace = #reservedSpace hdr,
     maxEmbeddedPayloadFrac = #maxEmbeddedPayloadFrac hdr,
     minEmbeddedPayloadFrac = #minEmbeddedPayloadFrac hdr,
     leafPayloadFrac = #leafPayloadFrac hdr,
     fileChangeCounter = #fileChangeCounter hdr,
     databaseSizePages = #databaseSizePages hdr,
     firstFreelistTrunk = #firstFreelistTrunk hdr,
     totalFreelistPages = #totalFreelistPages hdr,
     schemaCookie = #schemaCookie hdr,
     schemaFormat = #schemaFormat hdr,
     defaultCacheSize = #defaultCacheSize hdr,
     largestRootPage = largestRoot,
     textEncoding = #textEncoding hdr,
     userVersion = #userVersion hdr,
     incrementalVacuum = incrVac,
     applicationId = #applicationId hdr,
     versionValidFor = #versionValidFor hdr,
     sqliteVersionNumber = #sqliteVersionNumber hdr}

  type hdr_state =
    {hdr : SqliteFormat.db_header ref,
     dirty : bool ref}

  fun loadHdrState (p : SqlitePager.pager) : hdr_state =
    {hdr = ref (wrapFormat (fn () => SqlitePager.dbHeader p)),
     dirty = ref false}

  fun flushHdrState (p : SqlitePager.pager, hs : hdr_state) : unit =
    let
      val nPages = SqlitePager.pageCount p
      val h0 = !(#hdr hs)
      val changedSize = #databaseSizePages h0 <> nPages
    in
      if !(#dirty hs) orelse changedSize then
        let
          val h1 = withDbSize (h0, nPages)
        in
          wrapFormat (fn () => SqlitePager.setDbHeader (p, h1));
          #hdr hs := h1;
          #dirty hs := false
        end
      else ()
    end

  fun makeEmptyPage (ps : int, u : int, hdrOff : int, prefixOpt : Word8Vector.vector option,
                     kind : SqliteFormat.page_kind, rmc : Word32.word option) : Word8Vector.vector =
    let
      val arr = Word8Array.array (ps, 0w0)
      val () =
        case prefixOpt of
          SOME pre =>
            let val n = Int.min (SqliteFormat.headerSize, Word8Vector.length pre)
            in Word8Array.copyVec {src = Word8VectorSlice.vector (Word8VectorSlice.slice (pre, 0, SOME n)),
                                   dst = arr, di = 0}
            end
        | NONE => ()
      val ph = SqliteFormat.encodePageHeader
        {kind = kind,
         firstFreeblock = 0,
         cellCount = 0,
         cellContentStart = u,
         fragmentedFreeBytes = 0,
         rightMostChild = rmc}
      val () = Word8Array.copyVec {src = ph, dst = arr, di = hdrOff}
    in
      Word8Array.vector arr
    end

  fun ensurePage1Initialized (p : SqlitePager.pager) : unit =
    let
      val ps = SqlitePager.pageSize p
    in
      if SqlitePager.pageCount p = 0w0 then
        let
          val pg = SqlitePager.allocatePage p
          val () = if pg = 0w1 then () else raise BtreeError "expected page 1 allocation"
          val hdr0 = SqliteFormat.defaultHeader {pageSize = ps, encoding = SqliteValue.Utf8}
          val hdr1 =
            if SqlitePager.journalMode p = SqlitePager.JournalWal then
              {pageSize = #pageSize hdr0,
               writeVersion = 2,
               readVersion = 2,
               reservedSpace = #reservedSpace hdr0,
               maxEmbeddedPayloadFrac = #maxEmbeddedPayloadFrac hdr0,
               minEmbeddedPayloadFrac = #minEmbeddedPayloadFrac hdr0,
               leafPayloadFrac = #leafPayloadFrac hdr0,
               fileChangeCounter = #fileChangeCounter hdr0,
               databaseSizePages = 0w1,
               firstFreelistTrunk = #firstFreelistTrunk hdr0,
               totalFreelistPages = #totalFreelistPages hdr0,
               schemaCookie = #schemaCookie hdr0,
               schemaFormat = #schemaFormat hdr0,
               defaultCacheSize = #defaultCacheSize hdr0,
               largestRootPage = #largestRootPage hdr0,
               textEncoding = #textEncoding hdr0,
               userVersion = #userVersion hdr0,
               incrementalVacuum = #incrementalVacuum hdr0,
               applicationId = #applicationId hdr0,
               versionValidFor = #fileChangeCounter hdr0,
               sqliteVersionNumber = #sqliteVersionNumber hdr0}
            else withDbSize (hdr0, 0w1)
          val hb = SqliteFormat.encodeDbHeader hdr1
          val u = usableSize hdr1
          val pg1 = makeEmptyPage (ps, u, SqliteFormat.headerSize, SOME hb, SqliteFormat.LeafTable, NONE)
        in
          SqlitePager.writePage (p, 0w1, pg1)
        end
      else
        let
          val pg1 = SqlitePager.getPage (p, 0w1)
          val hasMagic =
            Word8Vector.length pg1 >= 16 andalso
            Word8Vector.sub (pg1, 0) = Word8.fromInt (Char.ord #"S") andalso
            Word8Vector.sub (pg1, 15) = 0w0
        in
          if not hasMagic then
            let
              val hdr0 = SqliteFormat.defaultHeader {pageSize = ps, encoding = SqliteValue.Utf8}
              val hdr1 = withDbSize (hdr0, SqlitePager.pageCount p)
              val hb = SqliteFormat.encodeDbHeader hdr1
              val u = usableSize hdr1
              val newPg1 = makeEmptyPage (ps, u, SqliteFormat.headerSize, SOME hb, SqliteFormat.LeafTable, NONE)
            in
              SqlitePager.writePage (p, 0w1, newPg1)
            end
          else if Binary.getU8 (pg1, SqliteFormat.headerSize) = 0 then
            let
              val hdr = wrapFormat (fn () => SqliteFormat.decodeDbHeader pg1)
              val u = usableSize hdr
              val newPg1 = makeEmptyPage (ps, u, SqliteFormat.headerSize, SOME pg1, SqliteFormat.LeafTable, NONE)
            in
              SqlitePager.writePage (p, 0w1, newPg1)
            end
          else ()
        end
    end

  fun readPtrmap (p : SqlitePager.pager, u : int, pgno : Word32.word) : (int * Word32.word) option =
    case ptrmapSlot (pgno, SqlitePager.pageSize p, u) of
      NONE => NONE
    | SOME (pmPg, slot) =>
        if Word32.> (pmPg, SqlitePager.pageCount p) then NONE
        else
          let
            val pmPage = SqlitePager.getPage (p, pmPg)
            val off = slot * 5
          in
            SOME (Binary.getU8 (pmPage, off), Binary.getU32BE (pmPage, off + 1))
          end

  fun writePtrmap (p : SqlitePager.pager, hdr : SqliteFormat.db_header,
                   pgno : Word32.word, ptype : int, parent : Word32.word) : unit =
    if not (isAutoVacuum hdr) then ()
    else
      case ptrmapSlot (pgno, #pageSize hdr, usableSize hdr) of
        NONE => ()
      | SOME (pmPg, slot) =>
          let
            val curN = SqlitePager.pageCount p
            val () =
              if Word32.> (pmPg, curN) then
                let
                  fun growTo n =
                    if Word32.>= (SqlitePager.pageCount p, n) then ()
                    else (ignore (SqlitePager.allocatePage p); growTo n)
                in
                  growTo pmPg
                end
              else ()
            val pmPage = SqlitePager.getPage (p, pmPg)
            val arr = Word8Array.array (#pageSize hdr, 0w0)
            val () = Word8Array.copyVec {src = pmPage, dst = arr, di = 0}
            val off = slot * 5
            val () = Word8Array.update (arr, off, Word8.fromInt ptype)
            val () = Binary.setU32BE (arr, off + 1, parent)
          in
            SqlitePager.writePage (p, pmPg, Word8Array.vector arr)
          end

  fun allocRawPage (p : SqlitePager.pager, hdr : SqliteFormat.db_header) : Word32.word =
    let
      val ps = #pageSize hdr
      val u = usableSize hdr
      val autoVac = isAutoVacuum hdr
      fun nextNonPtrmap () =
        let
          val pg = SqlitePager.allocatePage p
        in
          if autoVac andalso isPtrmapPage (pg, ps, u) then
            nextNonPtrmap ()
          else pg
        end
    in
      nextNonPtrmap ()
    end

  fun allocPage (p : SqlitePager.pager, hs : hdr_state, ptype : int, parent : Word32.word) : Word32.word =
    let
      val hdr = !(#hdr hs)
      val trunkPg = #firstFreelistTrunk hdr
      val totalFree = #totalFreelistPages hdr
    in
      if totalFree > 0w0 andalso trunkPg <> 0w0 then
        let
          val nPages = SqlitePager.pageCount p
          val () =
            if Word32.> (trunkPg, nPages) orelse trunkPg < 0w2 then
              raise BtreeError "corrupt freelist trunk page number"
            else ()
          val tv = SqlitePager.getPage (p, trunkPg)
          val nextTrunk = Binary.getU32BE (tv, 0)
          val leafCountW = Binary.getU32BE (tv, 4)
          val maxLeaves = (usableSize hdr - 8) div 4
          val () =
            if Word32.> (leafCountW, Word32.fromInt maxLeaves) then
              raise BtreeError "corrupt freelist leaf count"
            else ()
          val leafCount = Word32.toInt leafCountW
        in
          if leafCount > 0 then
            let
              val slotOff = 8 + (leafCount - 1) * 4
              val leafPg = Binary.getU32BE (tv, slotOff)
              val () =
                if Word32.< (leafPg, 0w2) orelse Word32.> (leafPg, nPages) then
                  raise BtreeError "corrupt freelist leaf page number"
                else ()
              val arr = Word8Array.array (#pageSize hdr, 0w0)
              val () = Word8Array.copyVec {src = tv, dst = arr, di = 0}
              val () = Binary.setU32BE (arr, 4, Word32.fromInt (leafCount - 1))
              val () = Binary.setU32BE (arr, slotOff, 0w0)
              val () = SqlitePager.writePage (p, trunkPg, Word8Array.vector arr)
              val () = #hdr hs := withFreelist (hdr, trunkPg, Word32.- (totalFree, 0w1))
              val () = #dirty hs := true
              val () = writePtrmap (p, !(#hdr hs), leafPg, ptype, parent)
            in
              leafPg
            end
          else
            let
              val () = #hdr hs := withFreelist (hdr, nextTrunk, Word32.- (totalFree, 0w1))
              val () = #dirty hs := true
              val () = writePtrmap (p, !(#hdr hs), trunkPg, ptype, parent)
            in
              trunkPg
            end
        end
      else
        let
          val pg = allocRawPage (p, hdr)
          val () = #hdr hs := withDbSize (hdr, SqlitePager.pageCount p)
          val () = #dirty hs := true
          val () = writePtrmap (p, !(#hdr hs), pg, ptype, parent)
        in
          pg
        end
    end

  fun freePage (p : SqlitePager.pager, hs : hdr_state, pgno : Word32.word) : unit =
    let
      val hdr = !(#hdr hs)
      val ps = #pageSize hdr
      val u = usableSize hdr
    in
      if pgno < 0w2 orelse pgno = lockBytePage ps then
        raise BtreeError "cannot free reserved page"
      else if isAutoVacuum hdr andalso isPtrmapPage (pgno, ps, u) then
        raise BtreeError "cannot free pointer-map page"
      else
        let
          val () = writePtrmap (p, hdr, pgno, ptrMapFree, 0w0)
          val trunkPg = #firstFreelistTrunk hdr
          val totalFree = #totalFreelistPages hdr
          val maxLeaves = (u - 8) div 4
          val zeroArr = Word8Array.array (ps, 0w0)
        in
          if trunkPg = 0w0 then
            (SqlitePager.writePage (p, pgno, Word8Array.vector zeroArr);
             #hdr hs := withFreelist (hdr, pgno, Word32.+ (totalFree, 0w1));
             #dirty hs := true)
          else
            let
              val nPages = SqlitePager.pageCount p
              val () =
                if trunkPg < 0w2 orelse Word32.> (trunkPg, nPages) orelse trunkPg = lockBytePage ps then
                  raise BtreeError "corrupt freelist trunk page number"
                else ()
              val tv = SqlitePager.getPage (p, trunkPg)
              val leafCountW = Binary.getU32BE (tv, 4)
              val () =
                if Word32.> (leafCountW, Word32.fromInt maxLeaves) then
                  raise BtreeError "corrupt freelist leaf count"
                else ()
              val leafCount = Word32.toInt leafCountW
            in
              if leafCount < maxLeaves then
                let
                  val arr = Word8Array.array (ps, 0w0)
                  val () = Word8Array.copyVec {src = tv, dst = arr, di = 0}
                  val () = Binary.setU32BE (arr, 4, Word32.fromInt (leafCount + 1))
                  val () = Binary.setU32BE (arr, 8 + leafCount * 4, pgno)
                in
                  SqlitePager.writePage (p, trunkPg, Word8Array.vector arr);
                  SqlitePager.writePage (p, pgno, Word8Array.vector zeroArr);
                  #hdr hs := withFreelist (hdr, trunkPg, Word32.+ (totalFree, 0w1));
                  #dirty hs := true
                end
              else
                (Binary.setU32BE (zeroArr, 0, trunkPg);
                 Binary.setU32BE (zeroArr, 4, 0w0);
                 SqlitePager.writePage (p, pgno, Word8Array.vector zeroArr);
                 #hdr hs := withFreelist (hdr, pgno, Word32.+ (totalFree, 0w1));
                 #dirty hs := true)
            end
        end
    end

  fun removePageFromFreelist (p : SqlitePager.pager, hs : hdr_state, targetPg : Word32.word) : bool =
    let
      val hdr = !(#hdr hs)
      val ps = #pageSize hdr
      val u = usableSize hdr
      val maxLeaves = (u - 8) div 4
      val lbp = lockBytePage ps
      val nPages = SqlitePager.pageCount p
      val totalFree = #totalFreelistPages hdr
      fun decFree () =
        if totalFree = 0w0 then raise BtreeError "corrupt freelist total count"
        else Word32.- (totalFree, 0w1)
      fun walk (prevTrunkOpt : Word32.word option, curTrunk : Word32.word, steps : int) : bool =
        if curTrunk = 0w0 then false
        else if steps > Word32.toInt nPages + 1 then raise BtreeError "cycle in freelist"
        else if curTrunk < 0w2 orelse Word32.> (curTrunk, nPages) orelse curTrunk = lbp then
          raise BtreeError "corrupt freelist trunk page number"
        else
          let
            val tv = SqlitePager.getPage (p, curTrunk)
            val nextTrunk = Binary.getU32BE (tv, 0)
            val leafCountW = Binary.getU32BE (tv, 4)
            val () =
              if Word32.> (leafCountW, Word32.fromInt maxLeaves) then
                raise BtreeError "corrupt freelist leaf count"
              else ()
            val leafCount = Word32.toInt leafCountW
          in
            if curTrunk = targetPg then
              (if leafCount = 0 then
                 (case prevTrunkOpt of
                    NONE => #hdr hs := withFreelist (hdr, nextTrunk, decFree ())
                  | SOME prevPg =>
                      let
                        val pv = SqlitePager.getPage (p, prevPg)
                        val arr = Word8Array.array (ps, 0w0)
                      in
                        Word8Array.copyVec {src = pv, dst = arr, di = 0};
                        Binary.setU32BE (arr, 0, nextTrunk);
                        SqlitePager.writePage (p, prevPg, Word8Array.vector arr);
                        #hdr hs := withFreelist (hdr, #firstFreelistTrunk hdr, decFree ())
                      end;
                  #dirty hs := true;
                  true)
               else
                 let
                   val lastOff = 8 + (leafCount - 1) * 4
                   val newTrunk = Binary.getU32BE (tv, lastOff)
                   val () =
                     if newTrunk < 0w2 orelse Word32.> (newTrunk, nPages) orelse newTrunk = lbp then
                       raise BtreeError "corrupt freelist leaf page number"
                     else ()
                   val arr = Word8Array.array (ps, 0w0)
                   val () = Word8Array.copyVec {src = tv, dst = arr, di = 0}
                   val () = Binary.setU32BE (arr, 4, Word32.fromInt (leafCount - 1))
                   val () = Binary.setU32BE (arr, lastOff, 0w0)
                   val () = SqlitePager.writePage (p, newTrunk, Word8Array.vector arr)
                   val () =
                     case prevTrunkOpt of
                       NONE => #hdr hs := withFreelist (hdr, newTrunk, decFree ())
                     | SOME prevPg =>
                         let
                           val pv = SqlitePager.getPage (p, prevPg)
                           val parr = Word8Array.array (ps, 0w0)
                         in
                           Word8Array.copyVec {src = pv, dst = parr, di = 0};
                           Binary.setU32BE (parr, 0, newTrunk);
                           SqlitePager.writePage (p, prevPg, Word8Array.vector parr);
                           #hdr hs := withFreelist (hdr, #firstFreelistTrunk hdr, decFree ())
                         end
                   val () = #dirty hs := true
                 in
                   true
                 end)
            else
              let
                fun findLeaf i =
                  if i >= leafCount then NONE
                  else if Binary.getU32BE (tv, 8 + i * 4) = targetPg then SOME i
                  else findLeaf (i + 1)
              in
                case findLeaf 0 of
                  SOME i =>
                    let
                      val arr = Word8Array.array (ps, 0w0)
                      val () = Word8Array.copyVec {src = tv, dst = arr, di = 0}
                      val lastOff = 8 + (leafCount - 1) * 4
                      val lastLeaf = Binary.getU32BE (tv, lastOff)
                      val () =
                        if i < leafCount - 1 then Binary.setU32BE (arr, 8 + i * 4, lastLeaf)
                        else ()
                      val () = Binary.setU32BE (arr, lastOff, 0w0)
                      val () = Binary.setU32BE (arr, 4, Word32.fromInt (leafCount - 1))
                    in
                      SqlitePager.writePage (p, curTrunk, Word8Array.vector arr);
                      #hdr hs := withFreelist (hdr, #firstFreelistTrunk hdr, decFree ());
                      #dirty hs := true;
                      true
                    end
                | NONE => walk (SOME curTrunk, nextTrunk, steps + 1)
              end
          end
    in
      walk (NONE, #firstFreelistTrunk hdr, 0)
    end

  fun varintLen (w : Word64.word) : int =
    if Word64.>> (w, 0w56) <> (0w0 : Word64.word) then 9
    else if Word64.>> (w, 0w49) <> (0w0 : Word64.word) then 8
    else if Word64.>> (w, 0w42) <> (0w0 : Word64.word) then 7
    else if Word64.>> (w, 0w35) <> (0w0 : Word64.word) then 6
    else if Word64.>> (w, 0w28) <> (0w0 : Word64.word) then 5
    else if Word64.>> (w, 0w21) <> (0w0 : Word64.word) then 4
    else if Word64.>> (w, 0w14) <> (0w0 : Word64.word) then 3
    else if Word64.>> (w, 0w7) <> (0w0 : Word64.word) then 2
    else 1

  fun signedRowidLen (rowid : Int64.int) : int =
    varintLen (Word64.fromLargeInt (Int64.toLarge rowid))

  fun pushVarint (buf : ByteBuf.t, w : Word64.word) : unit =
    if Word64.>> (w, 0w56) <> (0w0 : Word64.word) then
      let
        fun pushHi shift =
          ByteBuf.pushByte (buf,
            Word8.fromInt (0x80 + Word64.toInt (Word64.andb (Word64.>> (w, shift), 0wx7F))))
      in
        pushHi 0w57; pushHi 0w50; pushHi 0w43; pushHi 0w36;
        pushHi 0w29; pushHi 0w22; pushHi 0w15; pushHi 0w8;
        ByteBuf.pushByte (buf, Word8.fromInt (Word64.toInt (Word64.andb (w, 0wxFF))))
      end
    else
      let
        val len = varintLen w
        fun loop k =
          if k = 0 then
            ByteBuf.pushByte (buf, Word8.fromInt (Word64.toInt (Word64.andb (w, 0wx7F))))
          else
            let
              val shift = Word.fromInt (k * 7)
              val b = Word8.fromInt (0x80 + Word64.toInt (Word64.andb (Word64.>> (w, shift), 0wx7F)))
            in
              ByteBuf.pushByte (buf, b);
              loop (k - 1)
            end
      in
        loop (len - 1)
      end

  fun pushSignedRowid (buf : ByteBuf.t, rowid : Int64.int) : unit =
    pushVarint (buf, Word64.fromLargeInt (Int64.toLarge rowid))

  fun encodeSignedRowid (rowid : Int64.int) : Word8Vector.vector =
    SqliteFormat.encodeVarint (Word64.fromLargeInt (Int64.toLarge rowid))

  fun decodeSignedRowid (v : Word8Vector.vector, off : int) : Int64.int * int =
    let
      val (w, nextOff) = wrapFormat (fn () => SqliteFormat.decodeVarint (v, off))
    in
      (Int64.fromLarge (Word64.toLargeIntX w), nextOff)
    end

  fun writeOverflowChain (p : SqlitePager.pager, hs : hdr_state, u : int,
                          ownerPgno : Word32.word, payload : Word8Vector.vector, startOff : int)
        : Word32.word =
    let
      val ps = #pageSize (!(#hdr hs))
      val total = Word8Vector.length payload
      val chunk = u - 4
      val rem = total - startOff
      val numPages = (rem + chunk - 1) div chunk
      fun allocAll (i : int, prevOpt : Word32.word option, acc : Word32.word list) : Word32.word list =
        if i >= numPages then List.rev acc
        else
          let
            val (ptype, par) =
              case prevOpt of
                NONE => (ptrMapOverflow1, ownerPgno)
              | SOME prev => (ptrMapOverflow2, prev)
            val pg = allocPage (p, hs, ptype, par)
          in
            allocAll (i + 1, SOME pg, pg :: acc)
          end
      val pgs = allocAll (0, NONE, [])
      fun writePages (list : Word32.word list, off : int) : unit =
        case list of
          [] => ()
        | pg :: rest =>
            let
              val nextPg = case rest of [] => 0w0 | nx :: _ => nx
              val takeN = Int.min (chunk, total - off)
              val arr = Word8Array.array (ps, 0w0)
              val () = Binary.setU32BE (arr, 0, nextPg)
              val slice = Word8VectorSlice.vector (Word8VectorSlice.slice (payload, off, SOME takeN))
              val () = Word8Array.copyVec {src = slice, dst = arr, di = 4}
              val () = SqlitePager.writePage (p, pg, Word8Array.vector arr)
            in
              writePages (rest, off + takeN)
            end
    in
      writePages (pgs, startOff);
      case pgs of
        [] => 0w0
      | firstPg :: _ => firstPg
    end

  fun readOverflowChain (p : SqlitePager.pager, u : int, firstOv : Word32.word,
                         totalPayloadLen : int, localBytes : Word8Vector.vector) : Word8Vector.vector =
    if firstOv = 0w0 then localBytes
    else
      let
        val nPages = SqlitePager.pageCount p
        val lbp = lockBytePage (SqlitePager.pageSize p)
        val chunk = u - 4
        val locLen = Word8Vector.length localBytes
        val remTotal = totalPayloadLen - locLen
        val () =
          if remTotal < 0 orelse chunk <= 0 then
            raise BtreeError "corrupt overflow payload length"
          else if IntInf.fromInt remTotal >
                  IntInf.* (Word32.toLargeInt nPages, IntInf.fromInt chunk)
          then
            raise BtreeError "overflow payload exceeds database size"
          else ()
        val buf = ByteBuf.new (Int.min (totalPayloadLen, 65536))
        val () = ByteBuf.pushBytes (buf, localBytes)
        fun loop (pg : Word32.word, rem : int, seen : SqliteJournal.PageSet.set) : Word8Vector.vector =
          if rem <= 0 then
            if pg <> 0w0 then raise BtreeError "extra overflow pages past payload length"
            else ByteBuf.toVector buf
          else if pg = 0w0 orelse Word32.> (pg, nPages) orelse pg < 0w2 orelse pg = lbp then
            raise BtreeError "corrupt overflow page pointer"
          else if SqliteJournal.PageSet.member (seen, pg) then
            raise BtreeError "cycle in overflow page chain"
          else
            let
              val ovPage = SqlitePager.getPage (p, pg)
              val nextPg = Binary.getU32BE (ovPage, 0)
              val takeN = Int.min (chunk, rem)
              val part = Word8VectorSlice.vector (Word8VectorSlice.slice (ovPage, 4, SOME takeN))
            in
              ByteBuf.pushBytes (buf, part);
              loop (nextPg, rem - takeN, SqliteJournal.PageSet.add (seen, pg))
            end
      in
        loop (firstOv, remTotal, SqliteJournal.PageSet.empty)
      end

  fun freeOverflowChain (p : SqlitePager.pager, hs : hdr_state, firstOv : Word32.word) : unit =
    let
      val nPages = SqlitePager.pageCount p
      val lbp = lockBytePage (SqlitePager.pageSize p)
      fun loop (pg : Word32.word, seen : SqliteJournal.PageSet.set) : unit =
        if pg = 0w0 then ()
        else if Word32.> (pg, nPages) orelse pg < 0w2 orelse pg = lbp then
          raise BtreeError "corrupt overflow page pointer during free"
        else if SqliteJournal.PageSet.member (seen, pg) then
          raise BtreeError "cycle in overflow page chain during free"
        else
          let
            val ovPage = SqlitePager.getPage (p, pg)
            val nextPg = Binary.getU32BE (ovPage, 0)
          in
            freePage (p, hs, pg);
            loop (nextPg, SqliteJournal.PageSet.add (seen, pg))
          end
    in
      loop (firstOv, SqliteJournal.PageSet.empty)
    end

  fun cellOverflow (c : mem_cell) : Word32.word =
    case c of
      LeafTableCell r => #overflow r
    | InteriorTableCell _ => 0w0
    | LeafIndexCell r => #overflow r
    | InteriorIndexCell r => #overflow r

  fun cellLeftChild (c : mem_cell) : Word32.word option =
    case c of
      LeafTableCell _ => NONE
    | InteriorTableCell r => SOME (#leftChild r)
    | LeafIndexCell _ => NONE
    | InteriorIndexCell r => SOME (#leftChild r)

  fun setCellLeftChild (c : mem_cell, ch : Word32.word) : mem_cell =
    case c of
      InteriorTableCell r => InteriorTableCell {leftChild = ch, rowid = #rowid r}
    | InteriorIndexCell r =>
        InteriorIndexCell
          {leftChild = ch, payloadLen = #payloadLen r, localBytes = #localBytes r, overflow = #overflow r}
    | _ => raise BtreeError "cannot set leftChild on leaf cell"

  fun cellByteSize (c : mem_cell) : int =
    case c of
      LeafTableCell r =>
        varintLen (Word64.fromInt (#payloadLen r))
        + signedRowidLen (#rowid r)
        + Word8Vector.length (#localBytes r)
        + (if #overflow r <> 0w0 then 4 else 0)
    | InteriorTableCell r =>
        4 + signedRowidLen (#rowid r)
    | LeafIndexCell r =>
        varintLen (Word64.fromInt (#payloadLen r))
        + Word8Vector.length (#localBytes r)
        + (if #overflow r <> 0w0 then 4 else 0)
    | InteriorIndexCell r =>
        4 + varintLen (Word64.fromInt (#payloadLen r))
        + Word8Vector.length (#localBytes r)
        + (if #overflow r <> 0w0 then 4 else 0)

  fun encodeMemCell (c : mem_cell) : Word8Vector.vector =
    let
      val buf = ByteBuf.new (cellByteSize c)
    in
      case c of
        LeafTableCell r =>
          (pushVarint (buf, Word64.fromInt (#payloadLen r));
           pushSignedRowid (buf, #rowid r);
           ByteBuf.pushBytes (buf, #localBytes r);
           if #overflow r <> 0w0 then ByteBuf.pushU32BE (buf, #overflow r) else ();
           ByteBuf.toVector buf)
      | InteriorTableCell r =>
          (ByteBuf.pushU32BE (buf, #leftChild r);
           pushSignedRowid (buf, #rowid r);
           ByteBuf.toVector buf)
      | LeafIndexCell r =>
          (pushVarint (buf, Word64.fromInt (#payloadLen r));
           ByteBuf.pushBytes (buf, #localBytes r);
           if #overflow r <> 0w0 then ByteBuf.pushU32BE (buf, #overflow r) else ();
           ByteBuf.toVector buf)
      | InteriorIndexCell r =>
          (ByteBuf.pushU32BE (buf, #leftChild r);
           pushVarint (buf, Word64.fromInt (#payloadLen r));
           ByteBuf.pushBytes (buf, #localBytes r);
           if #overflow r <> 0w0 then ByteBuf.pushU32BE (buf, #overflow r) else ();
           ByteBuf.toVector buf)
    end

  val maxPayloadLenW : Word64.word = 0w2147483647

  fun decodeCellRowid (kind : SqliteFormat.page_kind, u : int, page : Word8Vector.vector, off : int) : Int64.int =
    if off < 0 orelse off >= u orelse u > Word8Vector.length page then
      raise BtreeError "corrupt cell offset"
    else
      case kind of
        SqliteFormat.LeafTable =>
          let
            val (_, p1) = wrapFormat (fn () => SqliteFormat.decodeVarint (page, off))
            val () = if p1 >= u then raise BtreeError "truncated LeafTable cell" else ()
            val (rid, p2) = decodeSignedRowid (page, p1)
            val () = if p2 > u then raise BtreeError "truncated LeafTable rowid" else ()
          in
            rid
          end
      | SqliteFormat.InteriorTable =>
          let
            val () = if off > u - 5 then raise BtreeError "truncated InteriorTable cell" else ()
            val (rid, p1) = decodeSignedRowid (page, off + 4)
            val () = if p1 > u then raise BtreeError "truncated InteriorTable rowid" else ()
          in
            rid
          end
      | _ => raise BtreeError "index cell has no rowid"

  fun decodeMemCell (kind : SqliteFormat.page_kind, u : int, page : Word8Vector.vector, off : int) : mem_cell * int =
    let
      val () =
        if off < 0 orelse off >= u orelse u > Word8Vector.length page then
          raise BtreeError "corrupt cell offset"
        else ()
      fun checkPayloadLen (plenW : Word64.word) : int =
        if Word64.> (plenW, maxPayloadLenW) then
          raise BtreeError "payload length exceeds maximum"
        else
          Word64.toInt plenW handle Overflow => raise BtreeError "payload length overflow"
      fun sliceLocal (locOff : int, locLen : int) : Word8Vector.vector =
        if locOff < 0 orelse locLen < 0 orelse locOff > u orelse locLen > u - locOff then
          raise BtreeError "corrupt cell local payload bounds"
        else
          Word8VectorSlice.vector (Word8VectorSlice.slice (page, locOff, SOME locLen))
    in
      case kind of
        SqliteFormat.LeafTable =>
          let
            val (plenW, p1) = wrapFormat (fn () => SqliteFormat.decodeVarint (page, off))
            val plen = checkPayloadLen plenW
            val () = if p1 >= u then raise BtreeError "truncated LeafTable cell" else ()
            val (rid, p2) = decodeSignedRowid (page, p1)
            val locLen = localPayloadSize (kind, u, plen)
            val hasOv = plen > locLen
            val ovLen = if hasOv then 4 else 0
            val () =
              if p2 > u orelse locLen > u - p2 orelse ovLen > u - p2 - locLen then
                raise BtreeError "truncated LeafTable cell"
              else ()
            val loc = sliceLocal (p2, locLen)
            val ov = if hasOv then Binary.getU32BE (page, p2 + locLen) else 0w0
          in
            (LeafTableCell {rowid = rid, payloadLen = plen, localBytes = loc, overflow = ov},
             (p2 - off) + locLen + ovLen)
          end
      | SqliteFormat.InteriorTable =>
          let
            val () = if off > u - 5 then raise BtreeError "truncated InteriorTable cell" else ()
            val lc = Binary.getU32BE (page, off)
            val (rid, p1) = decodeSignedRowid (page, off + 4)
            val () = if p1 > u then raise BtreeError "truncated InteriorTable cell" else ()
          in
            (InteriorTableCell {leftChild = lc, rowid = rid}, p1 - off)
          end
      | SqliteFormat.LeafIndex =>
          let
            val (plenW, p1) = wrapFormat (fn () => SqliteFormat.decodeVarint (page, off))
            val plen = checkPayloadLen plenW
            val locLen = localPayloadSize (kind, u, plen)
            val hasOv = plen > locLen
            val ovLen = if hasOv then 4 else 0
            val () =
              if p1 > u orelse locLen > u - p1 orelse ovLen > u - p1 - locLen then
                raise BtreeError "truncated LeafIndex cell"
              else ()
            val loc = sliceLocal (p1, locLen)
            val ov = if hasOv then Binary.getU32BE (page, p1 + locLen) else 0w0
          in
            (LeafIndexCell {payloadLen = plen, localBytes = loc, overflow = ov},
             (p1 - off) + locLen + ovLen)
          end
      | SqliteFormat.InteriorIndex =>
          let
            val () = if off > u - 5 then raise BtreeError "truncated InteriorIndex cell" else ()
            val lc = Binary.getU32BE (page, off)
            val (plenW, p1) = wrapFormat (fn () => SqliteFormat.decodeVarint (page, off + 4))
            val plen = checkPayloadLen plenW
            val locLen = localPayloadSize (kind, u, plen)
            val hasOv = plen > locLen
            val ovLen = if hasOv then 4 else 0
            val () =
              if p1 > u orelse locLen > u - p1 orelse ovLen > u - p1 - locLen then
                raise BtreeError "truncated InteriorIndex cell"
              else ()
            val loc = sliceLocal (p1, locLen)
            val ov = if hasOv then Binary.getU32BE (page, p1 + locLen) else 0w0
          in
            (InteriorIndexCell {leftChild = lc, payloadLen = plen, localBytes = loc, overflow = ov},
             (p1 - off) + locLen + ovLen)
          end
    end

  fun validateCellArray (page : Word8Vector.vector, hdrOff : int, u : int, bh : SqliteFormat.btree_page_header) : unit =
    let
      val hdrSz = headerSize (#kind bh)
      val n = #cellCount bh
      val ptrEnd = hdrOff + hdrSz + n * 2
    in
      if u > Word8Vector.length page orelse hdrOff < 0 orelse ptrEnd > u then
        raise BtreeError "corrupt B-tree page cell count exceeds usable space"
      else ()
    end

  fun getCellPointer (page : Word8Vector.vector, hdrOff : int, hdrSz : int, idx : int) : int =
    let
      val avail = Word8Vector.length page - hdrOff - hdrSz
    in
      if idx < 0 orelse hdrOff < 0 orelse hdrSz < 0 orelse avail < 2 orelse idx >= avail div 2 then
        raise BtreeError "cell pointer index out of bounds"
      else Binary.getU16BE (page, hdrOff + hdrSz + idx * 2)
    end

  fun readPageCells (page : Word8Vector.vector, hdrOff : int, u : int)
        : SqliteFormat.btree_page_header * mem_cell list =
    let
      val bh = wrapFormat (fn () => SqliteFormat.decodePageHeader (page, hdrOff))
      val () = validateCellArray (page, hdrOff, u, bh)
      val hdrSz = headerSize (#kind bh)
      val n = #cellCount bh
      fun loop (i : int, acc : mem_cell list) : mem_cell list =
        if i >= n then List.rev acc
        else
          let
            val off = getCellPointer (page, hdrOff, hdrSz, i)
            val (c, _) = decodeMemCell (#kind bh, u, page, off)
          in
            loop (i + 1, c :: acc)
          end
    in
      (bh, loop (0, []))
    end

  fun buildFreshPage (ps : int, u : int, hdrOff : int, prefixOpt : Word8Vector.vector option,
                      kind : SqliteFormat.page_kind, rmc : Word32.word option,
                      cells : mem_cell list) : Word8Vector.vector =
    let
      val arr = Word8Array.array (ps, 0w0)
      val () =
        case prefixOpt of
          SOME pre =>
            let val n = Int.min (SqliteFormat.headerSize, Word8Vector.length pre)
            in Word8Array.copyVec {src = Word8VectorSlice.vector (Word8VectorSlice.slice (pre, 0, SOME n)),
                                   dst = arr, di = 0}
            end
        | NONE => ()
      val hdrSz = headerSize kind
      val n = List.length cells
      val ptrBase = hdrOff + hdrSz
      val ptrEnd = ptrBase + 2 * n
      fun writeCells (cs : mem_cell list, idx : int, contentPos : int) : int =
        case cs of
          [] => contentPos
        | c :: rest =>
            let
              val bs = encodeMemCell c
              val clen = Word8Vector.length bs
              val nextPos = contentPos - clen
              val () =
                if nextPos < ptrEnd then raise BtreeError "page capacity exceeded during pack"
                else ()
            in
              Word8Array.copyVec {src = bs, dst = arr, di = nextPos};
              Binary.setU16BE (arr, ptrBase + 2 * idx, nextPos);
              writeCells (rest, idx + 1, nextPos)
            end
      val finalStart = writeCells (cells, 0, u)
      val ph = SqliteFormat.encodePageHeader
        {kind = kind,
         firstFreeblock = 0,
         cellCount = n,
         cellContentStart = finalStart,
         fragmentedFreeBytes = 0,
         rightMostChild = rmc}
      val () = Word8Array.copyVec {src = ph, dst = arr, di = hdrOff}
    in
      Word8Array.vector arr
    end

  fun sumFreeblocks (page : Word8Vector.vector, firstFb : int, u : int) : int =
    let
      fun loop (fb : int, acc : int, steps : int) : int =
        if fb = 0 then acc
        else if steps > u orelse fb + 4 > u then raise BtreeError "corrupt freeblock list"
        else
          let
            val nextFb = Binary.getU16BE (page, fb)
            val fbSz = Binary.getU16BE (page, fb + 2)
          in
            if fbSz < 4 orelse fb + fbSz > u then raise BtreeError "corrupt freeblock size"
            else if nextFb <> 0 andalso nextFb <= fb + fbSz then raise BtreeError "unordered freeblock list"
            else loop (nextFb, acc + fbSz, steps + 1)
          end
    in
      loop (firstFb, 0, 0)
    end

  fun totalFreeBytes (page : Word8Vector.vector, hdrOff : int, u : int) : int =
    let
      val bh = wrapFormat (fn () => SqliteFormat.decodePageHeader (page, hdrOff))
      val hdrSz = headerSize (#kind bh)
      val ptrEnd = hdrOff + hdrSz + 2 * #cellCount bh
      val gap = #cellContentStart bh - ptrEnd
      val fbSum = sumFreeblocks (page, #firstFreeblock bh, u)
    in
      gap + fbSum + #fragmentedFreeBytes bh
    end

  fun defragmentPage (page : Word8Vector.vector, hdrOff : int, u : int) : Word8Vector.vector =
    let
      val ps = Word8Vector.length page
      val (bh, cells) = readPageCells (page, hdrOff, u)
      val prefixOpt = if hdrOff > 0 then SOME page else NONE
    in
      buildFreshPage (ps, u, hdrOff, prefixOpt, #kind bh, #rightMostChild bh, cells)
    end

  fun tryInsertCellOnPage (page : Word8Vector.vector, hdrOff : int, u : int, idx : int,
                           cellBytes : Word8Vector.vector) : Word8Vector.vector option =
    let
      val ps = Word8Vector.length page
      val bh = wrapFormat (fn () => SqliteFormat.decodePageHeader (page, hdrOff))
      val hdrSz = headerSize (#kind bh)
      val n = #cellCount bh
      val cLen = Word8Vector.length cellBytes
      val freeBytes = totalFreeBytes (page, hdrOff, u)
    in
      if freeBytes < cLen + 2 then NONE
      else
        let
          val ptrBase = hdrOff + hdrSz
          val newPtrEnd = ptrBase + 2 * (n + 1)
          val gap = #cellContentStart bh - ptrBase - 2 * n
          fun allocFromGap (curPage : Word8Vector.vector, curBh : SqliteFormat.btree_page_header) : Word8Vector.vector =
            let
              val arr = Word8Array.array (ps, 0w0)
              val () = Word8Array.copyVec {src = curPage, dst = arr, di = 0}
              val newOff = #cellContentStart curBh - cLen
              val () = Word8Array.copyVec {src = cellBytes, dst = arr, di = newOff}
              fun shiftRight i =
                if i <= idx then ()
                else
                  (Binary.setU16BE (arr, ptrBase + 2 * i, Binary.getU16BE (curPage, ptrBase + 2 * (i - 1)));
                   shiftRight (i - 1))
              val () = shiftRight n
              val () = Binary.setU16BE (arr, ptrBase + 2 * idx, newOff)
              val newPh = SqliteFormat.encodePageHeader
                {kind = #kind curBh,
                 firstFreeblock = #firstFreeblock curBh,
                 cellCount = n + 1,
                 cellContentStart = newOff,
                 fragmentedFreeBytes = #fragmentedFreeBytes curBh,
                 rightMostChild = #rightMostChild curBh}
              val () = Word8Array.copyVec {src = newPh, dst = arr, di = hdrOff}
            in
              Word8Array.vector arr
            end
          fun tryFreeblock (prevFb : int, fb : int, steps : int) : (int * int * int) option =
            if fb = 0 then NONE
            else if steps > u orelse fb < #cellContentStart bh orelse fb + 4 > u then
              raise BtreeError "corrupt freeblock list"
            else
              let
                val nextFb = Binary.getU16BE (page, fb)
                val fbSz = Binary.getU16BE (page, fb + 2)
              in
                if fbSz < 4 orelse fb + fbSz > u then
                  raise BtreeError "corrupt freeblock size"
                else if nextFb <> 0 andalso nextFb <= fb + fbSz then
                  raise BtreeError "unordered freeblock list"
                else if fbSz >= cLen then SOME (prevFb, fb, nextFb)
                else tryFreeblock (fb, nextFb, steps + 1)
              end
        in
          if gap >= cLen + 2 then
            SOME (allocFromGap (page, bh))
          else if gap >= 2 then
            case tryFreeblock (0, #firstFreeblock bh, 0) of
              SOME (prevFb, fb, nextFb) =>
                let
                  val fbSz = Binary.getU16BE (page, fb + 2)
                  val rem = fbSz - cLen
                in
                  if rem >= 4 then
                    let
                      val arr = Word8Array.array (ps, 0w0)
                      val () = Word8Array.copyVec {src = page, dst = arr, di = 0}
                      val newOff = fb + rem
                      val () = Binary.setU16BE (arr, fb + 2, rem)
                      val () = Word8Array.copyVec {src = cellBytes, dst = arr, di = newOff}
                      fun shiftRight i =
                        if i <= idx then ()
                        else
                          (Binary.setU16BE (arr, ptrBase + 2 * i, Binary.getU16BE (page, ptrBase + 2 * (i - 1)));
                           shiftRight (i - 1))
                      val () = shiftRight n
                      val () = Binary.setU16BE (arr, ptrBase + 2 * idx, newOff)
                      val newPh = SqliteFormat.encodePageHeader
                        {kind = #kind bh,
                         firstFreeblock = #firstFreeblock bh,
                         cellCount = n + 1,
                         cellContentStart = #cellContentStart bh,
                         fragmentedFreeBytes = #fragmentedFreeBytes bh,
                         rightMostChild = #rightMostChild bh}
                      val () = Word8Array.copyVec {src = newPh, dst = arr, di = hdrOff}
                    in
                      SOME (Word8Array.vector arr)
                    end
                  else if #fragmentedFreeBytes bh + rem <= 60 then
                    let
                      val arr = Word8Array.array (ps, 0w0)
                      val () = Word8Array.copyVec {src = page, dst = arr, di = 0}
                      val newFirstFb =
                        if prevFb = 0 then nextFb
                        else (Binary.setU16BE (arr, prevFb, nextFb); #firstFreeblock bh)
                      val () = Word8Array.copyVec {src = cellBytes, dst = arr, di = fb}
                      fun clearRem r =
                        if r >= fbSz then ()
                        else (Word8Array.update (arr, fb + r, 0w0); clearRem (r + 1))
                      val () = clearRem cLen
                      fun shiftRight i =
                        if i <= idx then ()
                        else
                          (Binary.setU16BE (arr, ptrBase + 2 * i, Binary.getU16BE (page, ptrBase + 2 * (i - 1)));
                           shiftRight (i - 1))
                      val () = shiftRight n
                      val () = Binary.setU16BE (arr, ptrBase + 2 * idx, fb)
                      val newPh = SqliteFormat.encodePageHeader
                        {kind = #kind bh,
                         firstFreeblock = newFirstFb,
                         cellCount = n + 1,
                         cellContentStart = #cellContentStart bh,
                         fragmentedFreeBytes = #fragmentedFreeBytes bh + rem,
                         rightMostChild = #rightMostChild bh}
                      val () = Word8Array.copyVec {src = newPh, dst = arr, di = hdrOff}
                    in
                      SOME (Word8Array.vector arr)
                    end
                  else
                    let
                      val defrag = defragmentPage (page, hdrOff, u)
                      val bh2 = wrapFormat (fn () => SqliteFormat.decodePageHeader (defrag, hdrOff))
                    in
                      if #cellContentStart bh2 - newPtrEnd >= cLen then SOME (allocFromGap (defrag, bh2))
                      else NONE
                    end
                end
            | NONE =>
                let
                  val defrag = defragmentPage (page, hdrOff, u)
                  val bh2 = wrapFormat (fn () => SqliteFormat.decodePageHeader (defrag, hdrOff))
                in
                  if #cellContentStart bh2 - newPtrEnd >= cLen then SOME (allocFromGap (defrag, bh2))
                  else NONE
                end
          else
            let
              val defrag = defragmentPage (page, hdrOff, u)
              val bh2 = wrapFormat (fn () => SqliteFormat.decodePageHeader (defrag, hdrOff))
            in
              if #cellContentStart bh2 - newPtrEnd >= cLen then SOME (allocFromGap (defrag, bh2))
              else NONE
            end
        end
    end

  fun deleteCellOnPage (page : Word8Vector.vector, hdrOff : int, u : int, idx : int) : Word8Vector.vector =
    let
      val ps = Word8Vector.length page
      val bh = wrapFormat (fn () => SqliteFormat.decodePageHeader (page, hdrOff))
      val () = validateCellArray (page, hdrOff, u, bh)
      val hdrSz = headerSize (#kind bh)
      val n = #cellCount bh
      val () = if idx < 0 orelse idx >= n then raise BtreeError "deleteCellOnPage index out of bounds" else ()
      val ptrBase = hdrOff + hdrSz
      val cellOff = getCellPointer (page, hdrOff, hdrSz, idx)
      val (_, cLen) = decodeMemCell (#kind bh, u, page, cellOff)
      val arr = Word8Array.array (ps, 0w0)
      val () = Word8Array.copyVec {src = page, dst = arr, di = 0}
      fun shiftLeft i =
        if i >= n - 1 then ()
        else
          (Binary.setU16BE (arr, ptrBase + 2 * i, Binary.getU16BE (page, ptrBase + 2 * (i + 1)));
           shiftLeft (i + 1))
      val () = shiftLeft idx
      val () = Binary.setU16BE (arr, ptrBase + 2 * (n - 1), 0)
      fun zeroRange (p : int, stop : int) =
        if p >= stop then ()
        else (Word8Array.update (arr, p, 0w0); zeroRange (p + 1, stop))
      val () = zeroRange (cellOff, cellOff + cLen)

      val firstFb = #firstFreeblock bh
      val contentStart = #cellContentStart bh
      val frag = #fragmentedFreeBytes bh

      fun readArrU16 off =
        Word8.toInt (Word8Array.sub (arr, off)) * 256 + Word8.toInt (Word8Array.sub (arr, off + 1))

      fun absorbLeading (cs : int, ffb : int, steps : int) : int * int =
        if ffb <> 0 andalso ffb = cs then
          if steps > u orelse ffb + 4 > u then raise BtreeError "corrupt freeblock list"
          else
            let
              val nx = readArrU16 ffb
              val sz = readArrU16 (ffb + 2)
            in
              if sz < 4 orelse ffb + sz > u then raise BtreeError "corrupt freeblock size"
              else
                (zeroRange (ffb, ffb + 4);
                 absorbLeading (cs + sz, nx, steps + 1))
            end
        else (cs, ffb)

      val (newStart, newFirstFb, newFrag) =
        if cellOff = contentStart then
          let val (cs, ffb) = absorbLeading (contentStart + cLen, firstFb, 0)
          in (cs, ffb, frag)
          end
        else
          let
            fun findSurround (prev : int, cur : int, steps : int) : int * int =
              if cur = 0 orelse cur > cellOff then (prev, cur)
              else if steps > u orelse cur < contentStart orelse cur + 4 > u then
                raise BtreeError "corrupt freeblock list"
              else
                let
                  val nx = readArrU16 cur
                  val sz = readArrU16 (cur + 2)
                in
                  if sz < 4 orelse cur + sz > u then raise BtreeError "corrupt freeblock size"
                  else if nx <> 0 andalso nx <= cur + sz then raise BtreeError "unordered freeblock list"
                  else findSurround (cur, nx, steps + 1)
                end
            val (prevFb, nextFb) = findSurround (0, firstFb, 0)
            val adjPrev = prevFb <> 0 andalso prevFb + readArrU16 (prevFb + 2) = cellOff
            val adjNext = nextFb <> 0 andalso cellOff + cLen = nextFb
          in
            if adjPrev andalso adjNext then
              let
                val pSz = readArrU16 (prevFb + 2)
                val nNext = readArrU16 nextFb
                val nSz = readArrU16 (nextFb + 2)
              in
                Binary.setU16BE (arr, prevFb, nNext);
                Binary.setU16BE (arr, prevFb + 2, pSz + cLen + nSz);
                zeroRange (nextFb, nextFb + 4);
                (contentStart, firstFb, frag)
              end
            else if adjPrev then
              let
                val pSz = readArrU16 (prevFb + 2)
              in
                Binary.setU16BE (arr, prevFb + 2, pSz + cLen);
                (contentStart, firstFb, frag)
              end
            else if adjNext then
              let
                val nNext = readArrU16 nextFb
                val nSz = readArrU16 (nextFb + 2)
              in
                zeroRange (nextFb, nextFb + 4);
                Binary.setU16BE (arr, cellOff, nNext);
                Binary.setU16BE (arr, cellOff + 2, cLen + nSz);
                if prevFb = 0 then (contentStart, cellOff, frag)
                else (Binary.setU16BE (arr, prevFb, cellOff); (contentStart, firstFb, frag))
              end
            else if cLen >= 4 then
              (Binary.setU16BE (arr, cellOff, nextFb);
               Binary.setU16BE (arr, cellOff + 2, cLen);
               if prevFb = 0 then (contentStart, cellOff, frag)
               else (Binary.setU16BE (arr, prevFb, cellOff); (contentStart, firstFb, frag)))
            else
              (contentStart, firstFb, frag + cLen)
          end

      val (finalStart, finalFb) = absorbLeading (newStart, newFirstFb, 0)
      val ph = SqliteFormat.encodePageHeader
        {kind = #kind bh,
         firstFreeblock = finalFb,
         cellCount = n - 1,
         cellContentStart = finalStart,
         fragmentedFreeBytes = newFrag,
         rightMostChild = #rightMostChild bh}
      val () = Word8Array.copyVec {src = ph, dst = arr, di = hdrOff}
      val outVec = Word8Array.vector arr
    in
      if newFrag > 60 then defragmentPage (outVec, hdrOff, u)
      else outVec
    end

  fun updatePtrmapForNewPage (p : SqlitePager.pager, hdr : SqliteFormat.db_header,
                              pgno : Word32.word, kind : SqliteFormat.page_kind,
                              rmc : Word32.word option, cells : mem_cell list,
                              parentOpt : Word32.word option) : unit =
    if not (isAutoVacuum hdr) then ()
    else
      let
        val () =
          case parentOpt of
            NONE => writePtrmap (p, hdr, pgno, ptrMapRoot, 0w0)
          | SOME par => writePtrmap (p, hdr, pgno, ptrMapBtree, par)
        val () =
          List.app (fn c =>
            let
              val () =
                case cellLeftChild c of
                  SOME ch => writePtrmap (p, hdr, ch, ptrMapBtree, pgno)
                | NONE => ()
              val ov = cellOverflow c
            in
              if ov <> 0w0 then writePtrmap (p, hdr, ov, ptrMapOverflow1, pgno) else ()
            end) cells
        val () =
          case rmc of
            SOME ch => writePtrmap (p, hdr, ch, ptrMapBtree, pgno)
          | NONE => ()
      in
        ()
      end

  fun tableMaxRowid (p : SqlitePager.pager, u : int, pgno : Word32.word) : Int64.int =
    let
      val nPages = SqlitePager.pageCount p
      val lbp = lockBytePage (SqlitePager.pageSize p)
      fun walk (cur : Word32.word, seen : SqliteJournal.PageSet.set, depth : int) : Int64.int =
        if depth > 64 orelse SqliteJournal.PageSet.member (seen, cur) then
          raise BtreeError "cycle or excessive depth in TableTree"
        else if cur = 0w0 orelse Word32.> (cur, nPages) orelse cur = lbp then
          raise BtreeError "corrupt child page pointer in TableTree"
        else
          let
            val page = SqlitePager.getPage (p, cur)
            val bh = wrapFormat (fn () => SqliteFormat.decodePageHeader (page, hdrOffset cur))
            val () = validateCellArray (page, hdrOffset cur, u, bh)
            val hdrSz = headerSize (#kind bh)
            val n = #cellCount bh
          in
            case (#kind bh, #rightMostChild bh) of
              (SqliteFormat.InteriorTable, SOME rmc) =>
                walk (rmc, SqliteJournal.PageSet.add (seen, cur), depth + 1)
            | (SqliteFormat.LeafTable, _) =>
                if n <= 0 then raise BtreeError "empty LeafTable in interior child"
                else
                  let
                    val off = getCellPointer (page, hdrOffset cur, hdrSz, n - 1)
                  in
                    decodeCellRowid (SqliteFormat.LeafTable, u, page, off)
                  end
            | _ => raise BtreeError "unexpected page kind in TableTree"
          end
    in
      walk (pgno, SqliteJournal.PageSet.empty, 0)
    end

  type packed_page =
    {cells : mem_cell list,
     rmc : Word32.word option,
     divToParent : mem_cell option}

  fun packLeafTableCells (pageCap : int, cells : mem_cell list) : packed_page list =
    case cells of
      [] => [{cells = [], rmc = NONE, divToParent = NONE}]
    | _ =>
        let
          fun splitGreedy (rem : mem_cell list, cur : mem_cell list, curBytes : int,
                           groups : mem_cell list list) : mem_cell list list =
            case rem of
              [] => List.rev (List.rev cur :: groups)
            | c :: rest =>
                let
                  val need = 2 + cellByteSize c
                in
                  if curBytes + need <= pageCap orelse null cur then
                    splitGreedy (rest, c :: cur, curBytes + need, groups)
                  else
                    splitGreedy (rest, [c], need, List.rev cur :: groups)
                end
          val rawGroups = splitGreedy (cells, [], 0, [])
          fun groupBytes g = List.foldl (fn (c, a) => a + 2 + cellByteSize c) 0 g
          fun rebalanceLast (gs : mem_cell list list) : mem_cell list list =
            case List.rev gs of
              lastG :: prevG :: restRev =>
                let
                  val lBytes = groupBytes lastG
                  val pBytes = groupBytes prevG
                in
                  if lBytes < pageCap div 3 andalso List.length prevG >= 2 then
                    let
                      val prevRev = List.rev prevG
                      fun steal (pRev, lCur, lB, pB) =
                        case pRev of
                          x :: xs =>
                            if not (null xs) andalso lB + 2 + cellByteSize x <= pageCap
                               andalso lB + 2 + cellByteSize x < pB - 2 - cellByteSize x + 32
                            then steal (xs, x :: lCur, lB + 2 + cellByteSize x, pB - 2 - cellByteSize x)
                            else (List.rev pRev, lCur)
                        | [] => ([], lCur)
                      val (newPrev, newLast) = steal (prevRev, lastG, lBytes, pBytes)
                    in
                      List.rev (newLast :: newPrev :: restRev)
                    end
                  else gs
                end
            | _ => gs
          val groups = rebalanceLast rawGroups
          val totalG = List.length groups
          fun toPacked (gs : mem_cell list list, i : int) : packed_page list =
            case gs of
              [] => []
            | g :: rest =>
                let
                  val divOpt =
                    if i >= totalG - 1 then NONE
                    else
                      case List.rev g of
                        LeafTableCell r :: _ => SOME (InteriorTableCell {leftChild = 0w0, rowid = #rowid r})
                      | _ => raise BtreeError "empty leaf table group"
                in
                  {cells = g, rmc = NONE, divToParent = divOpt} :: toPacked (rest, i + 1)
                end
        in
          toPacked (groups, 0)
        end

  fun packInteriorTableCells (pageCap : int, cells : mem_cell list, finalRmc : Word32.word) : packed_page list =
    case cells of
      [] => [{cells = [], rmc = SOME finalRmc, divToParent = NONE}]
    | _ =>
        let
          fun split (rem : mem_cell list, cur : mem_cell list, curBytes : int,
                     acc : packed_page list) : packed_page list =
            case rem of
              [] =>
                List.rev ({cells = List.rev cur, rmc = SOME finalRmc, divToParent = NONE} :: acc)
            | c :: rest =>
                let
                  val need = 2 + cellByteSize c
                in
                  if curBytes + need <= pageCap orelse null cur then
                    split (rest, c :: cur, curBytes + need, acc)
                  else
                    case c of
                      InteriorTableCell r =>
                        let
                          val pg : packed_page =
                            {cells = List.rev cur,
                             rmc = SOME (#leftChild r),
                             divToParent = SOME (InteriorTableCell {leftChild = 0w0, rowid = #rowid r})}
                        in
                          split (rest, [], 0, pg :: acc)
                        end
                    | _ => raise BtreeError "expected InteriorTableCell"
                end
          val raw = split (cells, [], 0, [])
          fun rebalanceTail (ps : packed_page list) : packed_page list =
            case List.rev ps of
              lastP :: prevP :: restRev =>
                if null (#cells lastP) andalso List.length (#cells prevP) >= 2 then
                  (case (List.rev (#cells prevP), #divToParent prevP, #rmc prevP) of
                     (InteriorTableCell lastOfPrev :: prevMidRev, SOME (InteriorTableCell oldDiv), SOME prevRmc) =>
                       let
                         val pushedDown = InteriorTableCell {leftChild = prevRmc, rowid = #rowid oldDiv}
                         val newDivPrev = InteriorTableCell {leftChild = 0w0, rowid = #rowid lastOfPrev}
                         val newPrevCells = List.rev prevMidRev
                       in
                         if 2 + cellByteSize pushedDown <= pageCap then
                           List.rev
                             ({cells = [pushedDown], rmc = #rmc lastP, divToParent = NONE}
                              :: {cells = newPrevCells, rmc = SOME (#leftChild lastOfPrev), divToParent = SOME newDivPrev}
                              :: restRev)
                         else ps
                       end
                   | _ => ps)
                else ps
            | _ => ps
        in
          rebalanceTail raw
        end

  fun toLeafIndexCell (c : mem_cell) : mem_cell =
    case c of
      LeafIndexCell _ => c
    | InteriorIndexCell r =>
        LeafIndexCell {payloadLen = #payloadLen r, localBytes = #localBytes r, overflow = #overflow r}
    | _ => raise BtreeError "expected index cell"

  fun toInteriorIndexCell (c : mem_cell, leftCh : Word32.word) : mem_cell =
    case c of
      LeafIndexCell r =>
        InteriorIndexCell
          {leftChild = leftCh, payloadLen = #payloadLen r, localBytes = #localBytes r, overflow = #overflow r}
    | InteriorIndexCell r =>
        InteriorIndexCell
          {leftChild = leftCh, payloadLen = #payloadLen r, localBytes = #localBytes r, overflow = #overflow r}
    | _ => raise BtreeError "expected index cell"

  fun packIndexCells (isInt : bool, pageCap : int, cells : mem_cell list,
                      finalRmcOpt : Word32.word option) : packed_page list =
    case cells of
      [] => [{cells = [], rmc = finalRmcOpt, divToParent = NONE}]
    | _ =>
        let
          fun split (rem : mem_cell list, cur : mem_cell list, curBytes : int,
                     acc : packed_page list) : packed_page list =
            case rem of
              [] =>
                List.rev ({cells = List.rev cur, rmc = finalRmcOpt, divToParent = NONE} :: acc)
            | c :: rest =>
                let
                  val need = 2 + cellByteSize c
                in
                  if curBytes + need <= pageCap orelse null cur then
                    split (rest, c :: cur, curBytes + need, acc)
                  else
                    let
                      val rmcThis =
                        if isInt then cellLeftChild c
                        else NONE
                      val divCell = toInteriorIndexCell (c, 0w0)
                      val pg : packed_page =
                        {cells = List.rev cur, rmc = rmcThis, divToParent = SOME divCell}
                    in
                      split (rest, [], 0, pg :: acc)
                    end
                end
          val raw = split (cells, [], 0, [])
          fun pageBytes (cs : mem_cell list) : int =
            List.foldl (fn (c, a) => a + 2 + cellByteSize c) 0 cs
          fun rebalanceTail (ps : packed_page list) : packed_page list =
            case List.rev ps of
              lastP :: prevP :: restRev =>
                if null (#cells lastP) andalso List.length (#cells prevP) >= 2 then
                  (case (List.rev (#cells prevP), #divToParent prevP) of
                     (lastOfPrev :: prevMidRev, SOME oldDiv) =>
                       let
                         val pushedDown =
                           if isInt then
                             toInteriorIndexCell (oldDiv,
                               case #rmc prevP of SOME ch => ch | NONE => raise BtreeError "missing rmc")
                           else toLeafIndexCell oldDiv
                         val newRmcPrev = if isInt then cellLeftChild lastOfPrev else NONE
                         val newDivPrev = toInteriorIndexCell (lastOfPrev, 0w0)
                         val newPrevCells = List.rev prevMidRev
                         val newLastCells = [pushedDown]
                       in
                         if pageBytes newLastCells <= pageCap then
                           List.rev
                             ({cells = newLastCells, rmc = #rmc lastP, divToParent = NONE}
                              :: {cells = newPrevCells, rmc = newRmcPrev, divToParent = SOME newDivPrev}
                              :: restRev)
                         else ps
                       end
                   | _ => ps)
                else ps
            | _ => ps
        in
          rebalanceTail raw
        end

  fun getChildPgno (page : Word8Vector.vector, hdrOff : int, hdrSz : int,
                    bh : SqliteFormat.btree_page_header, idx : int) : Word32.word =
    if idx < #cellCount bh then
      let
        val off = getCellPointer (page, hdrOff, hdrSz, idx)
      in
        if off < 0 orelse off > Word8Vector.length page - 4 then
          raise BtreeError "corrupt interior cell child pointer"
        else Binary.getU32BE (page, off)
      end
    else
      case #rightMostChild bh of
        SOME rmc => rmc
      | NONE => raise BtreeError "missing rightMostChild on interior page"

  fun replaceDividerChild (c : mem_cell, ch : Word32.word) : mem_cell =
    setCellLeftChild (c, ch)

  fun balanceRoot (p : SqlitePager.pager, hs : hdr_state, root : Word32.word,
                   kind : SqliteFormat.page_kind, cells : mem_cell list,
                   rmc : Word32.word option) : unit =
    let
      val hdr = !(#hdr hs)
      val ps = #pageSize hdr
      val u = usableSize hdr
      val intKind =
        case kind of
          SqliteFormat.LeafTable => SqliteFormat.InteriorTable
        | SqliteFormat.InteriorTable => SqliteFormat.InteriorTable
        | SqliteFormat.LeafIndex => SqliteFormat.InteriorIndex
        | SqliteFormat.InteriorIndex => SqliteFormat.InteriorIndex
      val totalNeed = List.foldl (fn (c, a) => a + 2 + cellByteSize c) 0 cells
      val childCap = u - headerSize kind
      val childPg = allocPage (p, hs, ptrMapBtree, root)
      val rootPre = if root = 0w1 then SOME (SqlitePager.getPage (p, 0w1)) else NONE
      val rootVec = makeEmptyPage (ps, u, hdrOffset root, rootPre, intKind, SOME childPg)
      val () = SqlitePager.writePage (p, root, rootVec)
      val () =
        if isAutoVacuum (!(#hdr hs)) andalso root <> 0w1 then
          writePtrmap (p, !(#hdr hs), root, ptrMapRoot, 0w0)
        else ()
    in
      if totalNeed <= childCap then
        let
          val childVec = buildFreshPage (ps, u, 0, NONE, kind, rmc, cells)
        in
          SqlitePager.writePage (p, childPg, childVec);
          updatePtrmapForNewPage (p, !(#hdr hs), childPg, kind, rmc, cells, SOME root)
        end
      else
        (SqlitePager.writePage (p, childPg, makeEmptyPage (ps, u, 0, NONE, kind, rmc));
         balanceNonRoot (p, hs, [(root, 0)], childPg, kind, cells, rmc))
    end

  and balanceShallower (p : SqlitePager.pager, hs : hdr_state, root : Word32.word) : unit =
    let
      val hdr = !(#hdr hs)
      val ps = #pageSize hdr
      val u = usableSize hdr
      val hOff = hdrOffset root
      val rootPage = SqlitePager.getPage (p, root)
      val bh = wrapFormat (fn () => SqliteFormat.decodePageHeader (rootPage, hOff))
    in
      if isInteriorKind (#kind bh) andalso #cellCount bh = 0 then
        case #rightMostChild bh of
          NONE => ()
        | SOME childPg =>
            let
              val childPage = SqlitePager.getPage (p, childPg)
              val (cbh, ccells) = readPageCells (childPage, 0, u)
              val totalNeed = List.foldl (fn (c, a) => a + 2 + cellByteSize c) 0 ccells
              val rootCap = u - hOff - headerSize (#kind cbh)
            in
              if totalNeed <= rootCap then
                let
                  val prefixOpt = if hOff > 0 then SOME rootPage else NONE
                  val newRoot = buildFreshPage (ps, u, hOff, prefixOpt, #kind cbh, #rightMostChild cbh, ccells)
                in
                  SqlitePager.writePage (p, root, newRoot);
                  updatePtrmapForNewPage (p, !(#hdr hs), root, #kind cbh, #rightMostChild cbh, ccells, NONE);
                  freePage (p, hs, childPg);
                  if isInteriorKind (#kind cbh) andalso #cellCount cbh = 0 then
                    balanceShallower (p, hs, root)
                  else ()
                end
              else ()
            end
      else ()
    end

  and balanceNonRoot (p : SqlitePager.pager, hs : hdr_state,
                      ancestors : (Word32.word * int) list,
                      targetPg : Word32.word, targetKind : SqliteFormat.page_kind,
                      targetCells : mem_cell list, targetRmc : Word32.word option) : unit =
    case ancestors of
      [] => balanceRoot (p, hs, targetPg, targetKind, targetCells, targetRmc)
    | (parentPg, childIdx) :: restAncestors =>
        let
          val hdr = !(#hdr hs)
          val ps = #pageSize hdr
          val u = usableSize hdr
          val parHdrOff = hdrOffset parentPg
          val parPage = SqlitePager.getPage (p, parentPg)
          val (parBh, parCells) = readPageCells (parPage, parHdrOff, u)
          val parN = #cellCount parBh
          val parRmc =
            case #rightMostChild parBh of
              SOME r => r
            | NONE => raise BtreeError "parent missing rightMostChild"

          val (startIdx, endIdx) =
            if parN = 0 then (0, 0)
            else if parN = 1 then (0, 1)
            else if childIdx = 0 then (0, 2)
            else if childIdx = parN then (parN - 2, parN)
            else (childIdx - 1, childIdx + 1)

          val parCellsArr = Array.fromList parCells
          fun sibPgno i =
            if i < parN then
              case cellLeftChild (Array.sub (parCellsArr, i)) of
                SOME ch => ch
              | NONE => raise BtreeError "parent cell missing child"
            else parRmc

          fun collectSiblings i =
            if i > endIdx then []
            else sibPgno i :: collectSiblings (i + 1)

          val oldSibPgnos = collectSiblings startIdx
          val isTbl = isTableKind targetKind
          val isInt = isInteriorKind targetKind

          fun gatherStream (i : int, accRev : mem_cell list, lastRmc : Word32.word option)
                : mem_cell list * Word32.word option =
            if i > endIdx then (List.rev accRev, lastRmc)
            else
              let
                val pg = sibPgno i
                val (cellsHere, rmcHere) =
                  if i = childIdx then (targetCells, targetRmc)
                  else
                    let
                      val sp = SqlitePager.getPage (p, pg)
                      val (sbh, scells) = readPageCells (sp, 0, u)
                    in
                      (scells, #rightMostChild sbh)
                    end
                val nextAccRev = List.revAppend (cellsHere, accRev)
              in
                if i = endIdx then (List.rev nextAccRev, rmcHere)
                else
                  let
                    val divCell = Array.sub (parCellsArr, i)
                  in
                    if isInt then
                      let
                        val rmcW = case rmcHere of SOME r => r | NONE => raise BtreeError "missing sibling rmc"
                        val combinedDiv = setCellLeftChild (divCell, rmcW)
                      in
                        gatherStream (i + 1, combinedDiv :: nextAccRev, NONE)
                      end
                    else if isTbl then
                      gatherStream (i + 1, nextAccRev, NONE)
                    else
                      gatherStream (i + 1, toLeafIndexCell divCell :: nextAccRev, NONE)
                  end
              end

          val (allCells, finalRmcOpt) = gatherStream (startIdx, [], NONE)
          val pageCap = u - headerSize targetKind

          val packed =
            if isTbl then
              if isInt then
                packInteriorTableCells (pageCap, allCells,
                  case finalRmcOpt of SOME r => r | NONE => raise BtreeError "missing final rmc")
              else
                packLeafTableCells (pageCap, allCells)
            else
              packIndexCells (isInt, pageCap, allCells, finalRmcOpt)

          val oldK = List.length oldSibPgnos
          val newM = List.length packed

          fun assignPages (oldRem : Word32.word list, count : int, acc : Word32.word list)
                : Word32.word list * Word32.word list =
            if count <= 0 then (List.rev acc, oldRem)
            else
              case oldRem of
                pg :: rest => assignPages (rest, count - 1, pg :: acc)
              | [] =>
                  let val np = allocPage (p, hs, ptrMapBtree, parentPg)
                  in assignPages ([], count - 1, np :: acc)
                  end

          val (newSibPgnos, unusedOldPgnos) = assignPages (oldSibPgnos, newM, [])
          val () = List.app (fn pg => freePage (p, hs, pg)) unusedOldPgnos

          val newSibArr = Array.fromList newSibPgnos
          val () =
            ListPair.app (fn (pg, pk : packed_page) =>
              let
                val pv = buildFreshPage (ps, u, 0, NONE, targetKind, #rmc pk, #cells pk)
              in
                SqlitePager.writePage (p, pg, pv);
                updatePtrmapForNewPage (p, !(#hdr hs), pg, targetKind, #rmc pk, #cells pk, SOME parentPg)
              end) (newSibPgnos, packed)

          val newDivs =
            let
              fun mkDivs (pks : packed_page list, i : int) : mem_cell list =
                case pks of
                  [] => []
                | pk :: rest =>
                    case #divToParent pk of
                      NONE => mkDivs (rest, i + 1)
                    | SOME dc =>
                        replaceDividerChild (dc, Array.sub (newSibArr, i)) :: mkDivs (rest, i + 1)
            in
              mkDivs (packed, 0)
            end

          val lastNewPg = Array.sub (newSibArr, newM - 1)
          fun prefixPar i = if i >= startIdx then [] else Array.sub (parCellsArr, i) :: prefixPar (i + 1)
          val preCells = prefixPar 0
          val (postCells, newParRmc) =
            if endIdx = parN then ([], lastNewPg)
            else
              let
                val updatedPostHead = replaceDividerChild (Array.sub (parCellsArr, endIdx), lastNewPg)
                fun restPost i = if i >= parN then [] else Array.sub (parCellsArr, i) :: restPost (i + 1)
              in
                (updatedPostHead :: restPost (endIdx + 1), parRmc)
              end

          val updatedParCells = preCells @ newDivs @ postCells
          val parCap = u - parHdrOff - headerSize (#kind parBh)
          val parNeed = List.foldl (fn (c, a) => a + 2 + cellByteSize c) 0 updatedParCells
          val () =
            if isAutoVacuum (!(#hdr hs)) then
              List.app (fn dc =>
                let val ov = cellOverflow dc
                in if ov <> 0w0 then writePtrmap (p, !(#hdr hs), ov, ptrMapOverflow1, parentPg) else ()
                end) newDivs
            else ()
        in
          if parNeed <= parCap then
            let
              val prefixOpt = if parHdrOff > 0 then SOME parPage else NONE
              val newParVec = buildFreshPage (ps, u, parHdrOff, prefixOpt, #kind parBh, SOME newParRmc, updatedParCells)
              val () = SqlitePager.writePage (p, parentPg, newParVec)
              val parFree = parCap - parNeed
            in
              if null restAncestors then
                if null updatedParCells then balanceShallower (p, hs, parentPg) else ()
              else if null updatedParCells orelse (oldK > 1 andalso parFree > (2 * parCap) div 3) then
                balanceNonRoot (p, hs, restAncestors, parentPg, #kind parBh, updatedParCells, SOME newParRmc)
              else ()
            end
          else
            balanceNonRoot (p, hs, restAncestors, parentPg, #kind parBh, updatedParCells, SOME newParRmc)
        end

  fun insertCellAt (p : SqlitePager.pager, hs : hdr_state,
                    stack : (Word32.word * int) list,
                    newCell : mem_cell) : unit =
    case stack of
      [] => raise BtreeError "empty stack on insert"
    | (leafPg, insertIdx) :: ancestors =>
        let
          val hdr = !(#hdr hs)
          val u = usableSize hdr
          val hOff = hdrOffset leafPg
          val page = SqlitePager.getPage (p, leafPg)
          val bh = wrapFormat (fn () => SqliteFormat.decodePageHeader (page, hOff))
          val newBytes = encodeMemCell newCell
        in
          case tryInsertCellOnPage (page, hOff, u, insertIdx, newBytes) of
            SOME newPage =>
              SqlitePager.writePage (p, leafPg, newPage)
          | NONE =>
              let
                val (_, oldCells) = readPageCells (page, hOff, u)
                val arr = Array.fromList oldCells
                val n = Array.length arr
                fun splice i =
                  if i = insertIdx then
                    newCell :: (if i < n then restFrom i else [])
                  else if i < n then
                    Array.sub (arr, i) :: splice (i + 1)
                  else []
                and restFrom i =
                  if i >= n then [] else Array.sub (arr, i) :: restFrom (i + 1)
                val allCells = splice 0
              in
                balanceNonRoot (p, hs, ancestors, leafPg, #kind bh, allCells, #rightMostChild bh)
              end
        end

  fun maybeRebalanceAfterDelete (p : SqlitePager.pager, hs : hdr_state,
                                 ancestors : (Word32.word * int) list,
                                 pgno : Word32.word) : unit =
    let
      val hdr = !(#hdr hs)
      val u = usableSize hdr
      val hOff = hdrOffset pgno
      val page = SqlitePager.getPage (p, pgno)
      val (bh, cells) = readPageCells (page, hOff, u)
    in
      case ancestors of
        [] =>
          if isInteriorKind (#kind bh) andalso #cellCount bh = 0 then
            balanceShallower (p, hs, pgno)
          else ()
      | _ =>
          let
            val cap = u - headerSize (#kind bh)
            val freeB = totalFreeBytes (page, hOff, u)
          in
            if #cellCount bh = 0 orelse freeB > (2 * cap) div 3 then
              balanceNonRoot (p, hs, ancestors, pgno, #kind bh, cells, #rightMostChild bh)
            else ()
          end
    end

  fun initTableRoot (p : SqlitePager.pager, hs : hdr_state, kind : tree_kind) : Word32.word =
    let
      val hdr0 = !(#hdr hs)
      val ps = #pageSize hdr0
      val u = usableSize hdr0
      val pageKind =
        case kind of
          TableTree => SqliteFormat.LeafTable
        | IndexTree => SqliteFormat.LeafIndex
      val rootPg =
        if isAutoVacuum hdr0 then
          let
            val cand0 = Word32.+ (#largestRootPage hdr0, 0w1)
            fun nextValidRoot (pg : Word32.word) : Word32.word =
              if pg <= 0w2 orelse isPtrmapPage (pg, ps, u) orelse pg = lockBytePage ps then
                nextValidRoot (Word32.+ (pg, 0w1))
              else pg
            val cand = nextValidRoot cand0
            val curN = SqlitePager.pageCount p
            val () =
              if Word32.<= (cand, curN) then
                if removePageFromFreelist (p, hs, cand) then ()
                else
                  let
                    val dest = allocPage (p, hs, ptrMapFree, 0w0)
                    val oldVec = SqlitePager.getPage (p, cand)
                    val pmOpt = readPtrmap (p, u, cand)
                  in
                    case pmOpt of
                      SOME (ptype, par) =>
                        (if ptype = ptrMapOverflow1 then
                           let
                             val ph = SqlitePager.getPage (p, par)
                             val pOff = hdrOffset par
                             val (pbh, pcells) = readPageCells (ph, pOff, u)
                             val updated =
                               List.map (fn c =>
                                 case c of
                                   LeafTableCell r =>
                                     if #overflow r = cand then
                                       LeafTableCell {rowid = #rowid r, payloadLen = #payloadLen r,
                                                      localBytes = #localBytes r, overflow = dest}
                                     else c
                                 | LeafIndexCell r =>
                                     if #overflow r = cand then
                                       LeafIndexCell {payloadLen = #payloadLen r, localBytes = #localBytes r, overflow = dest}
                                     else c
                                 | InteriorIndexCell r =>
                                     if #overflow r = cand then
                                       InteriorIndexCell {leftChild = #leftChild r, payloadLen = #payloadLen r,
                                                          localBytes = #localBytes r, overflow = dest}
                                     else c
                                 | InteriorTableCell _ => c) pcells
                             val np = buildFreshPage (ps, u, pOff, if pOff > 0 then SOME ph else NONE,
                                                      #kind pbh, #rightMostChild pbh, updated)
                           in
                             SqlitePager.writePage (p, par, np)
                           end
                         else if ptype = ptrMapOverflow2 then
                           let
                             val pv = SqlitePager.getPage (p, par)
                             val parr = Word8Array.array (ps, 0w0)
                           in
                             Word8Array.copyVec {src = pv, dst = parr, di = 0};
                             Binary.setU32BE (parr, 0, dest);
                             SqlitePager.writePage (p, par, Word8Array.vector parr)
                           end
                         else if ptype = ptrMapBtree then
                           let
                             val ph = SqlitePager.getPage (p, par)
                             val pOff = hdrOffset par
                             val (pbh, pcells) = readPageCells (ph, pOff, u)
                             val newRmc =
                               case #rightMostChild pbh of
                                 SOME r => if r = cand then SOME dest else SOME r
                               | NONE => NONE
                             val updated =
                               List.map (fn c =>
                                 case cellLeftChild c of
                                   SOME ch => if ch = cand then setCellLeftChild (c, dest) else c
                                 | NONE => c) pcells
                             val np = buildFreshPage (ps, u, pOff, if pOff > 0 then SOME ph else NONE,
                                                      #kind pbh, newRmc, updated)
                           in
                             SqlitePager.writePage (p, par, np)
                           end
                         else ();
                         SqlitePager.writePage (p, dest, oldVec);
                         writePtrmap (p, !(#hdr hs), dest, ptype, par);
                         if ptype = ptrMapOverflow1 orelse ptype = ptrMapOverflow2 then
                           let
                             val nx = Binary.getU32BE (oldVec, 0)
                           in
                             if nx <> 0w0 then writePtrmap (p, !(#hdr hs), nx, ptrMapOverflow2, dest) else ()
                           end
                         else if ptype = ptrMapBtree then
                           let
                             val (cbh, ccells) = readPageCells (oldVec, 0, u)
                           in
                             updatePtrmapForNewPage (p, !(#hdr hs), dest, #kind cbh, #rightMostChild cbh, ccells, SOME par)
                           end
                         else ())
                    | NONE => ()
                  end
              else
                let
                  fun grow () =
                    if Word32.>= (SqlitePager.pageCount p, cand) then ()
                    else
                      let
                        val np = SqlitePager.allocatePage p
                      in
                        if np <> cand andalso not (isPtrmapPage (np, ps, u)) then
                          freePage (p, hs, np)
                        else ();
                        grow ()
                      end
                in
                  grow ()
                end
            val curHdr = !(#hdr hs)
            val newLargest = if Word32.> (cand, #largestRootPage curHdr) then cand else #largestRootPage curHdr
            val () = #hdr hs := withAutoVacFields (curHdr, newLargest, #incrementalVacuum curHdr)
            val () = #dirty hs := true
            val () = writePtrmap (p, !(#hdr hs), cand, ptrMapRoot, 0w0)
          in
            cand
          end
        else
          allocPage (p, hs, ptrMapRoot, 0w0)
      val rootVec = makeEmptyPage (ps, u, 0, NONE, pageKind, NONE)
    in
      SqlitePager.writePage (p, rootPg, rootVec);
      rootPg
    end

  fun freeSubtree (p : SqlitePager.pager, hs : hdr_state, u : int,
                   pgno : Word32.word, freeRootItself : bool) : Int64.int =
    let
      val nPages = SqlitePager.pageCount p
      val lbp = lockBytePage (SqlitePager.pageSize p)
      fun walk (cur : Word32.word, freeSelf : bool, seen : SqliteJournal.PageSet.set, depth : int)
            : Int64.int * SqliteJournal.PageSet.set =
        if depth > 64 orelse SqliteJournal.PageSet.member (seen, cur) then
          raise BtreeError "cycle or excessive depth during freeSubtree"
        else if cur = 0w0 orelse Word32.> (cur, nPages) orelse cur = lbp then
          raise BtreeError "corrupt page pointer during freeSubtree"
        else
          let
            val seen1 = SqliteJournal.PageSet.add (seen, cur)
            val page = SqlitePager.getPage (p, cur)
            val hOff = hdrOffset cur
            val (bh, cells) = readPageCells (page, hOff, u)
            val isTbl = isTableKind (#kind bh)
            val isInt = isInteriorKind (#kind bh)
            val selfEntries : Int64.int =
              if isTbl andalso isInt then 0
              else Int64.fromInt (#cellCount bh)
            val (childCount, seen2) =
              List.foldl (fn (c, (acc, s)) =>
                let
                  val ov = cellOverflow c
                  val () = if ov <> 0w0 then freeOverflowChain (p, hs, ov) else ()
                in
                  case cellLeftChild c of
                    SOME ch =>
                      let val (sub, s') = walk (ch, true, s, depth + 1)
                      in (acc + sub, s')
                      end
                  | NONE => (acc, s)
                end) (0 : Int64.int, seen1) cells
            val (rmcCount, seen3) =
              case #rightMostChild bh of
                SOME rmc => walk (rmc, true, seen2, depth + 1)
              | NONE => (0 : Int64.int, seen2)
          in
            if freeSelf then freePage (p, hs, cur) else ();
            (selfEntries + childCount + rmcCount, seen3)
          end
      val (total, _) = walk (pgno, freeRootItself, SqliteJournal.PageSet.empty, 0)
    in
      total
    end
end
