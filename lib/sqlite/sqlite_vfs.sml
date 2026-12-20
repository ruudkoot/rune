(* file: lib/sqlite/sqlite_vfs.sml *)
(* Pluggable Virtual File System (`DiskVfs`, `MemVfs`, and Antithesis-style
   `SimVfs` deterministic crash and fault-injection simulator).

   Implements: SQLITE_VFS *)
structure SqliteVfs :> SQLITE_VFS =
struct
  datatype open_flag = datatype SqliteVfsTypes.open_flag
  datatype lock_level = datatype SqliteVfsTypes.lock_level
  datatype sync_mode = datatype SqliteVfsTypes.sync_mode
  datatype shm_lock_op = datatype SqliteVfsTypes.shm_lock_op
  datatype io_error_kind = datatype SqliteVfsTypes.io_error_kind
  exception VfsError = SqliteVfsTypes.VfsError

  val lockRank = SqliteVfsTypes.lockRank

  datatype file =
      DiskFile of SqliteVfsDisk.file
    | MemFile of SqliteVfsMem.file
    | SimFile of SqliteVfsSim.file

  datatype shm_region =
      DiskShm of SqliteVfsDisk.shm_region
    | MemShm of SqliteVfsMem.shm_region
    | SimShm of SqliteVfsSim.shm_region

  datatype vfs =
      DiskVfs
    | MemVfs of SqliteVfsMem.env
    | SimVfs of SqliteVfsSim.sim_env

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

  type sim_env = SqliteVfsSim.sim_env

  fun wrap (f : unit -> 'a) : 'a =
    f ()

  fun defaultSimConfig (seed : Word64.word) : sim_config =
    SqliteVfsSim.defaultSimConfig seed

  fun diskVfs () : vfs = DiskVfs

  fun memVfs () : vfs = MemVfs (SqliteVfsMem.newEnv ())

  fun simVfs (cfg : sim_config) : sim_env * vfs =
    let
      val e = SqliteVfsSim.simVfs cfg
    in
      (e, SimVfs e)
    end

  fun simPowerCut (e : sim_env) : unit =
    SqliteVfsSim.simPowerCut e

  fun simStats (e : sim_env) : sim_stats =
    SqliteVfsSim.simStats e

  fun simSetConfig (e : sim_env, cfg : sim_config) : unit =
    SqliteVfsSim.simSetConfig (e, cfg)

  fun simSnapshotDisk (e : sim_env) : (string * Word8Vector.vector) list =
    SqliteVfsSim.simSnapshotDisk e

  fun openFile (v : vfs, path : string, flags : open_flag list) : file =
    wrap (fn () =>
      case v of
        DiskVfs => DiskFile (SqliteVfsDisk.openFile (path, flags))
      | MemVfs e => MemFile (SqliteVfsMem.openFile (e, path, flags))
      | SimVfs e => SimFile (SqliteVfsSim.openFile (e, path, flags)))

  fun closeFile (f : file) : unit =
    wrap (fn () =>
      case f of
        DiskFile df => SqliteVfsDisk.closeFile df
      | MemFile mf => SqliteVfsMem.closeFile mf
      | SimFile sf => SqliteVfsSim.closeFile sf)

  fun readAt (f : file, offset : Position.int, len : int) : Word8Vector.vector =
    wrap (fn () =>
      case f of
        DiskFile df => SqliteVfsDisk.readAt (df, offset, len)
      | MemFile mf => SqliteVfsMem.readAt (mf, offset, len)
      | SimFile sf => SqliteVfsSim.readAt (sf, offset, len))

  fun writeAt (f : file, offset : Position.int, bytes : Word8Vector.vector) : unit =
    wrap (fn () =>
      case f of
        DiskFile df => SqliteVfsDisk.writeAt (df, offset, bytes)
      | MemFile mf => SqliteVfsMem.writeAt (mf, offset, bytes)
      | SimFile sf => SqliteVfsSim.writeAt (sf, offset, bytes))

  fun truncate (f : file, size : Position.int) : unit =
    wrap (fn () =>
      case f of
        DiskFile df => SqliteVfsDisk.truncate (df, size)
      | MemFile mf => SqliteVfsMem.truncate (mf, size)
      | SimFile sf => SqliteVfsSim.truncate (sf, size))

  fun sync (f : file, mode : sync_mode) : unit =
    wrap (fn () =>
      case f of
        DiskFile df => SqliteVfsDisk.sync (df, mode)
      | MemFile mf => SqliteVfsMem.sync (mf, mode)
      | SimFile sf => SqliteVfsSim.sync (sf, mode))

  fun fileSize (f : file) : Position.int =
    wrap (fn () =>
      case f of
        DiskFile df => SqliteVfsDisk.fileSize df
      | MemFile mf => SqliteVfsMem.fileSize mf
      | SimFile sf => SqliteVfsSim.fileSize sf)

  fun lock (f : file, level : lock_level) : bool =
    wrap (fn () =>
      case f of
        DiskFile df => SqliteVfsDisk.lock (df, level)
      | MemFile mf => SqliteVfsMem.lock (mf, level)
      | SimFile sf => SqliteVfsSim.lock (sf, level))

  fun unlock (f : file, level : lock_level) : unit =
    wrap (fn () =>
      case f of
        DiskFile df => SqliteVfsDisk.unlock (df, level)
      | MemFile mf => SqliteVfsMem.unlock (mf, level)
      | SimFile sf => SqliteVfsSim.unlock (sf, level))

  fun checkReservedLock (f : file) : bool =
    wrap (fn () =>
      case f of
        DiskFile df => SqliteVfsDisk.checkReservedLock df
      | MemFile mf => SqliteVfsMem.checkReservedLock mf
      | SimFile sf => SqliteVfsSim.checkReservedLock sf)

  fun shmMap (f : file, regionIdx : int, regionSize : int, extend : bool) : shm_region =
    wrap (fn () =>
      case f of
        DiskFile df => DiskShm (SqliteVfsDisk.shmMap (df, regionIdx, regionSize, extend))
      | MemFile mf => MemShm (SqliteVfsMem.shmMap (mf, regionIdx, regionSize, extend))
      | SimFile sf => SimShm (SqliteVfsSim.shmMap (sf, regionIdx, regionSize, extend)))

  fun shmUnmap (f : file, deleteFlag : bool) : unit =
    wrap (fn () =>
      case f of
        DiskFile df => SqliteVfsDisk.shmUnmap (df, deleteFlag)
      | MemFile mf => SqliteVfsMem.shmUnmap (mf, deleteFlag)
      | SimFile sf => SqliteVfsSim.shmUnmap (sf, deleteFlag))

  fun shmLock (f : file, offset : int, count : int, opKind : shm_lock_op) : bool =
    wrap (fn () =>
      case f of
        DiskFile df => SqliteVfsDisk.shmLock (df, offset, count, opKind)
      | MemFile mf => SqliteVfsMem.shmLock (mf, offset, count, opKind)
      | SimFile sf => SqliteVfsSim.shmLock (sf, offset, count, opKind))

  fun shmRead (r : shm_region, off : int, len : int) : Word8Vector.vector =
    wrap (fn () =>
      case r of
        DiskShm dr => SqliteVfsDisk.shmRead (dr, off, len)
      | MemShm mr => SqliteVfsMem.shmRead (mr, off, len)
      | SimShm sr => SqliteVfsSim.shmRead (sr, off, len))

  fun shmWrite (r : shm_region, off : int, bytes : Word8Vector.vector) : unit =
    wrap (fn () =>
      case r of
        DiskShm dr => SqliteVfsDisk.shmWrite (dr, off, bytes)
      | MemShm mr => SqliteVfsMem.shmWrite (mr, off, bytes)
      | SimShm sr => SqliteVfsSim.shmWrite (sr, off, bytes))

  fun shmLoad32 (r : shm_region, off : int) : Word32.word =
    wrap (fn () =>
      case r of
        DiskShm dr => SqliteVfsDisk.shmLoad32 (dr, off)
      | MemShm mr => SqliteVfsMem.shmLoad32 (mr, off)
      | SimShm sr => SqliteVfsSim.shmLoad32 (sr, off))

  fun shmStore32 (r : shm_region, off : int, w : Word32.word) : unit =
    wrap (fn () =>
      case r of
        DiskShm dr => SqliteVfsDisk.shmStore32 (dr, off, w)
      | MemShm mr => SqliteVfsMem.shmStore32 (mr, off, w)
      | SimShm sr => SqliteVfsSim.shmStore32 (sr, off, w))

  fun shmBarrier (f : file) : unit =
    wrap (fn () =>
      case f of
        DiskFile df => SqliteVfsDisk.shmBarrier df
      | MemFile mf => SqliteVfsMem.shmBarrier mf
      | SimFile sf => SqliteVfsSim.shmBarrier sf)

  fun deleteFile (v : vfs, path : string, syncDir : bool) : unit =
    wrap (fn () =>
      case v of
        DiskVfs => SqliteVfsDisk.deleteFile (path, syncDir)
      | MemVfs e => SqliteVfsMem.deleteFile (e, path, syncDir)
      | SimVfs e => SqliteVfsSim.deleteFile (e, path, syncDir))

  fun fileExists (v : vfs, path : string) : bool =
    wrap (fn () =>
      case v of
        DiskVfs => SqliteVfsDisk.fileExists path
      | MemVfs e => SqliteVfsMem.fileExists (e, path)
      | SimVfs e => SqliteVfsSim.fileExists (e, path))

  fun fullPath (v : vfs, path : string) : string =
    wrap (fn () =>
      case v of
        DiskVfs => SqliteVfsDisk.fullPath path
      | MemVfs _ => SqliteVfsMem.fullPath path
      | SimVfs _ => SqliteVfsSim.fullPath path)

  fun randomBytes (v : vfs, n : int) : Word8Vector.vector =
    wrap (fn () =>
      case v of
        DiskVfs => SqliteVfsDisk.randomBytes n
      | MemVfs e => SqliteVfsMem.randomBytes (e, n)
      | SimVfs e => SqliteVfsSim.randomBytes (e, n))

  fun sleepMicros (v : vfs, us : int) : unit =
    wrap (fn () =>
      case v of
        DiskVfs => SqliteVfsDisk.sleepMicros us
      | MemVfs e => SqliteVfsMem.sleepMicros (e, us)
      | SimVfs e => SqliteVfsSim.sleepMicros (e, us))
end
