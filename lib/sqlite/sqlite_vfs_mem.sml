(* file: lib/sqlite/sqlite_vfs_mem.sml *)
(* Pure in-memory VFS backend with shared-memory and 5-state advisory lock
   emulation for :memory: and named in-memory databases. *)
structure SqliteVfsMem =
struct
  datatype open_flag = datatype SqliteVfsTypes.open_flag
  datatype lock_level = datatype SqliteVfsTypes.lock_level
  datatype sync_mode = datatype SqliteVfsTypes.sync_mode
  datatype shm_lock_op = datatype SqliteVfsTypes.shm_lock_op
  datatype io_error_kind = datatype SqliteVfsTypes.io_error_kind
  exception VfsError = SqliteVfsTypes.VfsError

  type shm_state =
    {buf : Word8Array.array ref,
     size : int ref,
     nRef : int ref,
     sharedCounts : int array,
     exclOwner : int option array,
     valid : bool ref}

  type mem_file =
    {path : string,
     shmKey : string,
     buf : Word8Array.array ref,
     size : int ref,
     nShared : int ref,
     nReserved : int ref,
     nPending : int ref,
     nExclusive : int ref}

  type env =
    {files : mem_file StringMap.map ref,
     shms : shm_state StringMap.map ref,
     prng : Random.gen ref,
     nextId : int ref}

  datatype file = File of
    {id : int,
     env : env,
     mf : mem_file,
     readOnly : bool,
     lockLevel : lock_level ref,
     hasShm : bool ref,
     shmSharedBits : Word8.word ref,
     closed : bool ref}

  datatype shm_region = ShmRegion of
    {state : shm_state,
     offset : int,
     length : int,
     writable : bool}

  fun newEnv () : env =
    {files = ref StringMap.empty,
     shms = ref StringMap.empty,
     prng = ref (Random.fromEntropy ()),
     nextId = ref 1}

  fun allocId (e : env) : int =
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

  fun makeMemFile (path : string, shmKey : string) : mem_file =
    {path = path,
     shmKey = shmKey,
     buf = ref (Word8Array.array (0, 0w0)),
     size = ref 0,
     nShared = ref 0,
     nReserved = ref 0,
     nPending = ref 0,
     nExclusive = ref 0}

  fun openFile (e : env, path : string, flags : open_flag list) : file =
    let
      val isRo = hasFlag ReadOnly flags andalso not (hasFlag ReadWrite flags)
      val create = hasFlag Create flags
      val excl = hasFlag Exclusive flags
      val isAnon = (path = "" orelse path = ":memory:")
      val canon = fullPath path
      val fid = allocId e
      val mf =
        if isAnon then makeMemFile (canon, "anon:" ^ Int.toString fid)
        else
          case StringMap.find (!(#files e), canon) of
            SOME existing =>
              if create andalso excl then
                raise VfsError (IoOther "exist", "file already exists: " ^ canon)
              else existing
          | NONE =>
              if create then
                let
                  val fresh = makeMemFile (canon, canon)
                  val () = #files e := StringMap.insert (!(#files e), canon, fresh)
                in
                  fresh
                end
              else
                raise VfsError (IoOther "noent", "no such file: " ^ canon)
    in
      File
        {id = fid,
         env = e,
         mf = mf,
         readOnly = isRo,
         lockLevel = ref LockNone,
         hasShm = ref false,
         shmSharedBits = ref 0w0,
         closed = ref false}
    end

  fun ensureOpen (File f : file, kind : io_error_kind) : unit =
    if !(#closed f) then raise VfsError (kind, "file handle is closed") else ()

  fun readAt (fl as File f : file, offset : Position.int, len : int) : Word8Vector.vector =
    let
      val () = ensureOpen (fl, IoRead)
      val () =
        if len < 0 orelse Position.< (offset, Position.fromInt 0) then
          raise VfsError (IoRead, "negative offset or length")
        else ()
      val off = Position.toInt offset handle Overflow => raise VfsError (IoRead, "offset overflow")
      val mf = #mf f
      val sz = !(#size mf)
      val arr = !(#buf mf)
    in
      Word8Vector.tabulate (len, fn i =>
        if off >= sz orelse i >= sz - off then 0w0
        else Word8Array.sub (arr, off + i))
    end

  fun writeAt (fl as File f : file, offset : Position.int, bytes : Word8Vector.vector) : unit =
    let
      val () = ensureOpen (fl, IoWrite)
      val () = if #readOnly f then raise VfsError (IoAcces, "read-only file") else ()
      val () =
        if Position.< (offset, Position.fromInt 0) then
          raise VfsError (IoWrite, "negative write offset")
        else ()
      val off = Position.toInt offset handle Overflow => raise VfsError (IoWrite, "offset overflow")
      val n = Word8Vector.length bytes
      val endPos =
        Position.toInt (Position.+ (offset, Position.fromInt n))
        handle Overflow => raise VfsError (IoWrite, "write end offset overflow")
      val mf = #mf f
      val () = ensureCap (#buf mf, endPos)
      val arr = !(#buf mf)
      val () = Word8Array.copyVec {src = bytes, dst = arr, di = off}
      val () = if endPos > !(#size mf) then #size mf := endPos else ()
    in
      ()
    end

  fun truncate (fl as File f : file, size : Position.int) : unit =
    let
      val () = ensureOpen (fl, IoTruncate)
      val () = if #readOnly f then raise VfsError (IoAcces, "read-only file") else ()
      val () =
        if Position.< (size, Position.fromInt 0) then
          raise VfsError (IoTruncate, "negative truncate size")
        else ()
      val sz = Position.toInt size handle Overflow => raise VfsError (IoTruncate, "size overflow")
      val mf = #mf f
      val oldSz = !(#size mf)
    in
      if sz < oldSz then
        let
          val arr = !(#buf mf)
          fun zero i = if i >= oldSz then () else (Word8Array.update (arr, i, 0w0); zero (i + 1))
        in
          zero sz;
          #size mf := sz
        end
      else if sz > oldSz then
        (ensureCap (#buf mf, sz); #size mf := sz)
      else ()
    end

  fun sync (fl : file, _ : sync_mode) : unit =
    ensureOpen (fl, IoFsync)

  fun fileSize (fl as File f : file) : Position.int =
    let
      val () = ensureOpen (fl, IoFstat)
    in
      Position.fromInt (!(#size (#mf f)))
    end

  val lockRank = SqliteVfsTypes.lockRank

  fun decLockCount (mf : mem_file, lvl : lock_level) : unit =
    case lvl of
      LockNone => ()
    | LockShared => #nShared mf := !(#nShared mf) - 1
    | LockReserved => #nReserved mf := !(#nReserved mf) - 1
    | LockPending => #nPending mf := !(#nPending mf) - 1
    | LockExclusive => #nExclusive mf := !(#nExclusive mf) - 1

  fun incLockCount (mf : mem_file, lvl : lock_level) : unit =
    case lvl of
      LockNone => ()
    | LockShared => #nShared mf := !(#nShared mf) + 1
    | LockReserved => #nReserved mf := !(#nReserved mf) + 1
    | LockPending => #nPending mf := !(#nPending mf) + 1
    | LockExclusive => #nExclusive mf := !(#nExclusive mf) + 1

  fun lock (fl as File f : file, target : lock_level) : bool =
    let
      val () = ensureOpen (fl, IoLock)
      val cur = !(#lockLevel f)
      val mf = #mf f
    in
      if lockRank target <= lockRank cur then true
      else if cur = LockNone then
        if !(#nPending mf) > 0 orelse !(#nExclusive mf) > 0 then false
        else
          (incLockCount (mf, LockShared);
           #lockLevel f := LockShared;
           if target = LockShared then true
           else
             let val okNext = lock (fl, target)
             in
               if okNext then true
               else (unlock (fl, LockNone); false)
             end)
      else
        case target of
          LockNone => true
        | LockShared => true
        | LockReserved =>
            if !(#nReserved mf) > 0 orelse !(#nPending mf) > 0 orelse !(#nExclusive mf) > 0 then false
            else
              (decLockCount (mf, cur);
               incLockCount (mf, LockReserved);
               #lockLevel f := LockReserved;
               true)
        | LockPending =>
            let
              val conflict =
                (if cur = LockReserved then false else !(#nReserved mf) > 0)
                orelse !(#nPending mf) > 0
                orelse !(#nExclusive mf) > 0
            in
              if conflict then false
              else
                (decLockCount (mf, cur);
                 incLockCount (mf, LockPending);
                 #lockLevel f := LockPending;
                 true)
            end
        | LockExclusive =>
            let
              val gotPending =
                if cur = LockPending then true
                else lock (fl, LockPending)
            in
              if not gotPending then false
              else if !(#nShared mf) > 0 orelse !(#nReserved mf) > 0 orelse !(#nExclusive mf) > 0 then
                false
              else
                (decLockCount (mf, LockPending);
                 incLockCount (mf, LockExclusive);
                 #lockLevel f := LockExclusive;
                 true)
            end
    end

  and unlock (fl as File f : file, target : lock_level) : unit =
    let
      val () = ensureOpen (fl, IoLock)
      val cur = !(#lockLevel f)
      val mf = #mf f
    in
      if lockRank cur <= lockRank target then ()
      else
        (decLockCount (mf, cur);
         incLockCount (mf, target);
         #lockLevel f := target)
    end

  fun checkReservedLock (fl as File f : file) : bool =
    let
      val () = ensureOpen (fl, IoLock)
      val mf = #mf f
    in
      !(#nReserved mf) > 0 orelse !(#nPending mf) > 0 orelse !(#nExclusive mf) > 0
    end

  fun bitSet (mask : Word8.word, idx : int) : bool =
    Word8.andb (mask, Word8.<< (0w1, Word.fromInt idx)) <> 0w0

  fun setBit (mask : Word8.word, idx : int) : Word8.word =
    Word8.orb (mask, Word8.<< (0w1, Word.fromInt idx))

  fun clearBit (mask : Word8.word, idx : int) : Word8.word =
    Word8.andb (mask, Word8.notb (Word8.<< (0w1, Word.fromInt idx)))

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
      val () = ensureOpen (fl, IoShmMap)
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
      val dbKey = #shmKey (#mf f)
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
        val dbKey = #shmKey (#mf f)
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
      val () = ensureOpen (fl, IoShmLock)
      val () =
        if offset < 0 orelse count <= 0 orelse offset + count > 8 then
          raise VfsError (IoShmLock, "shmLock slot range out of bounds")
        else ()
      val e = #env f
      val dbKey = #shmKey (#mf f)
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
      raise VfsError (IoShmMap, "shm region unmapped")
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
    ensureOpen (fl, IoShmMap)

  fun closeFile (fl as File f : file) : unit =
    if !(#closed f) then ()
    else
      (if !(#hasShm f) then shmUnmap (fl, false) else ();
       unlock (fl, LockNone);
       #closed f := true)

  fun deleteFile (e : env, path : string, _ : bool) : unit =
    let
      val canon = fullPath path
    in
      case StringMap.find (!(#files e), canon) of
        NONE => raise VfsError (IoOther "noent", "no such file: " ^ canon)
      | SOME _ => #files e := StringMap.remove (!(#files e), canon)
    end

  fun fileExists (e : env, path : string) : bool =
    let
      val canon = fullPath path
    in
      StringMap.member (!(#files e), canon)
    end

  fun randomBytes (e : env, n : int) : Word8Vector.vector =
    if n < 0 then raise VfsError (IoOther "randomBytes", "negative byte count")
    else
      Word8Vector.tabulate (n, fn _ =>
        let
          val (w, gNext) = Random.word64 (!(#prng e))
          val () = #prng e := gNext
        in
          Word8.fromLarge (Word64.toLarge (Word64.andb (w, 0wxFF)))
        end)

  fun sleepMicros (_ : env, _ : int) : unit = ()
end
