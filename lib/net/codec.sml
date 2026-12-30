(* The addresses and records of NetSys's encoding (lib/basis/netsys_sig.sml,
   docs/bytecode.md), as the values of net/addr: the library's alone. *)
structure NetCodec =
struct
  fun byte (s, i) = Char.ord (String.sub (s, i))
  fun u16 (s, i) = byte (s, i) * 256 + byte (s, i + 1)
  fun u32w (s, i) =
    Word32.orb (Word32.<< (Word32.fromInt (u16 (s, i)), 0w16), Word32.fromInt (u16 (s, i + 2)))
  fun u32 (s, i) = u16 (s, i) * 65536 + u16 (s, i + 2)
  fun be16 n = String.implode [Char.chr (n div 256 mod 256), Char.chr (n mod 256)]
  fun be32w w =
    String.implode (List.map (fn k => Char.chr (Word32.toInt (Word32.andb (Word32.>> (w, Word.fromInt k), 0wxff))))
                             [24, 16, 8, 0])
  fun be32 n = be32w (Word32.fromInt n)

  val none = "\000"

  fun encode (a as SockAddr.Ip {addr, port, flow, scope}) =
        if port < 0 orelse port > 65535 then
          NetError.raiseKind (NetError.Other NONE, "encode", SOME a)
        else
          let val bytes = Byte.bytesToString (IpAddr.toBytes addr)
          in
            case IpAddr.version addr of
              IpAddr.V4 => "\004" ^ be16 port ^ bytes
            | IpAddr.V6 => "\006" ^ be16 port ^ be32w flow ^ be32w scope ^ bytes
          end
    | encode (a as SockAddr.Unix path) =
        if size path > 65535 then NetError.raiseKind (NetError.MessageTooLong, "encode", SOME a)
        else "\001" ^ be16 (size path) ^ path
    | encode (a as SockAddr.UnixAbstract name) =
        if size name > 65535 then NetError.raiseKind (NetError.MessageTooLong, "encode", SOME a)
        else "\002" ^ be16 (size name) ^ name

  (* the address at i of s and its length; NONE for the family 0 or truncated input *)
  fun decodeAt (s, i) =
    let val len = size s
    in
      if i < 0 orelse i >= len then (NONE, 0)
      else
        case byte (s, i) of
          4 =>
            if len - i < 7 then (NONE, len - i)
            else
              (case IpAddr.fromBytes (Byte.stringToBytes (String.substring (s, i + 3, 4))) of
                 SOME a => (SOME (SockAddr.Ip {addr = a, port = u16 (s, i + 1), flow = 0w0, scope = 0w0}), 7)
               | NONE => (NONE, 7))
        | 6 =>
            if len - i < 27 then (NONE, len - i)
            else
              (case IpAddr.fromBytes (Byte.stringToBytes (String.substring (s, i + 11, 16))) of
                 SOME a => (SOME (SockAddr.Ip {addr = a, port = u16 (s, i + 1), flow = u32w (s, i + 3), scope = u32w (s, i + 7)}), 27)
               | NONE => (NONE, 27))
        | 1 =>
            if len - i < 3 then (NONE, len - i)
            else
              let val n = u16 (s, i + 1)
              in if len - i - 3 < n then (NONE, len - i)
                 else (SOME (SockAddr.Unix (String.substring (s, i + 3, n))), 3 + n)
              end
        | 2 =>
            if len - i < 3 then (NONE, len - i)
            else
              let val n = u16 (s, i + 1)
              in if len - i - 3 < n then (NONE, len - i)
                 else (SOME (SockAddr.UnixAbstract (String.substring (s, i + 3, n))), 3 + n)
              end
        | _ => (NONE, 1)
    end

  fun decode s = #1 (decodeAt (s, 0))

  (* the domain of an address, as NetSys numbers it *)
  fun domainOf (SockAddr.Ip {addr, ...}) = (case IpAddr.version addr of IpAddr.V4 => NetSys.inet | IpAddr.V6 => NetSys.inet6)
    | domainOf _ = NetSys.unix

  (* the IP address of an encoded address, port aside *)
  fun ipOf s = case decode s of SOME (SockAddr.Ip {addr, ...}) => SOME addr | _ => NONE

  (* the records of a message's meta (after its source): (type, value) *)
  fun records (s, i, length) =
    let
      val limit = Int.min (length, size s)
      fun go (pos, acc) =
        if pos < 0 orelse limit - pos < 2 then List.rev acc
        else
          let val t = byte (s, pos) and n = byte (s, pos + 1)
          in
            if limit - pos - 2 < n then List.rev acc
            else go (pos + 2 + n, (t, String.substring (s, pos + 2, n)) :: acc)
          end
    in go (i, []) end

  (* the encoding of an IP address, port 0 *)
  fun encodeIp a = encode (SockAddr.ip (a, 0))
end
