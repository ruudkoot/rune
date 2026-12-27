(* ZmtpWire: ZMTP 3.1's greeting, frames and metadata.

   Implements: ZMTP_WIRE *)
structure ZmtpWire :> ZMTP_WIRE =
struct
  type peer = {major : int, minor : int, mechanism : string, server : bool}
  datatype frame = Data of {more : bool, body : string} | Command of {name : string, data : string}
  exception Malformed of string

  (* 16 MiB cap prevents DoS allocation bombs on untrusted 64-bit length prefixes
     and stays well within 31-bit signed int range on all 6 hosts. *)
  val maxFrameBytes = 16777216

  fun isMechChar c =
    (c >= #"A" andalso c <= #"Z")
    orelse (c >= #"0" andalso c <= #"9")
    orelse c = #"-" orelse c = #"_" orelse c = #"." orelse c = #"+"

  fun greeting {mechanism, server} =
    if size mechanism = 0 orelse size mechanism > 20 orelse not (CharVector.all isMechChar mechanism) then
      raise Malformed "invalid ZMTP mechanism name"
    else
      let
        val b = ByteBuf.new 64
      in
        ByteBuf.pushByte (b, 0wxFF);
        ByteBuf.pushZeros (b, 8);
        ByteBuf.pushByte (b, 0wx7F);
        ByteBuf.pushByte (b, 0wx03);
        ByteBuf.pushByte (b, 0wx01);
        ByteBuf.pushString (b, mechanism);
        ByteBuf.pushZeros (b, 20 - size mechanism);
        ByteBuf.pushByte (b, if server then 0wx01 else 0wx00);
        ByteBuf.pushZeros (b, 31);
        Byte.bytesToString (ByteBuf.toVector b)
      end

  fun byte (s, i) = Char.ord (String.sub (s, i))

  fun parseMechanism (s : string) : string option =
    let
      fun scanName i =
        if i >= 20 then SOME 20
        else
          let val c = String.sub (s, 12 + i) in
            if c = #"\000" then
              let
                fun scanPad j =
                  if j >= 20 then SOME i
                  else if String.sub (s, 12 + j) = #"\000" then scanPad (j + 1)
                  else NONE
              in scanPad (i + 1) end
            else if isMechChar c then scanName (i + 1)
            else NONE
          end
    in
      case scanName 0 of
        SOME 0 => NONE
      | SOME k => SOME (String.substring (s, 12, k))
      | NONE => NONE
    end

  fun readGreeting s =
    if size s <> 64 orelse byte (s, 0) <> 255 orelse byte (s, 9) <> 127 orelse byte (s, 10) < 3 then NONE
    else
      let
        val srv = byte (s, 32)
      in
        if srv > 1 then NONE
        else
          case parseMechanism s of
            NONE => NONE
          | SOME mech =>
              SOME {major = byte (s, 10), minor = byte (s, 11), mechanism = mech, server = srv = 1}
      end

  fun validateFlags (flags : int) : unit =
    let val w = Word.fromInt flags in
      if Word.andb (w, 0wxF8) <> 0w0 then
        raise Malformed "reserved ZMTP frame flag bits must be zero"
      else if Word.andb (w, 0w5) = 0w5 then
        raise Malformed "ZMTP command frame must not set MORE flag"
      else ()
    end

  fun encodeInto (b : ByteBuf.t, f : frame) : unit =
    case f of
      Data {more, body} =>
        let
          val n = size body
          val flags = if more then 1 else 0
        in
          if n > maxFrameBytes then raise Malformed "frame exceeds maximum frame size" else ();
          if n < 256 then (
            ByteBuf.pushIntByte (b, flags);
            ByteBuf.pushIntByte (b, n)
          ) else (
            ByteBuf.pushIntByte (b, flags + 2);
            ByteBuf.pushU64BE (b, IntInf.fromInt n)
          );
          ByteBuf.pushString (b, body)
        end
    | Command {name, data} =>
        let
          val nameLen = size name
          val dataLen = size data
          val _ = if nameLen = 0 orelse nameLen > 255 then raise Malformed "command name must be 1..255 bytes" else ()
          val _ = if dataLen > maxFrameBytes - 1 - nameLen then raise Malformed "frame exceeds maximum frame size" else ()
          val n = 1 + nameLen + dataLen
        in
          if n < 256 then (
            ByteBuf.pushIntByte (b, 4);
            ByteBuf.pushIntByte (b, n)
          ) else (
            ByteBuf.pushIntByte (b, 6);
            ByteBuf.pushU64BE (b, IntInf.fromInt n)
          );
          ByteBuf.pushIntByte (b, nameLen);
          ByteBuf.pushString (b, name);
          ByteBuf.pushString (b, data)
        end

  fun encode f =
    let
      val hint =
        case f of
          Data {body, ...} => Int.min (maxFrameBytes + 10, 9 + Int.min (size body, maxFrameBytes))
        | Command {name, data} =>
            Int.min (maxFrameBytes + 10, 10 + Int.min (size name, 255) + Int.min (size data, maxFrameBytes))
      val b = ByteBuf.new hint
    in
      encodeInto (b, f);
      Byte.bytesToString (ByteBuf.toVector b)
    end

  fun message parts =
    let
      val capHint = maxFrameBytes + 10
      val total =
        List.foldl (fn (p, acc) =>
          let val add = 9 + Int.min (size p, maxFrameBytes) in
            if acc >= capHint - add then capHint else acc + add
          end) 0 parts
      val b = ByteBuf.new (Int.max (16, total))
      fun go [] = Byte.bytesToString (ByteBuf.toVector b)
        | go [p] = (encodeInto (b, Data {more = false, body = p}); go [])
        | go (p :: rest) = (encodeInto (b, Data {more = true, body = p}); go rest)
    in
      go parts
    end

  (* Chunked reader avoids O(N^2) string concatenation when frames arrive in small pieces. *)
  type reader = {head : Word8Vector.vector, tailRev : Word8Vector.vector list, totalLen : int}
  val emptyVec = Word8Vector.fromList []
  val reader : reader = {head = emptyVec, tailRev = [], totalLen = 0}

  fun u64ToInt (v, i) =
    let val x = Binary.getU64BE (v, i) in
      if IntInf.> (x, IntInf.fromInt maxFrameBytes) then raise Malformed "frame exceeds maximum frame size"
      else IntInf.toInt x
    end

  fun u32ToInt (v, i) =
    case Binary.u32ToInt (Binary.getU32BE (v, i)) of
      SOME n => n
    | NONE => raise Malformed "a frame larger than this system holds"

  fun feed ({head, tailRev, totalLen} : reader, more : string) : frame list * reader =
    let
      val moreV = Byte.stringToBytes more
      val moreLen = Word8Vector.length moreV
      val headLen = Word8Vector.length head
      (* Fast O(1) path: if head already holds the frame header and full frame has not arrived yet,
         prepend the slice without concatenating, using overflow-safe comparison. *)
      val waitKnownFrame =
        if headLen >= 1 then
          let
            val flags = Binary.getU8 (head, 0)
            val () = validateFlags flags
            val long = Word.andb (Word.fromInt flags, 0w2) <> 0w0
            val hdr = if long then 9 else 2
          in
            if headLen >= hdr then
              let
                val n = if long then u64ToInt (head, 1) else Binary.getU8 (head, 1)
                val () = if n > maxFrameBytes orelse n > String.maxSize then
                           raise Malformed "frame exceeds maximum frame size"
                         else ()
              in
                moreLen < hdr + n - totalLen
              end
            else false
          end
        else false
    in
      if waitKnownFrame then
        let val tailRev' = if moreLen = 0 then tailRev else moreV :: tailRev in
          ([], {head = head, tailRev = tailRev', totalLen = totalLen + moreLen})
        end
      else
        let
          val all =
            if moreLen = 0 andalso List.null tailRev then head
            else Word8Vector.concat (head :: rev (if moreLen = 0 then tailRev else moreV :: tailRev))
          val len = Word8Vector.length all
          fun subStr (off, count) =
            Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (all, off, SOME count)))
          fun go (i, acc) =
            if i >= len then (rev acc, reader)
            else
              let
                val flags = Binary.getU8 (all, i)
                val () = validateFlags flags
                val long = Word.andb (Word.fromInt flags, 0w2) <> 0w0
                val hdr = if long then 9 else 2
              in
                if len - i < hdr then
                  (rev acc, {head = Word8VectorSlice.vector (Word8VectorSlice.slice (all, i, NONE)),
                             tailRev = [], totalLen = len - i})
                else
                  let
                    val n = if long then u64ToInt (all, i + 1) else Binary.getU8 (all, i + 1)
                    val () = if n > maxFrameBytes orelse n > String.maxSize then
                               raise Malformed "frame exceeds maximum frame size"
                             else ()
                  in
                    if n > len - (i + hdr) then
                      (rev acc, {head = Word8VectorSlice.vector (Word8VectorSlice.slice (all, i, NONE)),
                                 tailRev = [], totalLen = len - i})
                    else
                      let
                        val body = subStr (i + hdr, n)
                        val f =
                          if Word.andb (Word.fromInt flags, 0w4) <> 0w0 then
                            let
                              val k = if n = 0 then raise Malformed "a command without a name" else byte (body, 0)
                            in
                              if k = 0 then raise Malformed "a command with an empty name"
                              else if 1 + k > n then raise Malformed "a command whose name runs past it"
                              else Command {name = String.substring (body, 1, k),
                                            data = String.extract (body, 1 + k, NONE)}
                            end
                          else Data {more = Word.andb (Word.fromInt flags, 0w1) <> 0w0, body = body}
                      in
                        go (i + hdr + n, f :: acc)
                      end
                  end
              end
        in
          go (0, [])
        end
    end

  fun ready props =
    let
      val b = ByteBuf.newBounded {initial = 64, maxBytes = maxFrameBytes - 6}
      val () =
        List.app (fn (k, v) => (
          if size k = 0 orelse size k > 255 then
            raise Malformed "metadata property name must be 1..255 bytes"
          else ();
          if size v > maxFrameBytes then
            raise Malformed "metadata property value exceeds maximum frame size"
          else ();
          ByteBuf.pushIntByte (b, size k);
          ByteBuf.pushString (b, k);
          ByteBuf.pushU32BE (b, Word32.fromInt (size v));
          ByteBuf.pushString (b, v))) props
        handle ByteBuf.CapacityExceeded => raise Malformed "READY command exceeds maximum frame size"
    in
      Command {name = "READY", data = Byte.bytesToString (ByteBuf.toVector b)}
    end

  fun properties d =
    let
      val v = Byte.stringToBytes d
      val total = size d
      fun go (i, acc) =
        if i >= total then rev acc
        else
          let
            val k = Binary.getU8 (v, i)
            val () = if k = 0 then raise Malformed "metadata property name is empty" else ()
            val () = if total - i < 1 + k + 4 then raise Malformed "metadata cut short" else ()
            val name = String.substring (d, i + 1, k)
            val n = u32ToInt (v, i + 1 + k)
            val at = i + 1 + k + 4
            val () = if n > total - at then raise Malformed "a value cut short" else ()
          in
            go (at + n, (name, String.substring (d, at, n)) :: acc)
          end
    in
      go (0, [])
    end
end
