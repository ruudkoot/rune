(* Portable bounded file reads, crash-atomic file replacement, directory
   helpers, and seekable in-place R/W patching over the Standard ML Basis Library.

   Implements: FILE_IO *)
structure FileIo :> FILE_IO =
struct
  exception FileTooLarge of {path : string, limit : IntInf.int}

  type patch_file = {
    path : string,
    fd : Posix.IO.file_desc,
    closed : bool ref
  }

  val zero : IntInf.int = IntInf.fromInt 0
  val one : IntInf.int = IntInf.fromInt 1
  val chunkSize : int = 65536

  val atomicSeq : IntInf.int ref = ref zero

  fun ioErr (name : string, fnName : string, cause : exn) : 'a =
    raise IO.Io {name = name, function = fnName, cause = cause}

  fun readBytes (path : string) : Word8Vector.vector =
    let
      val ins = BinIO.openIn path
    in
      (BinIO.inputAll ins before BinIO.closeIn ins)
      handle e => ((BinIO.closeIn ins handle _ => ()); raise e)
    end

  fun readBytesBounded (maxBytes : IntInf.int, path : string) : Word8Vector.vector =
    if IntInf.< (maxBytes, zero) then raise Domain
    else
      let
        val ins = BinIO.openIn path
        fun concatRev acc =
          case acc of
            [] => Word8Vector.fromList []
          | [single] => single
          | xs => Word8Vector.concat (List.rev xs)
        fun loop (total : IntInf.int, acc : Word8Vector.vector list) : Word8Vector.vector =
          let
            val chunk = BinIO.inputN (ins, chunkSize)
            val n = Word8Vector.length chunk
          in
            if n = 0 then concatRev acc
            else
              let
                val nextTotal = IntInf.+ (total, IntInf.fromInt n)
              in
                if IntInf.> (nextTotal, maxBytes) then
                  raise FileTooLarge {path = path, limit = maxBytes}
                else
                  loop (nextTotal, chunk :: acc)
              end
          end
      in
        (loop (zero, []) before BinIO.closeIn ins)
        handle e => ((BinIO.closeIn ins handle _ => ()); raise e)
      end

  fun readPrefixBytes (maxBytes : int, path : string) : Word8Vector.vector =
    if maxBytes < 0 then raise Domain
    else
      let
        val ins = BinIO.openIn path
        fun concatRev acc =
          case acc of
            [] => Word8Vector.fromList []
          | [single] => single
          | xs => Word8Vector.concat (List.rev xs)
        fun loop (rem : int, acc : Word8Vector.vector list) : Word8Vector.vector =
          if rem <= 0 then concatRev acc
          else
            let
              val want = Int.min (rem, chunkSize)
              val chunk = BinIO.inputN (ins, want)
              val n = Word8Vector.length chunk
            in
              if n = 0 then concatRev acc
              else loop (rem - n, chunk :: acc)
            end
      in
        (loop (maxBytes, []) before BinIO.closeIn ins)
        handle e => ((BinIO.closeIn ins handle _ => ()); raise e)
      end

  fun readText (path : string) : string =
    let
      val ins = TextIO.openIn path
    in
      (TextIO.inputAll ins before TextIO.closeIn ins)
      handle e => ((TextIO.closeIn ins handle _ => ()); raise e)
    end

  fun readTextBounded (maxBytes : IntInf.int, path : string) : string =
    if IntInf.< (maxBytes, zero) then raise Domain
    else
      let
        val ins = TextIO.openIn path
        fun concatRev acc =
          case acc of
            [] => ""
          | [single] => single
          | xs => String.concat (List.rev xs)
        fun loop (total : IntInf.int, acc : string list) : string =
          let
            val chunk = TextIO.inputN (ins, chunkSize)
            val n = String.size chunk
          in
            if n = 0 then concatRev acc
            else
              let
                val nextTotal = IntInf.+ (total, IntInf.fromInt n)
              in
                if IntInf.> (nextTotal, maxBytes) then
                  raise FileTooLarge {path = path, limit = maxBytes}
                else
                  loop (nextTotal, chunk :: acc)
              end
          end
      in
        (loop (zero, []) before TextIO.closeIn ins)
        handle e => ((TextIO.closeIn ins handle _ => ()); raise e)
      end

  fun writeBytes (path : string, data : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
    in
      (BinIO.output (outs, data);
       BinIO.flushOut outs;
       BinIO.closeOut outs)
      handle e => ((BinIO.closeOut outs handle _ => ()); raise e)
    end

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
    in
      (TextIO.output (outs, text);
       TextIO.flushOut outs;
       TextIO.closeOut outs)
      handle e => ((TextIO.closeOut outs handle _ => ()); raise e)
    end

  fun nextTmpPath (dir : string, file : string) : string =
    let
      val base = if file = "" then "file" else file
      fun tryLoop (attempt : int) : string =
        let
          val seq = !atomicSeq
          val () = atomicSeq := IntInf.+ (seq, one)
          val stamp = LargeInt.toString (Time.toMicroseconds (Time.now ()))
          val name = "." ^ base ^ ".tmp." ^ stamp ^ "." ^ IntInf.toString seq
          val candidate =
            if dir = "" then name else OS.Path.joinDirFile {dir = dir, file = name}
        in
          if attempt < 64 andalso (OS.FileSys.access (candidate, []) handle _ => false) then
            tryLoop (attempt + 1)
          else candidate
        end
    in
      tryLoop 0
    end

  fun withAtomicFile (path : string) (f : ByteSink.sink -> 'a) : 'a =
    let
      val {dir, file} = OS.Path.splitDirFile path
      val tmpPath = nextTmpPath (dir, file)
      val sink = ByteSink.toFile tmpPath
    in
      (let
         val result = f sink
       in
         ByteSink.flush sink;
         ByteSink.close sink;
         OS.FileSys.rename {old = tmpPath, new = path};
         result
       end)
      handle ex =>
        ((ByteSink.close sink handle _ => ());
         (OS.FileSys.remove tmpPath handle _ => ());
         raise ex)
    end

  fun writeBytesAtomic (path : string, data : Word8Vector.vector) : unit =
    withAtomicFile path (fn sink => ByteSink.writeBytes (sink, data))

  fun writeTextAtomic (path : string, text : string) : unit =
    withAtomicFile path (fn sink => ByteSink.writeString (sink, text))

  fun withPatchFile (path : string) (f : patch_file -> 'a) : 'a =
    let
      val mode = Posix.FileSys.S.flags [
        Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr,
        Posix.FileSys.S.irgrp, Posix.FileSys.S.iroth
      ]
      val fd = Posix.FileSys.createf (path, Posix.FileSys.O_RDWR, Posix.FileSys.O.flags [], mode)
      val closed = ref false
      val pf : patch_file = {path = path, fd = fd, closed = closed}
      fun closeFd () =
        if !closed then ()
        else (closed := true; Posix.IO.close fd)
    in
      (let
         val result = f pf
       in
         closeFd ();
         result
       end)
      handle ex => ((closeFd () handle _ => ()); raise ex)
    end

  fun patchWriteAt (pf : patch_file, offset : IntInf.int, sl : Word8VectorSlice.slice) : unit =
    if !(#closed pf) then
      ioErr (#path pf, "FileIo.patchWriteAt", IO.ClosedStream)
    else if IntInf.< (offset, zero) then
      raise Subscript
    else
      let
        val n = Word8VectorSlice.length sl
        val fd = #fd pf
      in
        if n = 0 then
          let
            val curEnd = IntInf.fromLarge (Position.toLarge (Posix.IO.lseek (fd, Position.fromInt 0, Posix.IO.SEEK_END)))
          in
            if IntInf.> (offset, curEnd) then
              Posix.FileSys.ftruncate (fd, Position.fromLarge (IntInf.toLarge offset))
            else ()
          end
        else
          let
            val _ = Posix.IO.lseek (fd, Position.fromLarge (IntInf.toLarge offset), Posix.IO.SEEK_SET)
            fun writeAll off =
              if off >= n then ()
              else
                let
                  val k = Posix.IO.writeVec (fd, Word8VectorSlice.subslice (sl, off, NONE))
                in
                  if k <= 0 then ioErr (#path pf, "FileIo.patchWriteAt", Fail "short write")
                  else writeAll (off + k)
                end
          in
            writeAll 0
          end
      end

  fun patchTruncate (pf : patch_file, newSize : IntInf.int) : unit =
    if !(#closed pf) then
      ioErr (#path pf, "FileIo.patchTruncate", IO.ClosedStream)
    else if IntInf.< (newSize, zero) then
      raise Domain
    else
      Posix.FileSys.ftruncate (#fd pf, Position.fromLarge (IntInf.toLarge newSize))

  fun isDirPath (p : string) : bool =
    OS.FileSys.isDir p handle OS.SysErr _ => false

  fun isLinkPath (p : string) : bool =
    OS.FileSys.isLink p handle OS.SysErr _ => false

  fun existsPath (p : string) : bool =
    isLinkPath p orelse (OS.FileSys.access (p, []) handle OS.SysErr _ => false)

  fun mkdirs (dir : string) : unit =
    if dir = "" orelse isDirPath dir then ()
    else
      let
        val {isAbs, vol, arcs} = OS.Path.fromString dir
        fun step (_, []) = ()
          | step (accRev, arc :: rest) =
              if arc = "" then step (accRev, rest)
              else
                let
                  val nextRev = arc :: accRev
                  val cur = OS.Path.toString {isAbs = isAbs, vol = vol, arcs = List.rev nextRev}
                in
                  if arc = "." orelse isDirPath cur then ()
                  else
                    (OS.FileSys.mkDir cur
                     handle ex as OS.SysErr _ =>
                       if isDirPath cur then () else raise ex);
                  step (nextRev, rest)
                end
      in
        step ([], arcs)
      end

  fun removeTree (path : string) : unit =
    if path = "" then ()
    else if isLinkPath path then
      (OS.FileSys.remove path
       handle ex as OS.SysErr _ =>
         if existsPath path then raise ex else ())
    else if isDirPath path then
      let
        val ds = OS.FileSys.openDir path
        fun loop () =
          case OS.FileSys.readDir ds of
            NONE => ()
          | SOME name =>
              (if name <> "." andalso name <> ".." then
                 removeTree (OS.Path.joinDirFile {dir = path, file = name})
               else ();
               loop ())
      in
        (loop () before OS.FileSys.closeDir ds)
        handle ex => ((OS.FileSys.closeDir ds handle _ => ()); raise ex);
        OS.FileSys.rmDir path
        handle ex as OS.SysErr _ =>
          if existsPath path then raise ex else ()
      end
    else
      (OS.FileSys.remove path
       handle ex as OS.SysErr _ =>
         if existsPath path then raise ex else ())
end
