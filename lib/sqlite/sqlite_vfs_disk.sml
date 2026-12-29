(* file: lib/sqlite/sqlite_vfs_disk.sml *)
(* POSIX + Shm production VFS backend for lib/sqlite.
   Implements process-local (dev, ino) lock tracking to neutralize the POSIX
   fcntl close-drops-all-locks hazard and enforce intra-process lock conflict
   rules across handles for both 5-state rollback locks and -shm lock slots. *)
structure SqliteVfsDisk =
struct
  structure FS = Posix.FileSys
  structure IO = Posix.IO
  structure PE = Posix.Error
  structure PP = Posix.Process

  datatype open_flag = datatype SqliteVfsTypes.open_flag
  datatype lock_level = datatype SqliteVfsTypes.lock_level
  datatype sync_mode = datatype SqliteVfsTypes.sync_mode
  datatype shm_lock_op = datatype SqliteVfsTypes.shm_lock_op
  datatype io_error_kind = datatype SqliteVfsTypes.io_error_kind
  exception VfsError = SqliteVfsTypes.VfsError

  structure DevInoKey : ORD_KEY =
  struct
    type ord_key = SysWord.word * SysWord.word
    fun compare ((d1, i1), (d2, i2)) =
      case SysWord.compare (d1, d2) of
        EQUAL => SysWord.compare (i1, i2)
      | ord => ord
  end

  structure InodeMap = OrdMapFn (DevInoKey)

  type shm_node =
    {shmPath : string,
     shmFd : IO.file_desc,
     writable : bool,
     nRef : int ref,
     regions : (int * Shm.region) list ref,
     sharedCounts : int array,
     exclOwner : int option array}

  type inode_info =
    {key : SysWord.word * SysWord.word,
     nRef : int ref,
     nShared : int ref,
     nReserved : int ref,
     nPending : int ref,
     nExclusive : int ref,
     unusedFds : IO.file_desc list ref,
     shmNode : shm_node option ref}

  datatype file = File of
    {id : int,
     path : string,
     fd : IO.file_desc,
     readOnly : bool,
     inode : inode_info,
     lockLevel : lock_level ref,
     hasShm : bool ref,
     shmSharedBits : Word8.word ref,
     closed : bool ref}

  type shm_region = Shm.region

  val inodeTable : inode_info InodeMap.map ref = ref InodeMap.empty
  val nextHandleId : int ref = ref 1
  val fallbackPrng : Random.gen option ref = ref NONE

  val pendingByte : Position.int = Position.fromInt 1073741824
  val reservedByte : Position.int = Position.fromInt 1073741825
  val sharedFirst : Position.int = Position.fromInt 1073741826
  val sharedSize : Position.int = Position.fromInt 510
  val fullLockSpan : Position.int = Position.fromInt 512
  val shmLockBase : int = 120
  val shmDmsByte : Position.int = Position.fromInt 128

  fun allocId () : int =
    let
      val id = !nextHandleId
      val () = nextHandleId := id + 1
    in
      id
    end

  fun hasFlag (f : open_flag) (flags : open_flag list) : bool =
    List.exists (fn x => x = f) flags

  fun classifySysErr (defaultKind : io_error_kind) (msg : string, errOpt : OS.syserror option) : io_error_kind * string =
    case errOpt of
      NONE => (defaultKind, msg)
    | SOME e =>
        if e = PE.nospc orelse e = PE.fbig then (IoNoSpc, msg)
        else if e = PE.acces orelse e = PE.perm orelse e = PE.rofs then (IoAcces, msg)
        else if e = PE.again orelse e = PE.busy then (IoBusy, msg)
        else (defaultKind, OS.errorName e ^ ": " ^ msg)

  fun raiseSysErr (defaultKind : io_error_kind) (ex : exn) : 'a =
    case ex of
      OS.SysErr (msg, errOpt) =>
        let val (k, m) = classifySysErr defaultKind (msg, errOpt)
        in raise VfsError (k, m)
        end
    | VfsError _ => raise ex
    | _ => raise VfsError (defaultKind, exnMessage ex)

  val lockRank = SqliteVfsTypes.lockRank

  fun totalLocks (info : inode_info) : int =
    !(#nShared info) + !(#nReserved info) + !(#nPending info) + !(#nExclusive info)

  fun drainUnusedFds (info : inode_info) : unit =
    let
      val fds = !(#unusedFds info)
      val () = #unusedFds info := []
    in
      List.app (fn fd => IO.close fd handle OS.SysErr _ => ()) fds
    end

  fun getOrCreateInode (dev : FS.dev, ino : FS.ino) : inode_info =
    let
      val key = (FS.devToWord dev, FS.inoToWord ino)
    in
      case InodeMap.find (!inodeTable, key) of
        SOME info =>
          (infoRefInc info; info)
      | NONE =>
          let
            val info : inode_info =
              {key = key,
               nRef = ref 1,
               nShared = ref 0,
               nReserved = ref 0,
               nPending = ref 0,
               nExclusive = ref 0,
               unusedFds = ref [],
               shmNode = ref NONE}
            val () = inodeTable := InodeMap.insert (!inodeTable, key, info)
          in
            info
          end
    end
  and infoRefInc (info : inode_info) : unit =
    #nRef info := !(#nRef info) + 1

  fun trySetLk (fd : IO.file_desc, lt : IO.lock_type, start : Position.int, len : Position.int) : bool =
    let
      val fl = IO.FLock.flock {ltype = lt, whence = IO.SEEK_SET, start = start, len = len, pid = NONE}
      fun attempt () =
        (ignore (IO.setlk (fd, fl)); true)
        handle OS.SysErr (msg, errOpt) =>
          (case errOpt of
             SOME e =>
               if e = PE.intr then attempt ()
               else if e = PE.again orelse e = PE.acces orelse e = PE.busy then false
               else raise VfsError (IoLock, OS.errorName e ^ ": " ^ msg)
           | NONE => raise VfsError (IoLock, msg))
    in
      attempt ()
    end

  fun checkOsReserved (fd : IO.file_desc) : bool =
    let
      val fl = IO.FLock.flock {ltype = IO.F_WRLCK, whence = IO.SEEK_SET, start = reservedByte, len = Position.fromInt 1, pid = NONE}
      fun attempt () =
        let val res = IO.getlk (fd, fl)
        in IO.FLock.ltype res <> IO.F_UNLCK
        end
        handle OS.SysErr (msg, errOpt) =>
          (case errOpt of
             SOME e =>
               if e = PE.intr then attempt ()
               else raise VfsError (IoLock, OS.errorName e ^ ": " ^ msg)
           | NONE => raise VfsError (IoLock, msg))
    in
      attempt ()
    end

  fun fullPath (path : string) : string =
    if path = "" then ""
    else
      ((OS.FileSys.fullPath path)
       handle OS.SysErr _ =>
         let
           val {dir = d, file = f} = OS.Path.splitDirFile path
           val absDir =
             if d = "" then Posix.FileSys.getcwd ()
             else
               ((OS.FileSys.fullPath d)
                handle OS.SysErr _ =>
                  OS.Path.mkCanonical (OS.Path.mkAbsolute {path = d, relativeTo = Posix.FileSys.getcwd ()}))
         in
           if f = "" then absDir
           else OS.Path.mkCanonical (OS.Path.joinDirFile {dir = absDir, file = f})
         end)

  fun openFile (path : string, flags : open_flag list) : file =
    let
      val isRo = hasFlag ReadOnly flags andalso not (hasFlag ReadWrite flags)
      val mode = if isRo then FS.O_RDONLY else FS.O_RDWR
      val create = hasFlag Create flags
      val excl = hasFlag Exclusive flags
      val canon = fullPath path
      val perms = FS.S.flags [FS.S.irusr, FS.S.iwusr, FS.S.irgrp, FS.S.iroth]
      val fd =
        (if create then
           let val oflags = FS.O.flags (if excl then [FS.O.excl] else [])
           in FS.createf (path, mode, oflags, perms)
           end
         else
           FS.openf (path, mode, FS.O.flags []))
        handle ex => raiseSysErr (IoOther "openFile") ex
      val st =
        FS.fstat fd
        handle ex => (IO.close fd handle OS.SysErr _ => (); raiseSysErr IoFstat ex)
      val info = getOrCreateInode (FS.ST.dev st, FS.ST.ino st)
    in
      File
        {id = allocId (),
         path = canon,
         fd = fd,
         readOnly = isRo,
         inode = info,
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
    in
      if len = 0 then Word8Vector.fromList []
      else
        let
          val fd = #fd f
          val _ = IO.lseek (fd, offset, IO.SEEK_SET) handle ex => raiseSysErr IoRead ex
          fun loop (rem : int, acc : Word8Vector.vector list) : Word8Vector.vector list =
            if rem <= 0 then List.rev acc
            else
              let
                val chunk =
                  (SOME (IO.readVec (fd, rem)))
                  handle OS.SysErr (msg, errOpt) =>
                    (case errOpt of
                       SOME e =>
                         if e = PE.intr then NONE
                         else raiseSysErr IoRead (OS.SysErr (msg, errOpt))
                     | NONE => raise VfsError (IoRead, msg))
              in
                case chunk of
                  NONE => loop (rem, acc)
                | SOME v =>
                    let val got = Word8Vector.length v
                    in
                      if got = 0 then List.rev acc
                      else loop (rem - got, v :: acc)
                    end
              end
          val chunks = loop (len, [])
          val totalRead = List.foldl (fn (v, s) => s + Word8Vector.length v) 0 chunks
        in
          if totalRead = len then
            Word8Vector.concat chunks
          else
            let
              val pad = Word8Vector.tabulate (len - totalRead, fn _ => 0w0)
            in
              Word8Vector.concat (chunks @ [pad])
            end
        end
    end

  fun writeAt (fl as File f : file, offset : Position.int, bytes : Word8Vector.vector) : unit =
    let
      val () = ensureOpen (fl, IoWrite)
      val () = if #readOnly f then raise VfsError (IoAcces, "read-only file") else ()
      val () =
        if Position.< (offset, Position.fromInt 0) then
          raise VfsError (IoWrite, "negative write offset")
        else ()
      val total = Word8Vector.length bytes
    in
      if total = 0 then ()
      else
        let
          val fd = #fd f
          val _ = IO.lseek (fd, offset, IO.SEEK_SET) handle ex => raiseSysErr IoWrite ex
          fun loop (pos : int) : unit =
            if pos >= total then ()
            else
              let
                val sl = Word8VectorSlice.slice (bytes, pos, NONE)
                val wrote =
                  (SOME (IO.writeVec (fd, sl)))
                  handle OS.SysErr (msg, errOpt) =>
                    (case errOpt of
                       SOME e =>
                         if e = PE.intr then NONE
                         else raiseSysErr IoWrite (OS.SysErr (msg, errOpt))
                     | NONE => raise VfsError (IoWrite, msg))
              in
                case wrote of
                  NONE => loop pos
                | SOME 0 => raise VfsError (IoWrite, "short write")
                | SOME n => loop (pos + n)
              end
        in
          loop 0
        end
    end

  fun truncate (fl as File f : file, size : Position.int) : unit =
    let
      val () = ensureOpen (fl, IoTruncate)
      val () = if #readOnly f then raise VfsError (IoAcces, "read-only file") else ()
      val () =
        if Position.< (size, Position.fromInt 0) then
          raise VfsError (IoTruncate, "negative truncate size")
        else ()
      fun attempt () =
        FS.ftruncate (#fd f, size)
        handle OS.SysErr (msg, errOpt) =>
          (case errOpt of
             SOME e =>
               if e = PE.intr then attempt ()
               else raiseSysErr IoTruncate (OS.SysErr (msg, errOpt))
           | NONE => raise VfsError (IoTruncate, msg))
    in
      attempt ()
    end

  fun sync (fl as File f : file, _ : sync_mode) : unit =
    let
      val () = ensureOpen (fl, IoFsync)
      fun attempt () =
        IO.fsync (#fd f)
        handle OS.SysErr (msg, errOpt) =>
          (case errOpt of
             SOME e =>
               if e = PE.intr then attempt ()
               else raiseSysErr IoFsync (OS.SysErr (msg, errOpt))
           | NONE => raise VfsError (IoFsync, msg))
    in
      attempt ()
    end

  fun fileSize (fl as File f : file) : Position.int =
    let
      val () = ensureOpen (fl, IoFstat)
      val st = FS.fstat (#fd f) handle ex => raiseSysErr IoFstat ex
    in
      FS.ST.size st
    end

  fun decLockCount (info : inode_info, lvl : lock_level) : unit =
    case lvl of
      LockNone => ()
    | LockShared => #nShared info := !(#nShared info) - 1
    | LockReserved => #nReserved info := !(#nReserved info) - 1
    | LockPending => #nPending info := !(#nPending info) - 1
    | LockExclusive => #nExclusive info := !(#nExclusive info) - 1

  fun incLockCount (info : inode_info, lvl : lock_level) : unit =
    case lvl of
      LockNone => ()
    | LockShared => #nShared info := !(#nShared info) + 1
    | LockReserved => #nReserved info := !(#nReserved info) + 1
    | LockPending => #nPending info := !(#nPending info) + 1
    | LockExclusive => #nExclusive info := !(#nExclusive info) + 1

  fun lock (fl as File f : file, target : lock_level) : bool =
    let
      val () = ensureOpen (fl, IoLock)
      val () =
        if #readOnly f andalso lockRank target >= lockRank LockReserved then
          raise VfsError (IoAcces, "cannot acquire write lock on read-only file")
        else ()
      val cur = !(#lockLevel f)
      val info = #inode f
      val fd = #fd f
      val one = Position.fromInt 1
    in
      if lockRank target <= lockRank cur then true
      else if cur = LockNone then
        (* Acquire LockShared first *)
        if !(#nPending info) > 0 orelse !(#nExclusive info) > 0 then
          false
        else
          let
            val okShared =
              if totalLocks info > 0 then
                true
              else
                if not (trySetLk (fd, IO.F_RDLCK, pendingByte, one)) then false
                else
                  let
                    val gotS = trySetLk (fd, IO.F_RDLCK, sharedFirst, sharedSize)
                    val () = ignore (trySetLk (fd, IO.F_UNLCK, pendingByte, one))
                  in
                    gotS
                  end
          in
            if not okShared then false
            else
              let
                val () = incLockCount (info, LockShared)
                val () = #lockLevel f := LockShared
              in
                if target = LockShared then true
                else
                  let val okNext = lock (fl, target)
                  in
                    if okNext then true
                    else (unlock (fl, LockNone); false)
                  end
              end
          end
      else
        (* cur >= LockShared *)
        case target of
          LockNone => true
        | LockShared => true
        | LockReserved =>
            if !(#nReserved info) > 0 orelse !(#nPending info) > 0 orelse !(#nExclusive info) > 0 then
              false
            else if trySetLk (fd, IO.F_WRLCK, reservedByte, one) then
              (decLockCount (info, cur);
               incLockCount (info, LockReserved);
               #lockLevel f := LockReserved;
               true)
            else false
        | LockPending =>
            let
              val conflict =
                (if cur = LockReserved then false else !(#nReserved info) > 0)
                orelse !(#nPending info) > 0
                orelse !(#nExclusive info) > 0
            in
              if conflict then false
              else if trySetLk (fd, IO.F_WRLCK, pendingByte, one) then
                (decLockCount (info, cur);
                 incLockCount (info, LockPending);
                 #lockLevel f := LockPending;
                 true)
              else false
            end
        | LockExclusive =>
            let
              val gotPending =
                if cur = LockPending then true
                else lock (fl, LockPending)
            in
              if not gotPending then false
              else
                (* Now cur is LockPending; check if any other handle holds Shared/Reserved/Exclusive *)
                if !(#nShared info) > 0 orelse !(#nReserved info) > 0 orelse !(#nExclusive info) > 0 then
                  false
                else if trySetLk (fd, IO.F_WRLCK, sharedFirst, sharedSize) then
                  (decLockCount (info, LockPending);
                   incLockCount (info, LockExclusive);
                   #lockLevel f := LockExclusive;
                   true)
                else
                  false
            end
    end

  and unlock (fl as File f : file, target : lock_level) : unit =
    let
      val () = ensureOpen (fl, IoLock)
      val cur = !(#lockLevel f)
      val info = #inode f
      val fd = #fd f
      val two = Position.fromInt 2
    in
      if lockRank cur <= lockRank target then ()
      else
        case target of
          LockExclusive => ()
        | LockPending =>
            (if cur = LockExclusive then
               (ignore (trySetLk (fd, IO.F_RDLCK, sharedFirst, sharedSize));
                decLockCount (info, LockExclusive);
                incLockCount (info, LockPending);
                #lockLevel f := LockPending)
             else ())
        | LockReserved =>
            (if cur = LockExclusive then
               (ignore (trySetLk (fd, IO.F_RDLCK, sharedFirst, sharedSize));
                ignore (trySetLk (fd, IO.F_WRLCK, reservedByte, Position.fromInt 1));
                ignore (trySetLk (fd, IO.F_UNLCK, pendingByte, Position.fromInt 1));
                decLockCount (info, LockExclusive);
                incLockCount (info, LockReserved);
                #lockLevel f := LockReserved)
             else if cur = LockPending then
               (ignore (trySetLk (fd, IO.F_WRLCK, reservedByte, Position.fromInt 1));
                ignore (trySetLk (fd, IO.F_UNLCK, pendingByte, Position.fromInt 1));
                decLockCount (info, LockPending);
                incLockCount (info, LockReserved);
                #lockLevel f := LockReserved)
             else ())
        | LockShared =>
            (if cur = LockExclusive then
               (ignore (trySetLk (fd, IO.F_RDLCK, sharedFirst, sharedSize));
                ignore (trySetLk (fd, IO.F_UNLCK, pendingByte, two)))
             else
               ignore (trySetLk (fd, IO.F_UNLCK, pendingByte, two));
             decLockCount (info, cur);
             incLockCount (info, LockShared);
             #lockLevel f := LockShared)
        | LockNone =>
            let
              val () = decLockCount (info, cur)
              val () = #lockLevel f := LockNone
              val () =
                if totalLocks info = 0 then
                  (ignore (trySetLk (fd, IO.F_UNLCK, pendingByte, fullLockSpan));
                   drainUnusedFds info)
                else if cur = LockReserved orelse cur = LockPending then
                  ignore (trySetLk (fd, IO.F_UNLCK, pendingByte, two))
                else if cur = LockExclusive then
                  (ignore (trySetLk (fd, IO.F_RDLCK, sharedFirst, sharedSize));
                   ignore (trySetLk (fd, IO.F_UNLCK, pendingByte, two)))
                else ()
            in
              ()
            end
    end

  fun checkReservedLock (fl as File f : file) : bool =
    let
      val () = ensureOpen (fl, IoLock)
      val info = #inode f
    in
      if !(#nReserved info) > 0 orelse !(#nPending info) > 0 orelse !(#nExclusive info) > 0 then
        true
      else
        checkOsReserved (#fd f)
    end

  fun bitSet (mask : Word8.word, idx : int) : bool =
    Word8.andb (mask, Word8.<< (0w1, Word.fromInt idx)) <> 0w0

  fun setBit (mask : Word8.word, idx : int) : Word8.word =
    Word8.orb (mask, Word8.<< (0w1, Word.fromInt idx))

  fun clearBit (mask : Word8.word, idx : int) : Word8.word =
    Word8.andb (mask, Word8.notb (Word8.<< (0w1, Word.fromInt idx)))

  fun trySetLkShm (fd : IO.file_desc, lt : IO.lock_type, start : Position.int, len : Position.int) : bool =
    let
      val fl = IO.FLock.flock {ltype = lt, whence = IO.SEEK_SET, start = start, len = len, pid = NONE}
      fun attempt () =
        (ignore (IO.setlk (fd, fl)); true)
        handle OS.SysErr (msg, errOpt) =>
          (case errOpt of
             SOME e =>
               if e = PE.intr then attempt ()
               else if e = PE.again orelse e = PE.acces orelse e = PE.busy then false
               else raise VfsError (IoShmLock, OS.errorName e ^ ": " ^ msg)
           | NONE => raise VfsError (IoShmLock, msg))
    in
      attempt ()
    end

  fun releaseAllShmLocks (File f : file, node : shm_node) : unit =
    let
      val fid = #id f
      val shmFd = #shmFd node
      fun loop i =
        if i >= 8 then ()
        else
          let
            val () =
              if bitSet (!(#shmSharedBits f), i) then
                let
                  val () = #shmSharedBits f := clearBit (!(#shmSharedBits f), i)
                  val c = Array.sub (#sharedCounts node, i) - 1
                  val () = Array.update (#sharedCounts node, i, c)
                in
                  if c = 0 andalso Array.sub (#exclOwner node, i) = NONE then
                    ignore (trySetLkShm (shmFd, IO.F_UNLCK, Position.fromInt (shmLockBase + i), Position.fromInt 1))
                  else ()
                end
              else ()
            val () =
              if Array.sub (#exclOwner node, i) = SOME fid then
                (Array.update (#exclOwner node, i, NONE);
                 if Array.sub (#sharedCounts node, i) = 0 then
                   ignore (trySetLkShm (shmFd, IO.F_UNLCK, Position.fromInt (shmLockBase + i), Position.fromInt 1))
                 else ())
              else ()
          in
            loop (i + 1)
          end
    in
      loop 0
    end

  fun openShmNode (File f : file, extend : bool) : shm_node =
    let
      val info = #inode f
    in
      case !(#shmNode info) of
        SOME node => node
      | NONE =>
          let
            val shmPath = #path f ^ "-shm"
            val perms = FS.S.flags [FS.S.irusr, FS.S.iwusr, FS.S.irgrp, FS.S.iroth]
            val (shmFd, canWrite) =
              if #readOnly f then
                ((FS.openf (shmPath, FS.O_RDWR, FS.O.flags []), true)
                 handle OS.SysErr (msg, errOpt) =>
                   (case errOpt of
                      SOME e =>
                        if e = PE.acces orelse e = PE.rofs then
                          ((FS.openf (shmPath, FS.O_RDONLY, FS.O.flags []), false)
                           handle ex => raiseSysErr IoShmMap ex)
                        else if e = PE.noent then
                          raise VfsError (IoShmMap, "shm file does not exist: " ^ shmPath)
                        else
                          raise VfsError (IoShmMap, OS.errorName e ^ ": " ^ msg)
                    | NONE => raise VfsError (IoShmMap, msg)))
              else if extend then
                ((FS.createf (shmPath, FS.O_RDWR, FS.O.flags [], perms), true)
                 handle ex => raiseSysErr IoShmMap ex)
              else
                ((FS.openf (shmPath, FS.O_RDWR, FS.O.flags []), true)
                 handle ex => raiseSysErr IoShmMap ex)
            (* Dead-man switch protocol on byte 128 *)
            val () =
              (if canWrite then
                 let
                   val gotW = trySetLkShm (shmFd, IO.F_WRLCK, shmDmsByte, Position.fromInt 1)
                 in
                   if gotW then
                     (FS.ftruncate (shmFd, Position.fromInt 0);
                      ignore (trySetLkShm (shmFd, IO.F_RDLCK, shmDmsByte, Position.fromInt 1)))
                   else
                     ignore (trySetLkShm (shmFd, IO.F_RDLCK, shmDmsByte, Position.fromInt 1))
                 end
               else
                 ignore (trySetLkShm (shmFd, IO.F_RDLCK, shmDmsByte, Position.fromInt 1)))
              handle ex => (IO.close shmFd handle OS.SysErr _ => (); raiseSysErr IoShmMap ex)
            val node : shm_node =
              {shmPath = shmPath,
               shmFd = shmFd,
               writable = canWrite,
               nRef = ref 0,
               regions = ref [],
               sharedCounts = Array.array (8, 0),
               exclOwner = Array.array (8, NONE)}
            val () = #shmNode info := SOME node
          in
            node
          end
    end

  fun shmMap (fl as File f : file, regionIdx : int, regionSize : int, extend : bool) : shm_region =
    let
      val () = ensureOpen (fl, IoShmMap)
      val () =
        if regionIdx < 0 orelse regionSize <= 0 then
          raise VfsError (IoShmMap, "invalid region index or size")
        else ()
      val offPos =
        Position.* (Position.fromInt regionIdx, Position.fromInt regionSize)
        handle Overflow => raise VfsError (IoShmMap, "shm region offset overflow")
      val needed =
        Position.+ (offPos, Position.fromInt regionSize)
        handle Overflow => raise VfsError (IoShmMap, "shm region size overflow")
      val node = openShmNode (fl, extend)
      fun cleanupIfUnused () =
        if !(#nRef node) <= 0 andalso null (!(#regions node)) then
          (IO.close (#shmFd node) handle OS.SysErr _ => ();
           #shmNode (#inode f) := NONE)
        else ()
      fun findReg [] = NONE
        | findReg ((idx, reg) :: rest) = if idx = regionIdx then SOME reg else findReg rest
      val reg =
        (case findReg (!(#regions node)) of
           SOME r => r
         | NONE =>
             let
               val st = FS.fstat (#shmFd node) handle ex => raiseSysErr IoShmMap ex
               val curSize = FS.ST.size st
               val () =
                 if Position.< (curSize, needed) then
                   if not extend then
                     raise VfsError (IoShmMap, "shm file shorter than requested region")
                   else if not (#writable node) then
                     raise VfsError (IoShmMap, "cannot extend read-only shm file")
                   else
                     (FS.ftruncate (#shmFd node, needed) handle ex => raiseSysErr IoShmMap ex)
                 else ()
               val fdInt = SysWord.toInt (FS.fdToWord (#shmFd node))
               val r =
                 Shm.map {fd = fdInt, offset = offPos, length = regionSize, writable = #writable node}
                 handle ex => raiseSysErr IoShmMap ex
               val () = #regions node := (regionIdx, r) :: !(#regions node)
             in
               r
             end)
        handle ex => (cleanupIfUnused (); raise ex)
      val () =
        if not (!(#hasShm f)) then
          (#hasShm f := true; #nRef node := !(#nRef node) + 1)
        else ()
    in
      reg
    end

  fun shmUnmap (fl as File f : file, deleteFlag : bool) : unit =
    let
      val info = #inode f
    in
      if not (!(#hasShm f)) then ()
      else
        (case !(#shmNode info) of
           NONE => #hasShm f := false
         | SOME node =>
             let
               val () = releaseAllShmLocks (fl, node)
               val () = #hasShm f := false
               val rem = !(#nRef node) - 1
               val () = #nRef node := rem
             in
               if rem <= 0 then
                 (List.app (fn (_, reg) => Shm.unmap reg handle _ => ()) (!(#regions node));
                  #regions node := [];
                  ignore (trySetLkShm (#shmFd node, IO.F_UNLCK, Position.fromInt shmLockBase, Position.fromInt 9));
                  IO.close (#shmFd node) handle OS.SysErr _ => ();
                  #shmNode info := NONE;
                  if deleteFlag then
                    (FS.unlink (#shmPath node) handle OS.SysErr _ => ())
                  else ())
               else ()
             end)
    end

  fun shmLock (fl as File f : file, offset : int, count : int, opKind : shm_lock_op) : bool =
    let
      val () = ensureOpen (fl, IoShmLock)
      val () =
        if offset < 0 orelse count <= 0 orelse offset + count > 8 then
          raise VfsError (IoShmLock, "shmLock slot range out of bounds")
        else ()
      val info = #inode f
      val fid = #id f
    in
      case !(#shmNode info) of
        NONE =>
          (case opKind of
             ShmUnlockShared => true
           | ShmUnlockExclusive => true
           | _ => raise VfsError (IoShmLock, "shm is not mapped"))
      | SOME node =>
          let
            val shmFd = #shmFd node
          in
            case opKind of
              ShmLockShared =>
                let
                  fun hasConflict i =
                    if i >= offset + count then false
                    else
                      case Array.sub (#exclOwner node, i) of
                        SOME _ => true
                      | NONE => hasConflict (i + 1)
                in
                  if hasConflict offset then false
                  else
                    let
                      fun rollbackSlots acquired =
                        List.app (fn j =>
                          ignore (trySetLkShm (shmFd, IO.F_UNLCK, Position.fromInt (shmLockBase + j), Position.fromInt 1))
                          handle VfsError _ => ()) acquired
                      fun acquireSlots (i, acquired) =
                        if i >= offset + count then SOME acquired
                        else if bitSet (!(#shmSharedBits f), i) then
                          acquireSlots (i + 1, acquired)
                        else if Array.sub (#sharedCounts node, i) > 0 then
                          acquireSlots (i + 1, acquired)
                        else
                          let
                            val ok =
                              trySetLkShm (shmFd, IO.F_RDLCK, Position.fromInt (shmLockBase + i), Position.fromInt 1)
                              handle ex => (rollbackSlots acquired; raise ex)
                          in
                            if ok then acquireSlots (i + 1, i :: acquired)
                            else (rollbackSlots acquired; NONE)
                          end
                    in
                      case acquireSlots (offset, []) of
                        NONE => false
                      | SOME _ =>
                          let
                            fun mark i =
                              if i >= offset + count then ()
                              else
                                (if not (bitSet (!(#shmSharedBits f), i)) then
                                   (#shmSharedBits f := setBit (!(#shmSharedBits f), i);
                                    Array.update (#sharedCounts node, i, Array.sub (#sharedCounts node, i) + 1))
                                 else ();
                                 mark (i + 1))
                          in
                            mark offset;
                            true
                          end
                    end
                end
            | ShmLockExclusive =>
                let
                  fun hasConflict i =
                    if i >= offset + count then false
                    else if Array.sub (#sharedCounts node, i) > 0 then true
                    else
                      case Array.sub (#exclOwner node, i) of
                        SOME owner => if owner <> fid then true else hasConflict (i + 1)
                      | NONE => hasConflict (i + 1)
                in
                  if hasConflict offset then false
                  else if trySetLkShm (shmFd, IO.F_WRLCK, Position.fromInt (shmLockBase + offset), Position.fromInt count) then
                    let
                      fun mark i =
                        if i >= offset + count then ()
                        else (Array.update (#exclOwner node, i, SOME fid); mark (i + 1))
                    in
                      mark offset;
                      true
                    end
                  else false
                end
            | ShmUnlockShared =>
                let
                  fun rel i =
                    if i >= offset + count then ()
                    else
                      (if bitSet (!(#shmSharedBits f), i) then
                         let
                           val () = #shmSharedBits f := clearBit (!(#shmSharedBits f), i)
                           val c = Array.sub (#sharedCounts node, i) - 1
                           val () = Array.update (#sharedCounts node, i, c)
                         in
                           if c = 0 andalso Array.sub (#exclOwner node, i) = NONE then
                             ignore (trySetLkShm (shmFd, IO.F_UNLCK, Position.fromInt (shmLockBase + i), Position.fromInt 1))
                           else ()
                         end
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
                      (if Array.sub (#exclOwner node, i) = SOME fid then
                         (Array.update (#exclOwner node, i, NONE);
                          if Array.sub (#sharedCounts node, i) = 0 then
                            ignore (trySetLkShm (shmFd, IO.F_UNLCK, Position.fromInt (shmLockBase + i), Position.fromInt 1))
                          else ())
                       else ();
                       rel (i + 1))
                in
                  rel offset;
                  true
                end
          end
    end

  fun shmRead (r : shm_region, off : int, len : int) : Word8Vector.vector =
    Shm.read (r, off, len)
    handle Shm.Closed => raise VfsError (IoShmMap, "shm region closed")
         | Subscript => raise VfsError (IoShmMap, "shmRead out of bounds")

  fun shmWrite (r : shm_region, off : int, bytes : Word8Vector.vector) : unit =
    Shm.write (r, off, bytes)
    handle Shm.Closed => raise VfsError (IoShmMap, "shm region closed")
         | Shm.ReadOnly => raise VfsError (IoAcces, "shm region is read-only")
         | Subscript => raise VfsError (IoShmMap, "shmWrite out of bounds")

  fun shmLoad32 (r : shm_region, off : int) : Word32.word =
    Shm.load32 (r, off)
    handle Shm.Closed => raise VfsError (IoShmMap, "shm region closed")
         | Domain => raise VfsError (IoShmMap, "shmLoad32 unaligned offset")
         | Subscript => raise VfsError (IoShmMap, "shmLoad32 out of bounds")

  fun shmStore32 (r : shm_region, off : int, w : Word32.word) : unit =
    Shm.store32 (r, off, w)
    handle Shm.Closed => raise VfsError (IoShmMap, "shm region closed")
         | Shm.ReadOnly => raise VfsError (IoAcces, "shm region is read-only")
         | Domain => raise VfsError (IoShmMap, "shmStore32 unaligned offset")
         | Subscript => raise VfsError (IoShmMap, "shmStore32 out of bounds")

  fun shmBarrier (fl : file) : unit =
    let
      val () = ensureOpen (fl, IoShmMap)
    in
      Shm.fence ()
    end

  fun closeFile (fl as File f : file) : unit =
    if !(#closed f) then ()
    else
      let
        val info = #inode f
        val () = if !(#hasShm f) then (shmUnmap (fl, false) handle VfsError _ => ()) else ()
        val () = (unlock (fl, LockNone) handle VfsError _ => ())
        val () = #closed f := true
        val remRefs = !(#nRef info) - 1
        val () = #nRef info := remRefs
      in
        if totalLocks info > 0 then
          #unusedFds info := #fd f :: !(#unusedFds info)
        else
          (drainUnusedFds info;
           IO.close (#fd f) handle OS.SysErr _ => ();
           if remRefs <= 0 then
             inodeTable := InodeMap.remove (!inodeTable, #key info)
           else ())
      end

  fun syncParentDir (path : string) : unit =
    let
      val dir = OS.Path.dir path
      val targetDir = if dir = "" then "." else dir
      val dirFdOpt =
        (SOME (FS.openf (targetDir, FS.O_RDONLY, FS.O.flags [])))
        handle OS.SysErr (msg, errOpt) =>
          (case errOpt of
             SOME e =>
               if e = PE.inval orelse e = PE.isdir orelse e = PE.notsup orelse e = PE.acces orelse e = PE.rofs then
                 NONE
               else raise VfsError (IoDirFsync, OS.errorName e ^ ": " ^ msg)
           | NONE => raise VfsError (IoDirFsync, msg))
    in
      case dirFdOpt of
        NONE => ()
      | SOME dfd =>
          let
            val syncRes =
              (IO.fsync dfd; NONE)
              handle OS.SysErr (msg, errOpt) =>
                (case errOpt of
                   SOME e =>
                     if e = PE.inval orelse e = PE.isdir orelse e = PE.notsup orelse e = PE.badf orelse e = PE.rofs then
                       NONE
                     else SOME (IoDirFsync, OS.errorName e ^ ": " ^ msg)
                 | NONE => SOME (IoDirFsync, msg))
            val () = IO.close dfd handle OS.SysErr _ => ()
          in
            case syncRes of
              NONE => ()
            | SOME err => raise VfsError err
          end
    end

  fun deleteFile (path : string, syncDir : bool) : unit =
    let
      val () = FS.unlink path handle ex => raiseSysErr (IoOther "deleteFile") ex
    in
      if syncDir then syncParentDir path else ()
    end

  fun fileExists (path : string) : bool =
    FS.access (path, [])
    handle OS.SysErr _ => false

  fun randomBytes (n : int) : Word8Vector.vector =
    if n < 0 then raise VfsError (IoOther "randomBytes", "negative byte count")
    else if n = 0 then Word8Vector.fromList []
    else
      let
        val devOpt =
          (SOME (FS.openf ("/dev/urandom", FS.O_RDONLY, FS.O.flags [])))
          handle OS.SysErr _ => NONE
      in
        case devOpt of
          SOME fd =>
            let
              fun readAll (rem, acc) =
                if rem <= 0 then Word8Vector.concat (List.rev acc)
                else
                  let
                    val vOpt =
                      (SOME (IO.readVec (fd, rem)))
                      handle OS.SysErr (_, SOME e) =>
                        if e = PE.intr then NONE
                        else raise OS.SysErr ("urandom", SOME e)
                  in
                    case vOpt of
                      NONE => readAll (rem, acc)
                    | SOME v =>
                        if Word8Vector.length v = 0 then
                          Word8Vector.concat (List.rev acc)
                        else
                          readAll (rem - Word8Vector.length v, v :: acc)
                  end
              val res =
                (SOME (readAll (n, [])))
                handle OS.SysErr _ => NONE
              val () = IO.close fd handle OS.SysErr _ => ()
            in
              case res of
                SOME v =>
                  if Word8Vector.length v = n then v
                  else randomBytesFallback n
              | NONE => randomBytesFallback n
            end
        | NONE => randomBytesFallback n
      end

  and randomBytesFallback (n : int) : Word8Vector.vector =
    let
      val g0 =
        case !fallbackPrng of
          SOME g => g
        | NONE => Random.fromEntropy ()
      val gRef = ref g0
      val v = Word8Vector.tabulate (n, fn _ =>
        let
          val (w, gNext) = Random.word64 (!gRef)
          val () = gRef := gNext
        in
          Word8.fromLarge (Word64.toLarge (Word64.andb (w, 0wxFF)))
        end)
      val () = fallbackPrng := SOME (!gRef)
    in
      v
    end

  fun sleepMicros (us : int) : unit =
    if us <= 0 then ()
    else ignore (PP.sleep (Time.fromMicroseconds (LargeInt.fromInt us)))
end
