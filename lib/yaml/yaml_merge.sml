(* Internal helpers shared by Yaml and YamlDoc: atomic file write-and-rename
   (temp file + Posix.IO.fsync + OS.FileSys.rename) and anchor/tag validation
   (docs/plans/lib/yaml.md, D6/M4). *)
structure YamlInternal =
struct
  val tmpSeq = ref 0

  fun ioError (code : string, msg : string) =
    raise YamlPos.YamlError {
      category = YamlPos.Io,
      code = code,
      message = msg,
      span = YamlPos.emptySpan,
      context = NONE
    }

  fun writeAllFd (fd : Posix.IO.file_desc, bytes : Word8Vector.vector) : unit =
    let
      val total = Word8Vector.length bytes
      fun loop off =
        if off >= total then ()
        else
          let
            val sl = Word8VectorSlice.slice (bytes, off, NONE)
            val wrote = Posix.IO.writeVec (fd, sl)
          in
            if wrote <= 0 then ioError ("IO02", "short write to file")
            else loop (off + wrote)
          end
    in
      loop 0
    end

  fun atomicWriteBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val seq = !tmpSeq
      val () = tmpSeq := seq + 1
      val pid = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      val tmpPath = path ^ ".yaml.tmp." ^ Int.toString pid ^ "." ^ Int.toString seq
      val mode = Posix.FileSys.S.flags [
        Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr,
        Posix.FileSys.S.irgrp, Posix.FileSys.S.iroth
      ]
      val fd =
        Posix.FileSys.createf (
          tmpPath,
          Posix.FileSys.O_WRONLY,
          Posix.FileSys.O.flags [Posix.FileSys.O.trunc, Posix.FileSys.O.excl],
          mode
        )
        handle OS.SysErr (msg, _) => ioError ("IO03", "cannot create temp file " ^ tmpPath ^ ": " ^ msg)
      fun cleanup () =
        (Posix.IO.close fd handle _ => ();
         OS.FileSys.remove tmpPath handle _ => ())
      val () =
        (writeAllFd (fd, bytes);
         Posix.IO.fsync fd;
         Posix.IO.close fd;
         OS.FileSys.rename {old = tmpPath, new = path})
        handle YamlPos.YamlError e => (cleanup (); raise YamlPos.YamlError e)
             | OS.SysErr (msg, _) => (cleanup (); ioError ("IO04", "atomic write failed for " ^ path ^ ": " ^ msg))
             | ex => (cleanup (); raise ex)
    in
      ()
    end

  fun isValidAnchorName (s : string) : bool =
    let
      val n = String.size s
      fun loop i =
        if i >= n then true
        else
          let val b = Char.ord (String.sub (s, i)) in
            if b <= 0x20 orelse b = 0x7F
               orelse b = Char.ord #"," orelse b = Char.ord #"[" orelse b = Char.ord #"]"
               orelse b = Char.ord #"{" orelse b = Char.ord #"}" then false
            else if b < 0x80 then loop (i + 1)
            else
              case Utf8.decode (s, i) of
                NONE => false
              | SOME (cp, len) =>
                  if YamlInput.isPrintable cp then loop (i + len) else false
          end
    in
      n > 0 andalso loop 0
    end

  fun formatIntInf (i : IntInf.int) : string =
    if IntInf.< (i, IntInf.fromInt 0) then
      "-" ^ IntInf.toString (IntInf.~ i)
    else
      IntInf.toString i

  fun formatFloat (x : real) : string =
    if Real.isNan x then ".nan"
    else if not (Real.isFinite x) then
      if Real.signBit x then "-.inf" else ".inf"
    else
      let
        val raw = Real.toString x
        val ascii = String.translate (fn #"~" => "-" | c => String.str c) raw
      in
        if CharVector.exists (fn c => c = #"." orelse c = #"e" orelse c = #"E") ascii then
          ascii
        else
          ascii ^ ".0"
      end
end
