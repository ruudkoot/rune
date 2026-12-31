(* OS.FileSys: the files themselves. Every failure raises OS.SysErr with the
   reason the system gave. *)
structure RuneFileSys =
struct
  local
    val mkdir = _prim "os_mkdir" : string -> int
    val rmdir = _prim "os_rmdir" : string -> int
    val chdir = _prim "os_chdir" : string -> int
    val getcwd = _prim "os_getcwd" : unit -> string
    val remove' = _prim "os_remove" : string -> int
    val rename' = _prim "os_rename" : string * string -> int
    val access' = _prim "os_access" : string * int * int -> int
    val fileKind = _prim "os_file_kind" : string -> int
    val linkKind = _prim "os_link_kind" : string -> int
    val fileSize' = _prim "os_file_size" : string -> int
    val modTime' = _prim "os_mod_time" : string -> int
    val setTime' = _prim "os_set_time" : string * int * int -> int
    val readLink' = _prim "os_read_link" : string -> string
    val realPath' = _prim "os_real_path" : string -> string
    val tmpName' = _prim "os_tmp_name" : unit -> string
    val fileId' = _prim "os_file_id" : string -> int list
    val openDir' = _prim "os_open_dir" : string -> int
    val readDir' = _prim "os_read_dir" : int -> string option
    val rewindDir' = _prim "os_rewind_dir" : int -> int
    val closeDir' = _prim "os_close_dir" : int -> int

    fun check r = if r < 0 then raise RuneError.lastError () else r
    fun checkUnit r = ignore (check r)
    fun checkString s = if s = "" then raise RuneError.lastError () else s
  in
    abstype dirstream = Dir of {stream : int, closed : bool ref}
    with
    fun openDir path = Dir {stream = check (openDir' path), closed = ref false}
    fun readDir (Dir {stream, closed}) =
      if !closed then raise RuneError.SysErr ("closed directory stream", NONE) else readDir' stream
    fun rewindDir (Dir {stream, closed}) =
      if !closed then raise RuneError.SysErr ("closed directory stream", NONE) else checkUnit (rewindDir' stream)
    fun closeDir (Dir {stream, closed}) =
      if RuneLock.set closed then () else checkUnit (closeDir' stream)
    end

    fun chDir path = checkUnit (chdir path)
    fun getDir () = RunePath.mkCanonical (checkString (getcwd ()))
    fun mkDir path = checkUnit (mkdir path)
    fun rmDir path = checkUnit (rmdir path)

    fun isDir path = check (fileKind path) = 1
    fun isLink path = check (linkKind path) = 2
    fun readLink path = checkString (readLink' path)

    (* "the canonical path, with no symbolic links"; "An empty path is treated
       as "."". realPath is the implementation note of the specification. *)
    fun fullPath path = RunePath.mkCanonical (checkString (realPath' (if path = "" then RunePath.currentArc else path)))
    fun realPath path =
      if RunePath.isAbsolute path then fullPath path
      else RunePath.mkRelative {path = fullPath path, relativeTo = fullPath (getDir ())}

    (* a time before 1970 is below 0, so only the smallest int is a failure *)
    fun modTime path =
      case modTime' path of
        r => if SOME r = Int.minInt then raise RuneError.lastError () else Time.fromSeconds (IntInf.fromInt r)
    fun fileSize path = Position.fromInt (check (fileSize' path))
    fun setTime (path, NONE) = checkUnit (setTime' (path, 0, 1))
      | setTime (path, SOME t) = checkUnit (setTime' (path, IntInf.toInt (Time.toSeconds t), 0))

    fun remove path = checkUnit (remove' path)
    fun rename {old, new} = checkUnit (rename' (old, new))

    datatype access_mode = A_READ | A_WRITE | A_EXEC
    fun access (path, modes) =
      let
        fun bit A_READ = 1 | bit A_WRITE = 2 | bit A_EXEC = 4
        val flags = List.foldl (fn (m, acc) => acc + (if acc div bit m mod 2 = 1 then 0 else bit m)) 0 modes
      in check (access' (path, flags, 0)) = 1 end

    (* "the full pathname of the file": TMPDIR may be a relative one *)
    fun tmpName () =
      let val name = checkString (tmpName' ())
      in if RunePath.isAbsolute name then name else RunePath.concat (getDir (), name) end

    (* A file is known by its device and inode. *)
    type file_id = int * int
    fun fileId path =
      case fileId' path of
        [device, inode] => (device, inode)
      | _ => raise RuneError.lastError ()
    (* In words, which wrap around, so that no file_id overflows. *)
    fun hash ((device, inode) : file_id) = Word.+ (Word.* (Word.fromInt device, 0w65599), Word.fromInt inode)
    fun compare ((d1, i1) : file_id, (d2, i2) : file_id) =
      case Int.compare (d1, d2) of EQUAL => Int.compare (i1, i2) | other => other
  end
end
