(* A program that runs beside this one with a pipe each way, as Unix.execute
   and Windows.execute start it, and the streams over our ends of the two.

   A pipe's end has one owner, whether a stream was made over it or not: what
   closes it, the stream or the end of the process, says so in inClosed or
   outClosed, and nothing touches the descriptor afterwards, whose number may
   be another file's by then. *)
structure RuneChild =
struct
  datatype child =
    Child of {infd : Posix.FileSys.file_desc,      (* its output, which we read *)
              outfd : Posix.FileSys.file_desc,     (* its input, which we write *)
              inClosed : bool ref, outClosed : bool ref,
              textIn : TextIO.instream option ref, textOut : TextIO.outstream option ref,
              binIn : BinIO.instream option ref, binOut : BinIO.outstream option ref}

  (* start spawn: spawn is given the descriptors that are to be the child's 0,
     1 and 2 (~1: ours), and gives its number, or a negative one where it could
     not be started. Our ends are closed in every program started later, so
     that this child sees the end of its input when we close ours. Whatever
     fails, no end stays open. *)
  fun start (spawn : int list -> int) =
    let
      fun number fd = SysWord.toInt (Posix.FileSys.fdToWord fd)
      fun close fd = Posix.IO.close fd handle OS.SysErr _ => ()
      fun undone (fds, e) = (List.app close fds; raise e)
      val {infd = read, outfd = itsOutput} = Posix.IO.pipe ()
      val {infd = itsInput, outfd = write} = Posix.IO.pipe () handle e => undone ([read, itsOutput], e)
      val pid =
        (Posix.IO.setfd (read, Posix.IO.FD.cloexec);
         Posix.IO.setfd (write, Posix.IO.FD.cloexec);
         let val pid = spawn [number itsInput, number itsOutput, ~1]
         in if pid < 0 then raise RuneError.lastError () else pid end)
        handle e => undone ([read, itsOutput, itsInput, write], e)
    in
      close itsOutput; close itsInput;
      (pid, Child {infd = read, outfd = write, inClosed = ref false, outClosed = ref false,
                   textIn = ref NONE, textOut = ref NONE, binIn = ref NONE, binOut = ref NONE})
    end

  (* what r keeps, made where nobody has yet, and closed at once where the
     pipe's end is: two fibers that ask at once get the same *)
  fun kept (r, closed, close, make) =
    case !r of
      SOME s => s
    | NONE =>
        let val s = make ()
        in
          if !closed then close s else ();
          RuneLock.change (r, fn NONE => (SOME s, s) | was as SOME s' => (was, s'))
        end

  fun reads fd = {fd = fd, name = "<process>", initBlkMode = true}
  fun writes fd = {fd = fd, name = "<process>", initBlkMode = true, appendMode = false, chunkSize = 4096}
  fun textInstreamOf (Child {infd, inClosed, textIn, ...}) =
    kept (textIn, inClosed, TextIO.closeIn, fn () =>
      TextIO.mkInstream (TextIO.StreamIO.mkInstream (Posix.IO.textReader inClosed (reads infd), "")))
  fun textOutstreamOf (Child {outfd, outClosed, textOut, ...}) =
    kept (textOut, outClosed, TextIO.closeOut, fn () =>
      TextIO.mkOutstream (TextIO.StreamIO.mkOutstream (Posix.IO.textWriter outClosed (writes outfd), IO.NO_BUF)))
  fun binInstreamOf (Child {infd, inClosed, binIn, ...}) =
    kept (binIn, inClosed, BinIO.closeIn, fn () =>
      BinIO.mkInstream (BinIO.StreamIO.mkInstream (Posix.IO.binReader inClosed (reads infd), Word8Vector.fromList [])))
  fun binOutstreamOf (Child {outfd, outClosed, binOut, ...}) =
    kept (binOut, outClosed, BinIO.closeOut, fn () =>
      BinIO.mkOutstream (BinIO.StreamIO.mkOutstream (Posix.IO.binWriter outClosed (writes outfd), IO.NO_BUF)))

  (* the streams that were made, what they hold written first, and the ends *)
  fun close (Child {infd, outfd, inClosed, outClosed, textIn, textOut, binIn, binOut}) =
    let fun tried f = f () handle _ => ()
    in
      tried (fn () => Option.app TextIO.closeOut (!textOut));
      tried (fn () => Option.app BinIO.closeOut (!binOut));
      tried (fn () => Posix.IO.closing (outfd, outClosed));
      tried (fn () => Option.app TextIO.closeIn (!textIn));
      tried (fn () => Option.app BinIO.closeIn (!binIn));
      tried (fn () => Posix.IO.closing (infd, inClosed))
    end
end
