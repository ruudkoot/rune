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

  fun greeting {mechanism, server} =
    if size mechanism > 20 then raise Malformed "mechanism name exceeds 20 bytes"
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

  fun readGreeting s =
    if size s <> 64 orelse byte (s, 0) <> 255 orelse byte (s, 9) <> 127 orelse byte (s, 10) < 3 then NONE
    else
      let
        val m = String.substring (s, 12, 20)
        fun len k = if k > 0 andalso String.sub (m, k - 1) = #"\000" then len (k - 1) else k
      in
        SOME {major = byte (s, 10), minor = byte (s, 11), mechanism = String.substring (m, 0, len 20),
              server = byte (s, 32) = 1}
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
          val _ = if nameLen > 255 then raise Malformed "command name exceeds 255 bytes" else ()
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
          Data {body, ...} => 9 + size body
        | Command {name, data} => 10 + size name + size data
      val b = ByteBuf.new (Int.min (hint, maxFrameBytes + 10))
    in
      encodeInto (b, f);
      Byte.bytesToString (ByteBuf.toVector b)
    end

  fun message parts =
    let
      val total = List.foldl (fn (p, acc) => acc + 9 + size p) 0 parts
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
      val newTotal = totalLen + moreLen
      val headLen = Word8Vector.length head
      (* Fast O(1) path: if head already holds the frame header and full frame has not arrived yet,
         just prepend the slice without concatenating! *)
      val waitKnownFrame =
        if headLen >= 2 then
          let
            val flags = Binary.getU8 (head, 0)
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
                newTotal - hdr < n
              end
            else false
          end
        else false
    in
      if waitKnownFrame then
        let val tailRev' = if moreLen = 0 then tailRev else moreV :: tailRev in
          ([], {head = head, tailRev = tailRev', totalLen = newTotal})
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
            if len - i < 2 then
              (rev acc, {head = Word8VectorSlice.vector (Word8VectorSlice.slice (all, i, NONE)),
                         tailRev = [], totalLen = len - i})
            else
              let
                val flags = Binary.getU8 (all, i)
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
                              if 1 + k > n then raise Malformed "a command whose name runs past it"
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
      val b = ByteBuf.new 64
      val () = List.app (fn (k, v) => (
        if size k > 255 then raise Malformed "metadata property name exceeds 255 bytes" else ();
        if size v > maxFrameBytes then raise Malformed "metadata property value exceeds maximum frame size" else ();
        ByteBuf.pushIntByte (b, size k);
        ByteBuf.pushString (b, k);
        ByteBuf.pushU32BE (b, Word32.fromInt (size v));
        ByteBuf.pushString (b, v))) props
      val payload = Byte.bytesToString (ByteBuf.toVector b)
    in
      if size payload > maxFrameBytes - 6 then raise Malformed "READY command exceeds maximum frame size"
      else Command {name = "READY", data = payload}
    end

  fun properties d =
    let
      val v = Byte.stringToBytes d
      fun go (i, acc) =
        if i >= size d then rev acc
        else
          let
            val k = Binary.getU8 (v, i)
            val () = if i + 1 + k + 4 > size d then raise Malformed "metadata cut short" else ()
            val name = String.substring (d, i + 1, k)
            val n = u32ToInt (v, i + 1 + k)
            val at = i + 1 + k + 4
            val () = if n > size d - at then raise Malformed "a value cut short" else ()
          in
            go (at + n, (name, String.substring (d, at, n)) :: acc)
          end
    in
      go (0, [])
    end
end
