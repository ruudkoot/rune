(* Internal helpers shared by Yaml and YamlDoc: atomic file write-and-rename,
   bounded reads (via lib/io FileIo), and anchor/tag validation. *)
structure YamlInternal =
struct
  fun ioError (code : string, msg : string) =
    raise YamlPos.YamlError {
      category = YamlPos.Io,
      code = code,
      message = msg,
      span = YamlPos.emptySpan,
      context = NONE
    }

  fun atomicWriteBytes (path : string, bytes : Word8Vector.vector) : unit =
    FileIo.writeBytesAtomic (path, bytes)
    handle IO.Io {name, ...} => ioError ("IO04", "atomic write failed for " ^ name)
         | OS.SysErr (msg, _) => ioError ("IO04", "atomic write failed for " ^ path ^ ": " ^ msg)

  fun readFileBytesBounded (limitOpt : int option, path : string) : Word8Vector.vector =
    (case limitOpt of
       SOME m => FileIo.readBytesBounded (IntInf.fromInt m, path)
     | NONE => FileIo.readBytes path)
    handle FileIo.FileTooLarge {limit, ...} =>
             raise YamlPos.YamlError {
               category = YamlPos.Limit,
               code = "L001",
               message = "input exceeds maxInputBytes limit (" ^ IntInf.toString limit ^ ")",
               span = YamlPos.emptySpan,
               context = SOME path
             }
         | IO.Io {name, ...} => ioError ("IO01", "cannot open file: " ^ name)
         | OS.SysErr (msg, _) => ioError ("IO01", "cannot open file " ^ path ^ ": " ^ msg)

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
