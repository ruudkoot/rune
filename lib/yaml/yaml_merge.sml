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
        val {class, sign, digits, exp} = Real.toDecimal x
        val signStr = if sign then "-" else ""
      in
        case class of
          IEEEReal.ZERO => signStr ^ "0.0"
        | IEEEReal.INF => if sign then "-.inf" else ".inf"
        | IEEEReal.NAN => ".nan"
        | _ =>
            let
              val k = List.length digits
              val digStr = String.implode (List.map (fn d => Char.chr (d + 48)) digits)
              fun zeros m = if m <= 0 then "" else CharVector.tabulate (m, fn _ => #"0")
            in
              if k = 0 then signStr ^ "0.0"
              else if exp >= 1 andalso exp <= 15 then
                if exp >= k then
                  signStr ^ digStr ^ zeros (exp - k) ^ ".0"
                else
                  signStr ^ String.substring (digStr, 0, exp) ^ "."
                  ^ String.extract (digStr, exp, NONE)
              else if exp <= 0 andalso exp >= ~4 then
                signStr ^ "0." ^ zeros (~exp) ^ digStr
              else
                let
                  val e = exp - 1
                  val expStr =
                    if e < 0 then "e-" ^ Int.toString (~e)
                    else "e+" ^ Int.toString e
                  val mant =
                    if k = 1 then digStr ^ ".0"
                    else String.substring (digStr, 0, 1) ^ "." ^ String.extract (digStr, 1, NONE)
                in
                  signStr ^ mant ^ expStr
                end
            end
      end
end
