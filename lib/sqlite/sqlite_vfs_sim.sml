(* file: lib/sqlite/sqlite_vfs_sim.sml *)
(* Antithesis / FoundationDB-style deterministic filesystem simulator for lib/sqlite.
   Separates volatile page cache (unflushed writes, truncates, and un-fsynced
   directory mutations) from durable sector storage, with deterministic power cuts,
   sector tearing, write reordering, fault injection, and virtual time. *)
structure SqliteVfsSim =
struct
  datatype open_flag = datatype SqliteVfsTypes.open_flag
  datatype lock_level = datatype SqliteVfsTypes.lock_level
  datatype sync_mode = datatype SqliteVfsTypes.sync_mode
  datatype shm_lock_op = datatype SqliteVfsTypes.shm_lock_op
  datatype io_error_kind = datatype SqliteVfsTypes.io_error_kind
  exception VfsError = SqliteVfsTypes.VfsError

  type sim_config =
    {seed : Word64.word,
     sectorSize : int,
     failAfterWrites : int option,
     failAfterSyncs : int option,
     ioErrorRatePpm : int,
     shortReadRatePpm : int,
     enospcLimitBytes : Position.int option,
     tearSectorOnCrash : bool,
     reorderUnflushed : bool}

  type sim_stats =
    {reads : int,
     writes : int,
     syncs : int,
     dirSyncs : int,
     truncates : int,
     lockOps : int,
     injectedFaults : int,
     crashes : int}

  type durable_entry =
    {sectors : Word8Vector.vector IntMap.map,
     size : Position.int}

  type write_op =
    {offset : Position.int,
     data : Word8Vector.vector}

  type volatile_entry =
    {path : string,
     shmKey : string,
     exists : bool ref,
     createdVolatile : bool ref,
     unlinked : bool ref,
     size : Position.int ref,
     dirtySectors : Word8Vector.vector IntMap.map ref,
     dirtyWrites : write_op list ref,
     dirtyTruncate : Position.int option ref,
     nShared : int ref,
     nReserved : int ref,
     nPending : int ref,
     nExclusive : int ref}

  type shm_state =
    {buf : Word8Array.array ref,
     size : int ref,
     nRef : int ref,
     sharedCounts : int array,
     exclOwner : int option array,
     valid : bool ref}

  type sim_env =
    {cfg : sim_config ref,
     prng : Random.gen ref,
     durableFiles : durable_entry StringMap.map ref,
     volatileFiles : volatile_entry StringMap.map ref,
     shms : shm_state StringMap.map ref,
     openHandles : bool ref IntMap.map ref,
     nextId : int ref,
     virtualTimeUs : Int64.int ref,
     reads : int ref,
     writes : int ref,
     syncs : int ref,
     dirSyncs : int ref,
     truncates : int ref,
     lockOps : int ref,
     injectedFaults : int ref,
     crashes : int ref}

  datatype file = File of
    {id : int,
     env : sim_env,
     ve : volatile_entry,
     readOnly : bool,
     lockLevel : lock_level ref,
     hasShm : bool ref,
     shmSharedBits : Word8.word ref,
     valid : bool ref}

  datatype shm_region = ShmRegion of
    {state : shm_state,
     offset : int,
     length : int,
     writable : bool}

  fun defaultSimConfig (seed : Word64.word) : sim_config =
    {seed = seed,
     sectorSize = 512,
     failAfterWrites = NONE,
     failAfterSyncs = NONE,
     ioErrorRatePpm = 0,
     shortReadRatePpm = 0,
     enospcLimitBytes = NONE,
     tearSectorOnCrash = true,
     reorderUnflushed = true}

  fun makeVolatileEntry (path : string, shmKey : string, ex : bool, createdVol : bool, sz : Position.int) : volatile_entry =
    {path = path,
     shmKey = shmKey,
     exists = ref ex,
     createdVolatile = ref createdVol,
     unlinked = ref false,
     size = ref sz,
     dirtySectors = ref IntMap.empty,
     dirtyWrites = ref [],
     dirtyTruncate = ref NONE,
     nShared = ref 0,
     nReserved = ref 0,
     nPending = ref 0,
     nExclusive = ref 0}

  fun simVfs (cfg : sim_config) : sim_env =
    let
      val secSz = if #sectorSize cfg <= 0 then 512 else #sectorSize cfg
      val normCfg =
        {seed = #seed cfg,
         sectorSize = secSz,
         failAfterWrites = #failAfterWrites cfg,
         failAfterSyncs = #failAfterSyncs cfg,
         ioErrorRatePpm = #ioErrorRatePpm cfg,
         shortReadRatePpm = #shortReadRatePpm cfg,
         enospcLimitBytes = #enospcLimitBytes cfg,
         tearSectorOnCrash = #tearSectorOnCrash cfg,
         reorderUnflushed = #reorderUnflushed cfg}
    in
      {cfg = ref normCfg,
       prng = ref (Random.fromSeed (#seed normCfg)),
       durableFiles = ref StringMap.empty,
       volatileFiles = ref StringMap.empty,
       shms = ref StringMap.empty,
       openHandles = ref IntMap.empty,
       nextId = ref 1,
       virtualTimeUs = ref (0 : Int64.int),
       reads = ref 0,
       writes = ref 0,
       syncs = ref 0,
       dirSyncs = ref 0,
       truncates = ref 0,
       lockOps = ref 0,
       injectedFaults = ref 0,
       crashes = ref 0}
    end

  fun simStats (e : sim_env) : sim_stats =
    {reads = !(#reads e),
     writes = !(#writes e),
     syncs = !(#syncs e),
     dirSyncs = !(#dirSyncs e),
     truncates = !(#truncates e),
     lockOps = !(#lockOps e),
     injectedFaults = !(#injectedFaults e),
     crashes = !(#crashes e)}

  fun simSetConfig (e : sim_env, cfg : sim_config) : unit =
    let
      val oldCfg = !(#cfg e)
      val secSz = if #sectorSize cfg <= 0 then 512 else #sectorSize cfg
      val normCfg =
        {seed = #seed cfg,
         sectorSize = secSz,
         failAfterWrites = #failAfterWrites cfg,
         failAfterSyncs = #failAfterSyncs cfg,
         ioErrorRatePpm = #ioErrorRatePpm cfg,
         shortReadRatePpm = #shortReadRatePpm cfg,
         enospcLimitBytes = #enospcLimitBytes cfg,
         tearSectorOnCrash = #tearSectorOnCrash cfg,
         reorderUnflushed = #reorderUnflushed cfg}
    in
      #cfg e := normCfg;
      if #seed normCfg <> #seed oldCfg then
        #prng e := Random.fromSeed (#seed normCfg)
      else ()
    end

  fun allocId (e : sim_env) : int =
    let
      val id = !(#nextId e)
      val () = #nextId e := id + 1
    in
      id
    end

  fun hasFlag (f : open_flag) (flags : open_flag list) : bool =
    List.exists (fn x => x = f) flags

  fun fullPath (path : string) : string =
    if path = "" orelse path = ":memory:" then path
    else
      let
        val norm = if OS.Path.isAbsolute path then path else "/" ^ path
      in
        OS.Path.mkCanonical norm
      end

  fun drawBelow (e : sim_env, bound : int) : int =
    if bound <= 1 then 0
    else
      let
        val (w, gNext) = Random.below (Word64.fromInt bound) (!(#prng e))
        val () = #prng e := gNext
      in
        Word64.toInt w
      end

  fun drawBool (e : sim_env) : bool =
    let
      val (b, gNext) = Random.bool (!(#prng e))
      val () = #prng e := gNext
    in
      b
    end

  fun maybeInjectIo (e : sim_env, kind : io_error_kind, msg : string) : unit =
    let
      val rate = #ioErrorRatePpm (!(#cfg e))
    in
      if rate <= 0 then ()
      else if rate >= 1000000 orelse drawBelow (e, 1000000) < rate then
        (#injectedFaults e := !(#injectedFaults e) + 1;
         raise VfsError (kind, msg))
      else ()
    end

  fun getDurableSector (durOpt : durable_entry option, secIdx : int, secSz : int) : Word8Vector.vector =
    case durOpt of
      NONE => Word8Vector.tabulate (secSz, fn _ => 0w0)
    | SOME dur =>
        (case IntMap.find (#sectors dur, secIdx) of
           SOME v => v
         | NONE => Word8Vector.tabulate (secSz, fn _ => 0w0))

  fun getVolatileSector (e : sim_env, ve : volatile_entry, secIdx : int, secSz : int) : Word8Vector.vector =
    case IntMap.find (!(#dirtySectors ve), secIdx) of
      SOME v => v
    | NONE =>
        if !(#createdVolatile ve) then Word8Vector.tabulate (secSz, fn _ => 0w0)
        else getDurableSector (StringMap.find (!(#durableFiles e), #path ve), secIdx, secSz)

  fun writeIntoSectorMap
        (secMap : Word8Vector.vector IntMap.map,
         baseLookup : int -> Word8Vector.vector,
         secSz : int,
         offset : Position.int,
         bytes : Word8Vector.vector,
         maxBytesOpt : int option) : Word8Vector.vector IntMap.map =
    let
      val totalLen =
        case maxBytesOpt of
          NONE => Word8Vector.length bytes
        | SOME m => Int.min (m, Word8Vector.length bytes)
      val secSzPos = Position.fromInt secSz
      fun loop (pos : int, m : Word8Vector.vector IntMap.map) : Word8Vector.vector IntMap.map =
        if pos >= totalLen then m
        else
          let
            val curOff = Position.+ (offset, Position.fromInt pos)
            val secIdx =
              Position.toInt (Position.quot (curOff, secSzPos))
              handle Overflow => raise VfsError (IoWrite, "sector index overflow")
            val inSec = Position.toInt (Position.rem (curOff, secSzPos))
            val take = Int.min (totalLen - pos, secSz - inSec)
            val baseSec =
              case IntMap.find (m, secIdx) of
                SOME v => v
              | NONE => baseLookup secIdx
            val updatedSec =
              Word8Vector.tabulate (secSz, fn j =>
                if j >= inSec andalso j < inSec + take then
                  Word8Vector.sub (bytes, pos + (j - inSec))
                else
                  Word8Vector.sub (baseSec, j))
          in
            loop (pos + take, IntMap.insert (m, secIdx, updatedSec))
          end
    in
      loop (0, secMap)
    end

  fun totalVolatileBytes (e : sim_env, overridePath : string, overrideSize : Position.int) : Position.int =
    StringMap.foldli (fn (p, ve, acc) =>
      if p = overridePath then acc
      else if !(#exists ve) then Position.+ (acc, !(#size ve))
      else acc) overrideSize (!(#volatileFiles e))

  fun openFile (e : sim_env, path : string, flags : open_flag list) : file =
    let
      val isRo = hasFlag ReadOnly flags andalso not (hasFlag ReadWrite flags)
      val create = hasFlag Create flags
      val excl = hasFlag Exclusive flags
      val isAnon = (path = "" orelse path = ":memory:")
      val canon = fullPath path
      val hid = allocId e
      val ve =
        if isAnon then makeVolatileEntry (canon, "anon:" ^ Int.toString hid, true, true, Position.fromInt 0)
        else
          case StringMap.find (!(#volatileFiles e), canon) of
            SOME existing =>
              if !(#exists existing) then
                if create andalso excl then
                  raise VfsError (IoOther "exist", "file already exists: " ^ canon)
                else existing
              else
                if create then
                  (#exists existing := true;
                   #createdVolatile existing := true;
                   #unlinked existing := false;
                   #size existing := Position.fromInt 0;
                   #dirtySectors existing := IntMap.empty;
                   #dirtyWrites existing := [];
                   #dirtyTruncate existing := SOME (Position.fromInt 0);
                   existing)
                else
                  raise VfsError (IoOther "noent", "no such file: " ^ canon)
          | NONE =>
              if create then
                let
                  val fresh = makeVolatileEntry (canon, canon, true, true, Position.fromInt 0)
                  val () = #volatileFiles e := StringMap.insert (!(#volatileFiles e), canon, fresh)
                in
                  fresh
                end
              else
                raise VfsError (IoOther "noent", "no such file: " ^ canon)
      val validRef = ref true
      val () = #openHandles e := IntMap.insert (!(#openHandles e), hid, validRef)
    in
      File
        {id = hid,
         env = e,
         ve = ve,
         readOnly = isRo,
         lockLevel = ref LockNone,
         hasShm = ref false,
         shmSharedBits = ref 0w0,
         valid = validRef}
    end

  fun ensureValid (File f : file, kind : io_error_kind) : unit =
    if not (!(#valid f)) then
      raise VfsError (kind, "file handle invalidated by close or power cut")
    else ()

  fun readAt (fl as File f : file, offset : Position.int, len : int) : Word8Vector.vector =
    let
      val () = ensureValid (fl, IoRead)
      val e = #env f
      val () =
        if len < 0 orelse Position.< (offset, Position.fromInt 0) then
          raise VfsError (IoRead, "negative offset or length")
        else ()
      val () = #reads e := !(#reads e) + 1
      val () = maybeInjectIo (e, IoRead, "injected read I/O error")
      val shortRate = #shortReadRatePpm (!(#cfg e))
      val () =
        if shortRate > 0 andalso (shortRate >= 1000000 orelse drawBelow (e, 1000000) < shortRate) then
          (#injectedFaults e := !(#injectedFaults e) + 1;
           raise VfsError (IoShortRead, "injected short read"))
        else ()
      val ve = #ve f
      val fsz = !(#size ve)
      val secSz = #sectorSize (!(#cfg e))
      val secSzPos = Position.fromInt secSz
    in
      if len = 0 then Word8Vector.fromList []
      else
        let
          val avail =
            if Position.>= (offset, fsz) then 0
            else
              let val d = Position.- (fsz, offset)
              in if Position.> (d, Position.fromInt len) then len else Position.toInt d
              end
          val buf = Word8Array.array (len, 0w0)
          fun copyLoop (pos : int) : unit =
            if pos >= avail then ()
            else
              let
                val curOff = Position.+ (offset, Position.fromInt pos)
                val secIdx =
                  Position.toInt (Position.quot (curOff, secSzPos))
                  handle Overflow => raise VfsError (IoRead, "sector index overflow")
                val inSec = Position.toInt (Position.rem (curOff, secSzPos))
                val take = Int.min (avail - pos, secSz - inSec)
                val sec = getVolatileSector (e, ve, secIdx, secSz)
                fun byteLoop k =
                  if k >= take then ()
                  else
                    (Word8Array.update (buf, pos + k, Word8Vector.sub (sec, inSec + k));
                     byteLoop (k + 1))
              in
                byteLoop 0;
                copyLoop (pos + take)
              end
          val () = copyLoop 0
        in
          Word8Array.vector buf
        end
    end

  fun writeAt (fl as File f : file, offset : Position.int, bytes : Word8Vector.vector) : unit =
    let
      val () = ensureValid (fl, IoWrite)
      val () = if #readOnly f then raise VfsError (IoAcces, "read-only file") else ()
      val () =
        if Position.< (offset, Position.fromInt 0) then
          raise VfsError (IoWrite, "negative write offset")
        else ()
      val e = #env f
      val cfg = !(#cfg e)
      val () =
        case #failAfterWrites cfg of
          NONE => ()
        | SOME limit =>
            if !(#writes e) >= limit then
              (#injectedFaults e := !(#injectedFaults e) + 1;
               raise VfsError (IoWrite, "injected failAfterWrites"))
            else ()
      val ve = #ve f
      val n = Word8Vector.length bytes
      val endOff = Position.+ (offset, Position.fromInt n)
      val newFileSize = if Position.> (endOff, !(#size ve)) then endOff else !(#size ve)
      val () =
        case #enospcLimitBytes cfg of
          NONE => ()
        | SOME limit =>
            if Position.> (totalVolatileBytes (e, #path ve, newFileSize), limit) then
              (#injectedFaults e := !(#injectedFaults e) + 1;
               raise VfsError (IoNoSpc, "injected ENOSPC"))
            else ()
      val () = #writes e := !(#writes e) + 1
      val () = maybeInjectIo (e, IoWrite, "injected write I/O error")
      val secSz = #sectorSize cfg
    in
      if n = 0 then ()
      else
        let
          val nextMap =
            writeIntoSectorMap
              (!(#dirtySectors ve),
               fn idx => getVolatileSector (e, ve, idx, secSz),
               secSz,
               offset,
               bytes,
               NONE)
        in
          #dirtySectors ve := nextMap;
          #dirtyWrites ve := {offset = offset, data = bytes} :: !(#dirtyWrites ve);
          #size ve := newFileSize
        end
    end

  fun truncateSectorMap (secMap : Word8Vector.vector IntMap.map, newSize : Position.int, secSz : int)
        : Word8Vector.vector IntMap.map =
    let
      val secSzPos = Position.fromInt secSz
      val lastKeepIdx =
        if Position.<= (newSize, Position.fromInt 0) then ~1
        else
          Position.toInt (Position.quot (Position.- (newSize, Position.fromInt 1), secSzPos))
          handle Overflow => raise VfsError (IoTruncate, "truncate size overflow")
      val remInLast =
        if Position.<= (newSize, Position.fromInt 0) then 0
        else Position.toInt (Position.rem (newSize, secSzPos))
    in
      IntMap.foldli (fn (idx, sec, acc) =>
        if idx > lastKeepIdx then acc
        else if idx = lastKeepIdx andalso remInLast > 0 then
          let
            val trimmed =
              Word8Vector.tabulate (secSz, fn j =>
                if j < remInLast then Word8Vector.sub (sec, j) else 0w0)
          in
            IntMap.insert (acc, idx, trimmed)
          end
        else
          IntMap.insert (acc, idx, sec)) IntMap.empty secMap
    end

  fun truncate (fl as File f : file, newSize : Position.int) : unit =
    let
      val () = ensureValid (fl, IoTruncate)
      val () = if #readOnly f then raise VfsError (IoAcces, "read-only file") else ()
      val () =
        if Position.< (newSize, Position.fromInt 0) then
          raise VfsError (IoTruncate, "negative truncate size")
        else ()
      val e = #env f
      val cfg = !(#cfg e)
      val () = #truncates e := !(#truncates e) + 1
      val () = maybeInjectIo (e, IoTruncate, "injected truncate I/O error")
      val ve = #ve f
      val () =
        case #enospcLimitBytes cfg of
          NONE => ()
        | SOME limit =>
            if Position.> (totalVolatileBytes (e, #path ve, newSize), limit) then
              (#injectedFaults e := !(#injectedFaults e) + 1;
               raise VfsError (IoNoSpc, "injected ENOSPC on truncate"))
            else ()
      val oldSz = !(#size ve)
      val secSz = #sectorSize cfg
    in
      if Position.< (newSize, oldSz) then
        let
          val secSzPos = Position.fromInt secSz
          val lastKeepIdx =
            if Position.<= (newSize, Position.fromInt 0) then ~1
            else
              Position.toInt (Position.quot (Position.- (newSize, Position.fromInt 1), secSzPos))
              handle Overflow => raise VfsError (IoTruncate, "truncate size overflow")
          val remInLast =
            if Position.<= (newSize, Position.fromInt 0) then 0
            else Position.toInt (Position.rem (newSize, secSzPos))
          val zeroSec = Word8Vector.tabulate (secSz, fn _ => 0w0)
          val durSectorsOpt =
            if !(#createdVolatile ve) then NONE
            else Option.map #sectors (StringMap.find (!(#durableFiles e), #path ve))
          fun hasDurable idx =
            case durSectorsOpt of
              NONE => false
            | SOME dm => Option.isSome (IntMap.find (dm, idx))
          val dirty1 =
            IntMap.foldli (fn (idx, sec, acc) =>
              if idx > lastKeepIdx then
                if hasDurable idx then IntMap.insert (acc, idx, zeroSec) else acc
              else if idx = lastKeepIdx andalso remInLast > 0 then
                let
                  val z = Word8Vector.tabulate (secSz, fn j =>
                    if j < remInLast then Word8Vector.sub (sec, j) else 0w0)
                in
                  IntMap.insert (acc, idx, z)
                end
              else IntMap.insert (acc, idx, sec)) IntMap.empty (!(#dirtySectors ve))
          val dirty2 =
            case durSectorsOpt of
              NONE => dirty1
            | SOME dm =>
                IntMap.foldli (fn (idx, sec, acc) =>
                  if idx > lastKeepIdx then
                    IntMap.insert (acc, idx, zeroSec)
                  else if idx = lastKeepIdx andalso remInLast > 0 andalso not (Option.isSome (IntMap.find (acc, idx))) then
                    let
                      val z = Word8Vector.tabulate (secSz, fn j =>
                        if j < remInLast then Word8Vector.sub (sec, j) else 0w0)
                    in
                      IntMap.insert (acc, idx, z)
                    end
                  else acc) dirty1 dm
        in
          #dirtySectors ve := dirty2;
          #size ve := newSize;
          #dirtyTruncate ve := SOME newSize
        end
      else if Position.> (newSize, oldSz) then
        (#size ve := newSize;
         #dirtyTruncate ve := SOME newSize)
      else ()
    end

  fun sync (fl as File f : file, _ : sync_mode) : unit =
    let
      val () = ensureValid (fl, IoFsync)
      val e = #env f
      val cfg = !(#cfg e)
      val () =
        case #failAfterSyncs cfg of
          NONE => ()
        | SOME limit =>
            if !(#syncs e) >= limit then
              (#injectedFaults e := !(#injectedFaults e) + 1;
               raise VfsError (IoFsync, "injected failAfterSyncs"))
            else ()
      val () = #syncs e := !(#syncs e) + 1
      val () = maybeInjectIo (e, IoFsync, "injected sync I/O error")
      val ve = #ve f
      val p = #path ve
    in
      if p = "" orelse p = ":memory:" then
        (#dirtySectors ve := IntMap.empty;
         #dirtyWrites ve := [];
         #dirtyTruncate ve := NONE)
      else
        let
          val secSz = #sectorSize cfg
          val baseSectors =
            if !(#createdVolatile ve) then IntMap.empty
            else
              case StringMap.find (!(#durableFiles e), p) of
                NONE => IntMap.empty
              | SOME d => #sectors d
          val merged =
            IntMap.foldli (fn (idx, sec, acc) => IntMap.insert (acc, idx, sec))
              baseSectors (!(#dirtySectors ve))
          val trimmed = truncateSectorMap (merged, !(#size ve), secSz)
          val dur : durable_entry = {sectors = trimmed, size = !(#size ve)}
        in
          #durableFiles e := StringMap.insert (!(#durableFiles e), p, dur);
          #createdVolatile ve := false;
          #dirtySectors ve := IntMap.empty;
          #dirtyWrites ve := [];
          #dirtyTruncate ve := NONE
        end
    end

  fun fileSize (fl as File f : file) : Position.int =
    let
      val () = ensureValid (fl, IoFstat)
    in
      !(#size (#ve f))
    end

  val lockRank = SqliteVfsTypes.lockRank

  fun decLockCount (ve : volatile_entry, lvl : lock_level) : unit =
    case lvl of
      LockNone => ()
    | LockShared => #nShared ve := !(#nShared ve) - 1
    | LockReserved => #nReserved ve := !(#nReserved ve) - 1
    | LockPending => #nPending ve := !(#nPending ve) - 1
    | LockExclusive => #nExclusive ve := !(#nExclusive ve) - 1

  fun incLockCount (ve : volatile_entry, lvl : lock_level) : unit =
    case lvl of
      LockNone => ()
    | LockShared => #nShared ve := !(#nShared ve) + 1
    | LockReserved => #nReserved ve := !(#nReserved ve) + 1
    | LockPending => #nPending ve := !(#nPending ve) + 1
    | LockExclusive => #nExclusive ve := !(#nExclusive ve) + 1

  fun lockStep (fl as File f : file, target : lock_level) : bool =
    let
      val cur = !(#lockLevel f)
      val ve = #ve f
    in
      if lockRank target <= lockRank cur then true
      else if cur = LockNone then
        if !(#nPending ve) > 0 orelse !(#nExclusive ve) > 0 then false
        else
          (incLockCount (ve, LockShared);
           #lockLevel f := LockShared;
           if target = LockShared then true
           else
             let val okNext = lockStep (fl, target)
             in
               if okNext then true
               else
                 let val now = !(#lockLevel f)
                 in
                   if now <> LockNone then
                     (decLockCount (ve, now); #lockLevel f := LockNone)
                   else ();
                   false
                 end
             end)
      else
        case target of
          LockNone => true
        | LockShared => true
        | LockReserved =>
            if !(#nReserved ve) > 0 orelse !(#nPending ve) > 0 orelse !(#nExclusive ve) > 0 then false
            else
              (decLockCount (ve, cur);
               incLockCount (ve, LockReserved);
               #lockLevel f := LockReserved;
               true)
        | LockPending =>
            let
              val conflict =
                (if cur = LockReserved then false else !(#nReserved ve) > 0)
                orelse !(#nPending ve) > 0
                orelse !(#nExclusive ve) > 0
            in
              if conflict then false
              else
                (decLockCount (ve, cur);
                 incLockCount (ve, LockPending);
                 #lockLevel f := LockPending;
                 true)
            end
        | LockExclusive =>
            let
              val gotPending =
                if cur = LockPending then true
                else lockStep (fl, LockPending)
            in
              if not gotPending then false
              else if !(#nShared ve) > 0 orelse !(#nReserved ve) > 0 orelse !(#nExclusive ve) > 0 then
                false
              else
                (decLockCount (ve, LockPending);
                 incLockCount (ve, LockExclusive);
                 #lockLevel f := LockExclusive;
                 true)
            end
    end

  fun lock (fl as File f : file, target : lock_level) : bool =
    let
      val () = ensureValid (fl, IoLock)
      val e = #env f
    in
      #lockOps e := !(#lockOps e) + 1;
      lockStep (fl, target)
    end

  fun unlock (fl as File f : file, target : lock_level) : unit =
    let
      val () = ensureValid (fl, IoLock)
      val e = #env f
      val () = #lockOps e := !(#lockOps e) + 1
      val cur = !(#lockLevel f)
      val ve = #ve f
    in
      if lockRank cur <= lockRank target then ()
      else
        (decLockCount (ve, cur);
         incLockCount (ve, target);
         #lockLevel f := target)
    end

  fun checkReservedLock (fl as File f : file) : bool =
    let
      val () = ensureValid (fl, IoLock)
      val e = #env f
      val () = #lockOps e := !(#lockOps e) + 1
      val ve = #ve f
    in
      !(#nReserved ve) > 0 orelse !(#nPending ve) > 0 orelse !(#nExclusive ve) > 0
    end

  fun bitSet (mask : Word8.word, idx : int) : bool =
    Word8.andb (mask, Word8.<< (0w1, Word.fromInt idx)) <> 0w0

  fun setBit (mask : Word8.word, idx : int) : Word8.word =
    Word8.orb (mask, Word8.<< (0w1, Word.fromInt idx))

  fun clearBit (mask : Word8.word, idx : int) : Word8.word =
    Word8.andb (mask, Word8.notb (Word8.<< (0w1, Word.fromInt idx)))

  fun ensureCap (bufRef : Word8Array.array ref, needed : int) : unit =
    let
      val arr = !bufRef
      val curCap = Word8Array.length arr
    in
      if needed <= curCap then ()
      else
        let
          fun grow c =
            if c >= needed then c
            else if c >= needed - c then needed
            else grow (c * 2)
          val newCap = grow (if curCap < 256 then 256 else curCap)
          val newArr = Word8Array.array (newCap, 0w0)
          val () = Word8Array.copy {src = arr, dst = newArr, di = 0}
        in
          bufRef := newArr
        end
    end

  fun releaseAllShmLocks (File f : file, st : shm_state) : unit =
    let
      val fid = #id f
      fun loop i =
        if i >= 8 then ()
        else
          (if bitSet (!(#shmSharedBits f), i) then
             (#shmSharedBits f := clearBit (!(#shmSharedBits f), i);
              Array.update (#sharedCounts st, i, Array.sub (#sharedCounts st, i) - 1))
           else ();
           if Array.sub (#exclOwner st, i) = SOME fid then
             Array.update (#exclOwner st, i, NONE)
           else ();
           loop (i + 1))
    in
      loop 0
    end

  fun shmMap (fl as File f : file, regionIdx : int, regionSize : int, extend : bool) : shm_region =
    let
      val () = ensureValid (fl, IoShmMap)
      val () =
        if regionIdx < 0 orelse regionSize <= 0 then
          raise VfsError (IoShmMap, "invalid region index or size")
        else ()
      val offInt =
        Position.toInt (Position.* (Position.fromInt regionIdx, Position.fromInt regionSize))
        handle Overflow => raise VfsError (IoShmMap, "shm region offset overflow")
      val needed =
        Position.toInt (Position.* (Position.fromInt (regionIdx + 1), Position.fromInt regionSize))
        handle Overflow => raise VfsError (IoShmMap, "shm region size overflow")
      val e = #env f
      val dbKey = #shmKey (#ve f)
      val st =
        case StringMap.find (!(#shms e), dbKey) of
          SOME existing => existing
        | NONE =>
            if not extend then
              raise VfsError (IoShmMap, "shm does not exist")
            else
              let
                val fresh : shm_state =
                  {buf = ref (Word8Array.array (0, 0w0)),
                   size = ref 0,
                   nRef = ref 0,
                   sharedCounts = Array.array (8, 0),
                   exclOwner = Array.array (8, NONE),
                   valid = ref true}
                val () = #shms e := StringMap.insert (!(#shms e), dbKey, fresh)
              in
                fresh
              end
      val () =
        if !(#size st) < needed then
          if not extend then
            raise VfsError (IoShmMap, "shm shorter than requested region")
          else
            (ensureCap (#buf st, needed); #size st := needed)
        else ()
      val () =
        if not (!(#hasShm f)) then
          (#hasShm f := true; #nRef st := !(#nRef st) + 1)
        else ()
    in
      ShmRegion
        {state = st,
         offset = offInt,
         length = regionSize,
         writable = true}
    end

  fun shmUnmap (fl as File f : file, deleteFlag : bool) : unit =
    if not (!(#hasShm f)) then ()
    else
      let
        val e = #env f
        val dbKey = #shmKey (#ve f)
      in
        case StringMap.find (!(#shms e), dbKey) of
          NONE => #hasShm f := false
        | SOME st =>
            let
              val () = releaseAllShmLocks (fl, st)
              val () = #hasShm f := false
              val rem = !(#nRef st) - 1
              val () = #nRef st := rem
            in
              if rem <= 0 andalso deleteFlag then
                (#valid st := false;
                 #shms e := StringMap.remove (!(#shms e), dbKey))
              else ()
            end
      end

  fun shmLock (fl as File f : file, offset : int, count : int, opKind : shm_lock_op) : bool =
    let
      val () = ensureValid (fl, IoShmLock)
      val e = #env f
      val () = #lockOps e := !(#lockOps e) + 1
      val () =
        if offset < 0 orelse count <= 0 orelse offset + count > 8 then
          raise VfsError (IoShmLock, "shmLock slot range out of bounds")
        else ()
      val dbKey = #shmKey (#ve f)
      val fid = #id f
    in
      case StringMap.find (!(#shms e), dbKey) of
        NONE =>
          (case opKind of
             ShmUnlockShared => true
           | ShmUnlockExclusive => true
           | _ => raise VfsError (IoShmLock, "shm is not mapped"))
      | SOME st =>
          case opKind of
            ShmLockShared =>
              let
                fun hasConflict i =
                  if i >= offset + count then false
                  else
                    case Array.sub (#exclOwner st, i) of
                      SOME _ => true
                    | NONE => hasConflict (i + 1)
              in
                if hasConflict offset then false
                else
                  let
                    fun mark i =
                      if i >= offset + count then ()
                      else
                        (if not (bitSet (!(#shmSharedBits f), i)) then
                           (#shmSharedBits f := setBit (!(#shmSharedBits f), i);
                            Array.update (#sharedCounts st, i, Array.sub (#sharedCounts st, i) + 1))
                         else ();
                         mark (i + 1))
                  in
                    mark offset;
                    true
                  end
              end
          | ShmLockExclusive =>
              let
                fun hasConflict i =
                  if i >= offset + count then false
                  else if Array.sub (#sharedCounts st, i) > 0 then true
                  else
                    case Array.sub (#exclOwner st, i) of
                      SOME owner => if owner <> fid then true else hasConflict (i + 1)
                    | NONE => hasConflict (i + 1)
              in
                if hasConflict offset then false
                else
                  let
                    fun mark i =
                      if i >= offset + count then ()
                      else (Array.update (#exclOwner st, i, SOME fid); mark (i + 1))
                  in
                    mark offset;
                    true
                  end
              end
          | ShmUnlockShared =>
              let
                fun rel i =
                  if i >= offset + count then ()
                  else
                    (if bitSet (!(#shmSharedBits f), i) then
                       (#shmSharedBits f := clearBit (!(#shmSharedBits f), i);
                        Array.update (#sharedCounts st, i, Array.sub (#sharedCounts st, i) - 1))
                     else ();
                     rel (i + 1))
              in
                rel offset;
                true
              end
          | ShmUnlockExclusive =>
              let
                fun rel i =
                  if i >= offset + count then ()
                  else
                    (if Array.sub (#exclOwner st, i) = SOME fid then
                       Array.update (#exclOwner st, i, NONE)
                     else ();
                     rel (i + 1))
              in
                rel offset;
                true
              end
    end

  fun ensureValidShm (ShmRegion r : shm_region) : unit =
    if not (!(#valid (#state r))) then
      raise VfsError (IoShmMap, "shm region invalidated")
    else ()

  fun shmRead (reg as ShmRegion r : shm_region, off : int, len : int) : Word8Vector.vector =
    let
      val () = ensureValidShm reg
      val rlen = #length r
      val () =
        if off < 0 orelse len < 0 orelse len > rlen orelse off > rlen - len then
          raise VfsError (IoShmMap, "shmRead out of bounds")
        else ()
      val arr = !(#buf (#state r))
      val base = #offset r + off
    in
      Word8Vector.tabulate (len, fn i => Word8Array.sub (arr, base + i))
    end

  fun shmWrite (reg as ShmRegion r : shm_region, off : int, bytes : Word8Vector.vector) : unit =
    let
      val () = ensureValidShm reg
      val () = if not (#writable r) then raise VfsError (IoAcces, "shm region is read-only") else ()
      val rlen = #length r
      val n = Word8Vector.length bytes
      val () =
        if off < 0 orelse n > rlen orelse off > rlen - n then
          raise VfsError (IoShmMap, "shmWrite out of bounds")
        else ()
      val arr = !(#buf (#state r))
      val base = #offset r + off
    in
      Word8Array.copyVec {src = bytes, dst = arr, di = base}
    end

  fun shmLoad32 (reg as ShmRegion r : shm_region, off : int) : Word32.word =
    let
      val () = ensureValidShm reg
      val rlen = #length r
      val () =
        if off mod 4 <> 0 then raise VfsError (IoShmMap, "shmLoad32 unaligned offset")
        else if off < 0 orelse 4 > rlen orelse off > rlen - 4 then
          raise VfsError (IoShmMap, "shmLoad32 out of bounds")
        else ()
      val arr = !(#buf (#state r))
      val base = #offset r + off
      fun b i = Word32.fromLarge (Word8.toLarge (Word8Array.sub (arr, base + i)))
    in
      Word32.orb (b 0,
        Word32.orb (Word32.<< (b 1, 0w8),
          Word32.orb (Word32.<< (b 2, 0w16), Word32.<< (b 3, 0w24))))
    end

  fun shmStore32 (reg as ShmRegion r : shm_region, off : int, w : Word32.word) : unit =
    let
      val () = ensureValidShm reg
      val () = if not (#writable r) then raise VfsError (IoAcces, "shm region is read-only") else ()
      val rlen = #length r
      val () =
        if off mod 4 <> 0 then raise VfsError (IoShmMap, "shmStore32 unaligned offset")
        else if off < 0 orelse 4 > rlen orelse off > rlen - 4 then
          raise VfsError (IoShmMap, "shmStore32 out of bounds")
        else ()
      val arr = !(#buf (#state r))
      val base = #offset r + off
      fun put (i, shift) =
        Word8Array.update (arr, base + i,
          Word8.fromLarge (Word32.toLarge (Word32.andb (Word32.>> (w, shift), 0wxFF))))
    in
      put (0, 0w0);
      put (1, 0w8);
      put (2, 0w16);
      put (3, 0w24)
    end

  fun shmBarrier (fl : file) : unit =
    ensureValid (fl, IoShmMap)

  fun closeFile (fl as File f : file) : unit =
    if not (!(#valid f)) then ()
    else
      (if !(#hasShm f) then shmUnmap (fl, false) else ();
       unlock (fl, LockNone);
       #valid f := false;
       #openHandles (#env f) := IntMap.remove (!(#openHandles (#env f)), #id f))

  fun deleteFile (e : sim_env, path : string, syncDir : bool) : unit =
    let
      val canon = fullPath path
    in
      case StringMap.find (!(#volatileFiles e), canon) of
        NONE => raise VfsError (IoOther "noent", "no such file: " ^ canon)
      | SOME ve =>
          if not (!(#exists ve)) then
            raise VfsError (IoOther "noent", "no such file: " ^ canon)
          else
            (#exists ve := false;
             #unlinked ve := true;
             #dirtySectors ve := IntMap.empty;
             #dirtyWrites ve := [];
             #dirtyTruncate ve := NONE;
             if syncDir then
               let
                 val () = #dirSyncs e := !(#dirSyncs e) + 1
                 val targetDir = OS.Path.dir canon
                 val () =
                   StringMap.appi (fn (p, v) =>
                     if OS.Path.dir p = targetDir andalso !(#unlinked v) andalso not (!(#exists v)) then
                       (#durableFiles e := StringMap.remove (!(#durableFiles e), p);
                        #unlinked v := false)
                     else ()) (!(#volatileFiles e))
               in
                 ()
               end
             else ())
    end

  fun fileExists (e : sim_env, path : string) : bool =
    let
      val canon = fullPath path
    in
      case StringMap.find (!(#volatileFiles e), canon) of
        NONE => false
      | SOME ve => !(#exists ve)
    end

  fun randomBytes (e : sim_env, n : int) : Word8Vector.vector =
    if n < 0 then raise VfsError (IoOther "randomBytes", "negative byte count")
    else
      Word8Vector.tabulate (n, fn _ =>
        let
          val (w, gNext) = Random.word64 (!(#prng e))
          val () = #prng e := gNext
        in
          Word8.fromLarge (Word64.toLarge (Word64.andb (w, 0wxFF)))
        end)

  fun sleepMicros (e : sim_env, us : int) : unit =
    if us <= 0 then ()
    else #virtualTimeUs e := !(#virtualTimeUs e) + Int64.fromInt us

  fun applyWriteDurable (dur : durable_entry, w : write_op, secSz : int, maxBytesOpt : int option) : durable_entry =
    let
      val writtenLen =
        case maxBytesOpt of
          NONE => Word8Vector.length (#data w)
        | SOME m => Int.min (m, Word8Vector.length (#data w))
      val nextMap =
        writeIntoSectorMap
          (#sectors dur,
           fn idx => getDurableSector (SOME dur, idx, secSz),
           secSz,
           #offset w,
           #data w,
           maxBytesOpt)
      val endPos = Position.+ (#offset w, Position.fromInt writtenLen)
      val newSz = if Position.> (endPos, #size dur) then endPos else #size dur
    in
      {sectors = nextMap, size = newSz}
    end

  fun applyTornWriteDurable (e : sim_env, dur : durable_entry, w : write_op, secSz : int) : durable_entry =
    let
      val dataLen = Word8Vector.length (#data w)
    in
      if dataLen <= 1 orelse secSz <= 1 then dur
      else
        let
          val secSzPos = Position.fromInt secSz
          val inSec = Position.toInt (Position.rem (#offset w, secSzPos))
          val firstChunkMax = Int.min (dataLen, secSz - inSec)
          val remAfterFirst = dataLen - firstChunkMax
          val numSectors = 1 + (if remAfterFirst <= 0 then 0 else (remAfterFirst + secSz - 1) div secSz)
          val tearIdx = drawBelow (e, numSectors)
          val prefixBefore = if tearIdx = 0 then 0 else firstChunkMax + (tearIdx - 1) * secSz
          val availInTear = Int.min (dataLen - prefixBefore, if tearIdx = 0 then firstChunkMax else secSz)
          val partial =
            if availInTear <= 1 then 1
            else 1 + drawBelow (e, availInTear - 1)
          val cutLen = prefixBefore + partial
        in
          applyWriteDurable (dur, w, secSz, SOME cutLen)
        end
    end

  fun simPowerCut (e : sim_env) : unit =
    let
      val cfg = !(#cfg e)
      val secSz = #sectorSize cfg
      val tear = #tearSectorOnCrash cfg
      val reorder = #reorderUnflushed cfg
      val () = #crashes e := !(#crashes e) + 1
      (* Forcibly invalidate all open file handles and shms *)
      val () = IntMap.app (fn vr => vr := false) (!(#openHandles e))
      val () = #openHandles e := IntMap.empty
      val () = StringMap.app (fn st => #valid st := false) (!(#shms e))
      val () = #shms e := StringMap.empty
      (* Apply optional crash anomalies to already-durable files *)
      val nextDurable =
        StringMap.foldli (fn (path, ve, durMap) =>
          case StringMap.find (durMap, path) of
            NONE => durMap
          | SOME dur0 =>
              if !(#createdVolatile ve) then durMap
              else
                let
                  val writesChrono = List.rev (!(#dirtyWrites ve))
                  val dur1 =
                    if reorder then
                      let
                        val durT =
                          case !(#dirtyTruncate ve) of
                            NONE => dur0
                          | SOME tsz =>
                              if drawBool e then
                                {sectors = truncateSectorMap (#sectors dur0, tsz, secSz), size = tsz}
                              else dur0
                      in
                        List.foldl (fn (w, d) =>
                          if drawBool e then
                            if tear andalso drawBelow (e, 4) = 0 then
                              applyTornWriteDurable (e, d, w, secSz)
                            else
                              applyWriteDurable (d, w, secSz, NONE)
                          else d) durT writesChrono
                      end
                    else if tear then
                      case !(#dirtyWrites ve) of
                        [] => dur0
                      | lastW :: _ => applyTornWriteDurable (e, dur0, lastW, secSz)
                    else dur0
                in
                  StringMap.insert (durMap, path, dur1)
                end) (!(#durableFiles e)) (!(#volatileFiles e))
      val () = #durableFiles e := nextDurable
      (* Rebuild volatile state strictly from durable state; invalidate existing handles *)
      val rebuiltVolatile =
        StringMap.foldli (fn (path, dur, acc) =>
          StringMap.insert (acc, path, makeVolatileEntry (path, path, true, false, #size dur)))
          StringMap.empty nextDurable
      val () =
        StringMap.app (fn ve =>
          (#nShared ve := 0;
           #nReserved ve := 0;
           #nPending ve := 0;
           #nExclusive ve := 0)) (!(#volatileFiles e))
      val () = #volatileFiles e := rebuiltVolatile
    in
      ()
    end

  fun simSnapshotDisk (e : sim_env) : (string * Word8Vector.vector) list =
    let
      val secSz = #sectorSize (!(#cfg e))
      val secSzPos = Position.fromInt secSz
    in
      StringMap.foldri (fn (path, dur, acc) =>
        let
          val szInt =
            Position.toInt (#size dur)
            handle Overflow => raise VfsError (IoOther "snapshot", "file too large for snapshot")
          val buf = Word8Array.array (szInt, 0w0)
          val () =
            IntMap.appi (fn (secIdx, sec) =>
              let
                val base = Position.toInt (Position.* (Position.fromInt secIdx, secSzPos))
                val take = Int.min (secSz, szInt - base)
                fun cp j =
                  if j >= take then ()
                  else (Word8Array.update (buf, base + j, Word8Vector.sub (sec, j)); cp (j + 1))
              in
                if base < szInt andalso take > 0 then cp 0 else ()
              end) (#sectors dur)
        in
          (path, Word8Array.vector buf) :: acc
        end) [] (!(#durableFiles e))
    end
end
