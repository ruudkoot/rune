(* ZmtpWire: ZMTP 3.1's greeting, frames and metadata.

   Implements: ZMTP_WIRE *)
structure ZmtpWire :> ZMTP_WIRE =
struct
  type peer = {major : int, minor : int, mechanism : string, server : bool}
  datatype frame = Data of {more : bool, body : string} | Command of {name : string, data : string}
  exception Malformed of string

  fun greeting {mechanism, server} =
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

  fun encode f =
    let
      val (flags, body) =
        case f of
          Data {more, body} => (if more then 1 else 0, body)
        | Command {name, data} => (4, String.str (Char.chr (size name)) ^ name ^ data)
      val n = size body
      val b = ByteBuf.new ((if n < 256 then 2 else 9) + n)
    in
      if n < 256 then (
        ByteBuf.pushIntByte (b, flags);
        ByteBuf.pushIntByte (b, n)
      ) else (
        ByteBuf.pushIntByte (b, flags + 2);
        ByteBuf.pushU64BE (b, IntInf.fromInt n)
      );
      ByteBuf.pushString (b, body);
      Byte.bytesToString (ByteBuf.toVector b)
    end

  fun message parts =
    let
      fun go ([], acc) = String.concat (rev acc)
        | go ([p], acc) = go ([], encode (Data {more = false, body = p}) :: acc)
        | go (p :: rest, acc) = go (rest, encode (Data {more = true, body = p}) :: acc)
    in
      go (parts, [])
    end

  type reader = string
  val reader = ""

  fun u64ToInt (v, i) =
    IntInf.toInt (Binary.getU64BE (v, i))
    handle Overflow => raise Malformed "a frame larger than this system holds"

  fun u32ToInt (v, i) =
    case Binary.u32ToInt (Binary.getU32BE (v, i)) of
      SOME n => n
    | NONE => raise Malformed "a frame larger than this system holds"

  fun feed (buf, more) =
    let
      val s = buf ^ more
      val v = Byte.stringToBytes s
      fun go (i, acc) =
        if i + 2 > size s then (rev acc, String.extract (s, i, NONE))
        else
          let
            val flags = Binary.getU8 (v, i)
            val long = Word.andb (Word.fromInt flags, 0w2) <> 0w0
            val head = if long then 9 else 2
          in
            if i + head > size s then (rev acc, String.extract (s, i, NONE))
            else
              let
                val n = if long then u64ToInt (v, i + 1) else Binary.getU8 (v, i + 1)
                val () = if n > String.maxSize then raise Malformed "a frame larger than a string" else ()
              in
                if i + head + n > size s then (rev acc, String.extract (s, i, NONE))
                else
                  let
                    val body = String.substring (s, i + head, n)
                    val f =
                      if Word.andb (Word.fromInt flags, 0w4) <> 0w0 then
                        let val k = if n = 0 then raise Malformed "a command without a name" else byte (body, 0)
                        in
                          if 1 + k > n then raise Malformed "a command whose name runs past it"
                          else Command {name = String.substring (body, 1, k), data = String.extract (body, 1 + k, NONE)}
                        end
                      else Data {more = Word.andb (Word.fromInt flags, 0w1) <> 0w0, body = body}
                  in
                    go (i + head + n, f :: acc)
                  end
              end
          end
    in
      go (0, [])
    end

  fun ready props =
    let
      val b = ByteBuf.new 64
      val () = List.app (fn (k, v) => (
        ByteBuf.pushIntByte (b, Char.ord (Char.chr (size k)));
        ByteBuf.pushString (b, k);
        ByteBuf.pushU32BE (b, Word32.fromInt (size v));
        ByteBuf.pushString (b, v))) props
    in
      Command {name = "READY", data = Byte.bytesToString (ByteBuf.toVector b)}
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
            val () = if at + n > size d then raise Malformed "a value cut short" else ()
          in
            go (at + n, (name, String.substring (d, at, n)) :: acc)
          end
    in
      go (0, [])
    end
end
