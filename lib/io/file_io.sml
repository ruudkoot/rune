(* Portable bounded file reads and crash-atomic file replacement over the
   Standard ML Basis Library.

   Implements: FILE_IO *)
structure FileIo :> FILE_IO =
struct
  exception FileTooLarge of {path : string, limit : IntInf.int}

  val zero : IntInf.int = IntInf.fromInt 0
  val one : IntInf.int = IntInf.fromInt 1
  val chunkSize : int = 65536

  val atomicSeq : IntInf.int ref = ref zero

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
    withAtomicFile path (fn sink => ByteSink.writeBytes (sink, Byte.stringToBytes text))
end
