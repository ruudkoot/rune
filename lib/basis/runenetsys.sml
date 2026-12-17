(* What the structures over the networking primitives share (src/isa/prims.sml,
   `net_*`; runtime/sys/sys.h, Networking): `Socket` and its families,
   `NetHostDB` and `NetSys`. The numbers are the layer's -- the domains, the
   kinds, the flags of a call, the events of a wait and the options -- and a
   primitive answers r >= 0 or the negated number of an error, which is
   raised here as `OS.SysErr`. An address is the layer's encoding of it, a
   family byte and then its fields (sys.h): this is where one is cut out of
   the array of bytes a primitive wrote it into. *)
structure RuneNetSys =
struct
  val inet = 0
  val inet6 = 1
  val unix = 2
  val stream = 0
  val dgram = 1
  val raw = 2
  val seqpacket = 3
  val peek = 1
  val oob = 2
  val dontRoute = 4
  val waitAll = 8
  val dontWait = 16
  val readable = 1
  val writable = 2
  val priority = 4
  val hangup = 8
  val failed = 16
  val optReuseAddr = 1
  val optKeepAlive = 3
  val optSendBuffer = 7
  val optReceiveBuffer = 8
  val optBroadcast = 9
  val optLinger = 10
  val optError = 11
  val optKind = 12
  val optNoDelay = 14
  val optOobInline = 36
  val optDontRoute = 37
  val optDebug = 38
  val optNread = 39
  val optAtMark = 40
  (* the most bytes an address of the layer's encoding takes *)
  val maxAddr = 112

  fun errno name = case RuneError.syserror name of SOME e => RuneError.toInt e | NONE => ~1
  val eagain = errno "again"
  val einprogress = errno "inprogress"
  val einval = errno "inval"

  (* the error of a negative answer, as the system's other calls raise one *)
  fun error r = let val e = RuneError.fromInt (~r) in RuneError.SysErr (RuneError.errorMsg e, SOME e) end
  fun check r = if r < 0 then raise error r else r
  (* the same with what failed named, as NetSys raises it *)
  fun checkNamed (name, r) =
    if r >= 0 then r
    else let val e = RuneError.fromInt (~r) in raise RuneError.SysErr (name ^ ": " ^ RuneError.errorMsg e, SOME e) end
  (* an answer that says the call would have had to wait *)
  fun again r = r < 0 andalso (~r = eagain orelse ~r = einprogress)
  fun invalid () = error (~einval)

  (* the length of the address of the layer's encoding whose bytes byte
     gives: its family byte says *)
  fun addrLength (byte : int -> int) =
    case byte 0 of
      4 => 7
    | 6 => 27
    | 1 => 3 + byte 1 * 256 + byte 2
    | 2 => 3 + byte 1 * 256 + byte 2
    | _ => 1
  (* room for an address a primitive writes, and the address it wrote *)
  fun addrBuffer () = RuneBytes.new (maxAddr, 0)
  fun addrIn b = RuneBytes.extract (b, 0, addrLength (fn i => Char.ord (RuneBytes.sub (b, i))))
  fun byteOf (s, i) = Char.ord (String.sub (s, i))
  (* n as two bytes, the most significant first: n modulo 65536, as C's
     unsigned short makes it *)
  fun be16 n = String.implode [Char.chr (n div 256 mod 256), Char.chr (n mod 256)]
  fun u16 (s, i) = byteOf (s, i) * 256 + byteOf (s, i + 1)
  fun u32 (s, i) = u16 (s, i) * 65536 + u16 (s, i + 2)
  (* the status an answer of the cold calls begins with, signed: its top
     byte carries the sign, so that no number wider than an int of 31 bits
     is made (a status is a small code or a negated error) *)
  fun status s =
    let val top = byteOf (s, 0)
    in ((if top >= 128 then top - 256 else top) * 256 + byteOf (s, 1)) * 65536 + u16 (s, 2) end
  (* a text of an answer (its length in two bytes, then its bytes) and an
     address, each with where the next part begins *)
  fun text (s, i) = let val n = u16 (s, i) in (String.substring (s, i + 2, n), i + 2 + n) end
  fun addr (s, i) =
    let val n = addrLength (fn k => byteOf (s, i + k)) in (String.substring (s, i, n), i + n) end

  (* The resolver of the system, getaddrinfo and getnameinfo, as
     `NetSys.resolve` and `NetSys.nameInfo` describe them. *)
  exception Resolver of int
  local
    val resolve' = _prim "net_resolve" : string * string * int * int * int -> string
    val nameInfo' = _prim "net_nameinfo" : string * int -> string
    fun answer (name, s) =
      case status s of
        0 => ()
      | v => if v > 0 then raise Resolver v else ignore (checkNamed (name, v))
  in
    fun resolve {host, service, family, kind, flags} =
      let
        val s = resolve' (host, service, family, kind, flags)
        val () = answer ("resolve", s)
        fun one (0, i, acc) = (List.rev acc, i)
          | one (k, i, acc) =
              let
                val kd = case byteOf (s, i) of 255 => ~1 | v => v
                val (a, i') = addr (s, i + 2)
              in one (k - 1, i', {kind = kd, protocol = byteOf (s, i + 1), address = a} :: acc) end
        val (results, i) = one (u16 (s, 4), 6, [])
        val (canonical, _) = text (s, i)
      in {canonical = if canonical = "" then NONE else SOME canonical, results = results} end

    fun nameInfo (a, flags) =
      let
        val s = nameInfo' (a, flags)
        val () = answer ("nameInfo", s)
        val (host, i) = text (s, 4)
        val (service, _) = text (s, i)
      in (host, service) end
  end
end
