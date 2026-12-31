(* INetSock, UnixSock and GenericSock: the families of sockets. *)
structure RuneINetSock =
struct
  local
    structure N = RuneNetSys
    val getOpt' = _prim "net_getopt" : int * int -> int
    val setOpt' = _prim "net_setopt" : int * int * int -> int
    abstype inet' = InetFamily with end
    (* the four bytes of the dotted text of an address, which NetHostDB
       always writes as four decimal numbers *)
    fun quad text =
      case List.mapPartial Int.fromString (String.fields (fn c => c = #".") text) of
        l as [_, _, _, _] =>
          if List.all (fn b => b >= 0 andalso b <= 255) l then String.implode (List.map Char.chr l)
          else raise N.invalid ()
      | _ => raise N.invalid ()
  in
    type inet = inet'
    type 'sock_type sock = (inet, 'sock_type) RuneSocket.sock
    type 'mode stream_sock = 'mode RuneSocket.stream sock
    type dgram_sock = RuneSocket.dgram sock
    type sock_addr = inet RuneSocket.sock_addr

    val inetAF = RuneNet.familyFromInt N.inet

    (* the family byte 4, the port and the address (RuneNetSys) *)
    fun toAddr (host : RuneNetHostDB.in_addr, port) : sock_addr =
      RuneSocket.ofEncoding (String.str (Char.chr 4) ^ N.be16 port ^ quad (RuneNet.toText host))

    fun any port : sock_addr = RuneSocket.ofEncoding (String.str (Char.chr 4) ^ N.be16 port ^ quad "0.0.0.0")

    fun fromAddr (address : sock_addr) =
      let val a = RuneSocket.encoding address
      in
        if size a <> 7 orelse N.byteOf (a, 0) <> 4 then raise N.invalid ()
        else (RuneNet.ofText (String.concatWith "." (List.tabulate (4, fn i => Int.toString (N.byteOf (a, 3 + i))))),
              N.u16 (a, 1))
      end

    (* The datagram sockets of IPv4, which carry messages that may be lost or
       arrive out of order. *)
    structure UDP =
    struct
      fun socket () : dgram_sock = RuneSocket.socket (inetAF, RuneSocket.SOCK.dgram)
      fun socket' protocol : dgram_sock = RuneSocket.socket' (inetAF, RuneSocket.SOCK.dgram, protocol)
    end

    (* The stream sockets of IPv4, which carry a connection's bytes in order,
       and the one option of TCP itself, `TCP_NODELAY`. *)
    structure TCP =
    struct
      fun 'mode socket () : 'mode stream_sock = RuneSocket.socket (inetAF, RuneSocket.SOCK.stream)
      fun 'mode socket' protocol : 'mode stream_sock = RuneSocket.socket' (inetAF, RuneSocket.SOCK.stream, protocol)
      fun 'mode getNODELAY (s : 'mode stream_sock) = N.check (getOpt' (RuneSocket.handle' s, N.optNoDelay)) <> 0
      fun 'mode setNODELAY (s : 'mode stream_sock, v) =
        ignore (N.check (setOpt' (RuneSocket.handle' s, N.optNoDelay, if v then 1 else 0)))
    end
  end
end

structure RuneUnixSock =
struct
  local
    structure N = RuneNetSys
    abstype unix' = UnixFamily with end
  in
    type unix = unix'
    type 'sock_type sock = (unix, 'sock_type) RuneSocket.sock
    type 'mode stream_sock = 'mode RuneSocket.stream sock
    type dgram_sock = RuneSocket.dgram sock
    type sock_addr = unix RuneSocket.sock_addr

    val unixAF = RuneNet.familyFromInt N.unix

    (* A path is the family byte 1, its length and its bytes; one that
       begins with a NUL is the rest of it as a name of Linux's abstract
       space, family 2, which no file stands for. The system says whether
       it takes the path when the address is bound or connected to. *)
    fun toAddr path : sock_addr =
      if size path > 0 andalso String.sub (path, 0) = #"\000" then
        RuneSocket.ofEncoding (String.str (Char.chr 2) ^ N.be16 (size path - 1) ^ String.extract (path, 1, NONE))
      else RuneSocket.ofEncoding (String.str (Char.chr 1) ^ N.be16 (size path) ^ path)
    fun fromAddr (address : sock_addr) =
      let val a = RuneSocket.encoding address
      in
        if size a < 3 then raise N.invalid ()
        else
          case N.byteOf (a, 0) of
            1 => String.extract (a, 3, NONE)
          | 2 => "\000" ^ String.extract (a, 3, NONE)
          | _ => raise N.invalid ()
      end

    (* UnixSock.Strm: the stream sockets of the Unix family. *)
    structure Strm =
    struct
      fun 'mode socket () : 'mode stream_sock = RuneSocket.socket (unixAF, RuneSocket.SOCK.stream)
      fun 'mode socketPair () : 'mode stream_sock * 'mode stream_sock =
        RuneSocket.socketPair (unixAF, RuneSocket.SOCK.stream)
    end

    (* UnixSock.DGrm: the message sockets of the Unix family. *)
    structure DGrm =
    struct
      fun socket () : dgram_sock = RuneSocket.socket (unixAF, RuneSocket.SOCK.dgram)
      fun socketPair () : dgram_sock * dgram_sock = RuneSocket.socketPair (unixAF, RuneSocket.SOCK.dgram)
    end
  end
end

structure RuneGenericSock =
struct
  fun socket (af, ty) = RuneSocket.socket (af, ty)
  fun socket' (af, ty, protocol) = RuneSocket.socket' (af, ty, protocol)
  fun socketPair (af, ty) = RuneSocket.socketPair (af, ty)
  fun socketPair' (af, ty, protocol) = RuneSocket.socketPair' (af, ty, protocol)
end

(* INetSock: the sockets and addresses of IPv4, through the system's sockets
   and `NetHostDB`'s addresses.

   Implements: INET_SOCK

   Status: optional *)
structure INetSock = RuneINetSock
(* UnixSock: the sockets of the Unix family, whose addresses are paths in the
   file system and which connect processes of one machine.

   Implements: UNIX_SOCK

   Status: optional *)
structure UnixSock = RuneUnixSock
(* GenericSock: sockets of a family chosen when the program runs, the
   internet one or the Unix one, through the system's `socket` and
   `socketpair`.

   Implements: GENERIC_SOCK

   Status: optional *)
structure GenericSock = RuneGenericSock
