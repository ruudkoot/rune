(* The file handles of the VM behind the readers and writers, and the
   readers and writers themselves. A handle is an int: 0 standard input,
   1 standard output, 2 standard error, the others from file_open. *)
structure RuneFile =
struct
  val zeroByte = Word8.fromInt 0

  val fileOpen = _prim "file_open" : string * int -> int option
  val fileClose = _prim "file_close" : int -> bool
  val fileWrite = _prim "file_write" : int * string -> bool
  val fileWriteChar = _prim "file_write_char" : int * char -> bool
  val fileFlush = _prim "file_flush" : int -> bool
  val fileWait = _prim "file_wait" : int -> bool
  (* the first of an array's bytes, as many as the ref says, wait to be
     written to the file: fileFlush and fileClose write them and set the ref
     to 0, and so does the VM when the run ends. The second ref is how many
     may wait before an output has to look, which the VM makes ~1 as the
     program spawns its first fiber (streamio_fn.sml) *)
  val buffer = _prim "file_buffer" : int * RuneBytes.bytes * int ref * int ref -> unit
  val fileReadVec = _prim "file_read_vec" : int * int -> string
  val fileAvail = _prim "file_avail" : int -> int
  val fileReady = _prim "file_ready" : int * int -> int
  val fileTryRead = _prim "file_try_read" : int * int -> string
  val fileTryWrite = _prim "file_try_write" : int * string -> int
  val poll = _prim "os_poll" : int list * int list * int -> int list
  val fileError = _prim "file_error" : unit -> string
  val fileErrno = _prim "file_errno" : unit -> int
  (* the descriptor of the system under a handle, which is what an iodesc is *)
  val descriptor = _prim "file_descriptor" : int -> int
  val fileTell = _prim "file_tell" : int -> int
  val fileSeek = _prim "file_seek" : int * int -> int

  val chunkSize = 4096

  fun sysError () = RuneError.SysErr (fileError (), SOME (RuneError.fromInt (fileErrno ())))
  (* what a write or a flush that said false would raise, as SOME. With
     errno 0 it has not failed: the VM has the bytes and writes them as the
     file has room, and the fiber waits here until they have gone, the others
     running meanwhile *)
  fun failed (fd : int) = if fileErrno () = 0 andalso fileWait fd then NONE else SOME (sysError ())

  (* mode: 0 read, 1 write and truncate, 2 append *)
  fun open' (function, mode) name =
    case fileOpen (name, mode) of
      SOME fd => fd
    | NONE => raise IO.Io {name = name, function = function, cause = sysError ()}

  (* "" is the end of the file, and a read that failed, which raises *)
  fun readVec fd n =
    case fileReadVec (fd, n) of
      "" => if fileErrno () = 0 then "" else raise sysError ()
    | s => s
  fun avail fd () = case fileAvail fd of ~1 => NONE | k => SOME k

  (* The entries of PrimIO that do not wait, of a reader and of a writer, and
     block, which does: where the system can tell what is ready, and NONE
     where it cannot (sys_fd_tells in runtime/sys/sys.h: Windows cannot say
     that a pipe has room). A fiber that blocks lets the others run. *)
  local
    fun entry (name, function, closed : bool ref) f x =
      if !closed then raise IO.Io {name = name, function = function, cause = IO.ClosedStream} else f x
    fun ready (fd, what) () = case fileReady (fd, what) of ~1 => raise sysError () | k => k > 0
    fun wait (fd, what) () = if ready (fd, what) () then () else ignore (poll ([descriptor fd], [what], ~1))
  in
    fun readsNB (fd, name, closed) =
      if fileReady (fd, 0) < 1 then {readVecNB = NONE, block = NONE, canInput = NONE}
      else
        {readVecNB = SOME (entry (name, "readVecNB", closed) (fn n =>
           case fileTryRead (fd, n) of
             "" => (case Int.compare (fileErrno (), 0) of
                      LESS => NONE
                    | EQUAL => SOME ""
                    | GREATER => raise sysError ())
           | s => SOME s)),
         block = SOME (entry (name, "block", closed) (wait (fd, 1))),
         canInput = SOME (entry (name, "canInput", closed) (ready (fd, 1)))}
    fun writesNB (fd, name, closed) =
      if fileReady (fd, 0) < 2 then {writeVecNB = NONE, block = NONE, canOutput = NONE}
      else
        {writeVecNB = SOME (entry (name, "writeVecNB", closed) (fn s =>
           case fileTryWrite (fd, s) of
             ~1 => if fileErrno () < 0 then NONE else raise sysError ()
           | k => SOME k)),
         block = SOME (entry (name, "block", closed) (wait (fd, 2))),
         canOutput = SOME (entry (name, "canOutput", closed) (ready (fd, 2)))}
  end

  (* The positions of a file, for its reader or its writer, when it has them
     (a regular file; a pipe or a terminal has none): bytes from the start.
     After close only getPos works, and gives the position the file had
     ("Further operations on the reader (besides close and getPos) raise").
     The second result is what close has to call first. *)
  fun positions (fd, name, closed : bool ref) =
    if fileTell fd < 0 then ({getPos = NONE, setPos = NONE, endPos = NONE, verifyPos = NONE}, fn () => ())
    else
      let
        val last = ref 0
        fun closedIo function = raise IO.Io {name = name, function = function, cause = IO.ClosedStream}
        fun tell () = case fileTell fd of ~1 => raise sysError () | p => p
        fun getPos () = if !closed then !last else tell ()
        fun setPos p =
          if !closed then closedIo "setPos"
          else if fileSeek (fd, p) < 0 then raise sysError ()
          else ()
        fun endPos () =
          if !closed then closedIo "endPos"
          else case fileAvail fd of ~1 => raise sysError () | k => tell () + k
        fun verifyPos () = if !closed then closedIo "verifyPos" else tell ()
      in
        ({getPos = SOME getPos, setPos = SOME setPos, endPos = SOME endPos, verifyPos = SOME verifyPos},
         fn () => last := (tell () handle _ => !last))
      end
  (* The VM holds what is written to a handle until it is flushed, and
     writes every file when the run ends, however it ends. A stream over a
     standard stream reports the mode the specification asks for (BLOCK_BUF,
     or LINE_BUF on a terminal) but holds nothing of its own, so that what a
     program writes through print and through a stream stays in order. A
     stream over a file the library opened holds what it buffers itself, and
     tells the VM of it (buffer), so nothing is lost either. *)
  fun writeString (fd, name) s =
    if fileWrite (fd, s) then size s else case failed fd of NONE => size s | SOME e => raise e
  (* write (fd, s): s to the file, and NONE; or what writeString would
     raise, as SOME: a stream's write that needs no handler (streamio_fn.sml) *)
  fun write (fd, s) = if fileWrite (fd, s) then NONE else failed fd
  (* the same of one character (output1), with no string made *)
  fun put (fd, c) = if fileWriteChar (fd, c) then NONE else failed fd
  (* a close or a flush that fails (the last of a buffer not written: a
     full device) raises, as a write does; the stream's layer makes it Io.
     A close that would have to wait has closed nothing yet *)
  fun close (fd : int) () =
    if fileClose fd then ()
    else if fileErrno () = 0 then (ignore (fileWait fd); close fd ())
    else raise sysError ()
  fun closeNothing () = ()
  (* what a flush would raise, as SOME *)
  fun flushed (fd : int) () = if fileFlush fd then NONE else failed fd
  fun flush (fd : int) () = case flushed fd () of NONE => () | SOME e => raise e
end
