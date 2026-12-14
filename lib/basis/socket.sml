(* Socket: the sockets themselves, over the networking primitives that
   NetSys also uses. A socket is a handle of the system; an address is the
   layer's encoding of it (runtime/sys/sys.h, Networking), which only the
   structure of its family takes apart. *)
structure RuneSocket =
struct
  local
    structure N = RuneNetSys
    type bytes = RuneBytes.bytes
    val socket'' = _prim "net_socket" : int * int * int * int -> int
    val socketPair'' = _prim "net_socketpair" : int * int * int -> int list
    val nonBlocking' = _prim "net_nonblocking" : int * int -> int
    val bind' = _prim "net_bind" : int * string -> int
    val connect' = _prim "net_connect" : int * string -> int
    val listen' = _prim "net_listen" : int * int -> int
    val accept' = _prim "net_accept" : int * int * bytes -> int
    val send' = _prim "net_send" : int * string * int * int * int -> int
    val sendBytes' = _prim "net_send_bytes" : int * bytes * int * int * int -> int
    val sendTo' = _prim "net_sendto" : int * string * int * int * int * string -> int
    val sendToBytes' = _prim "net_sendto_bytes" : int * bytes * int * int * int * string -> int
    val recv' = _prim "net_recv" : int * bytes * int * int * int -> int
    val recvFrom' = _prim "net_recvfrom" : int * bytes * int * int * int * bytes -> int
    val shutdown' = _prim "net_shutdown" : int * int -> int
    val close' = _prim "net_close" : int -> int
    val localName' = _prim "net_local" : int * bytes -> int
    val peerName' = _prim "net_peer" : int * bytes -> int
    val getOpt' = _prim "net_getopt" : int * int -> int
    val setOpt' = _prim "net_setopt" : int * int * int -> int
    val check = N.check
    val eprotonosupport = N.errno "protonosupport"
    (* distinct types without values, so that the checker keeps them apart *)
    datatype dgram' = DGRAM
    datatype 'mode stream' = STREAM
    datatype passive' = PASSIVE
    datatype active' = ACTIVE
  in
    (* The type variables of the specification say what the socket carries;
       the value is the handle either way. An address is the layer's
       encoding of it (RuneNetSys), which the structure of its family takes
       apart. *)
    datatype ('af, 'sock) sock = SOCK of int
    datatype 'af sock_addr = ADDR of string
    type dgram = dgram'
    type 'mode stream = 'mode stream'
    type passive = passive'
    type active = active'

    (* Socket.AF: the address families, and their names. *)
    structure AF =
    struct
      type addr_family = RuneNet.addr_family
      val inet = RuneNet.familyFromInt N.inet
      val inet6 = RuneNet.familyFromInt N.inet6
      val unix = RuneNet.familyFromInt N.unix
      fun list () = [("INET", inet), ("INET6", inet6), ("UNIX", unix)]
      fun toString af =
        if af = inet then "INET" else if af = inet6 then "INET6"
        else if af = unix then "UNIX" else "?"
      fun fromString "INET" = SOME inet
        | fromString "INET6" = SOME inet6
        | fromString "UNIX" = SOME unix
        | fromString _ = NONE
    end

    (* Socket.SOCK: the kinds of socket, a stream or messages, and their
       names. *)
    structure SOCK =
    struct
      type sock_type = RuneNet.sock_type
      val stream = RuneNet.typeFromInt N.stream
      val dgram = RuneNet.typeFromInt N.dgram
      fun list () = [("STREAM", stream), ("DGRAM", dgram)]
      fun toString t = if t = stream then "STREAM" else if t = dgram then "DGRAM" else "?"
      fun fromString "STREAM" = SOME stream
        | fromString "DGRAM" = SOME dgram
        | fromString _ = NONE
    end

    fun sockToWord (SOCK fd) = Word.fromInt fd
    fun wordToSock w = SOCK (Word.toInt w)

    type sock_desc = RuneIODesc.iodesc
    fun sockDesc (SOCK fd) = RuneIODesc.FD fd
    fun sameDesc (a, b) = RuneIODesc.compare (a, b) = EQUAL
    fun ioDesc (SOCK fd) = RuneIODesc.FD fd
    fun 'af sameAddr (ADDR a : 'af sock_addr, ADDR b : 'af sock_addr) = a = b
    fun familyOfAddr (ADDR a) =
      RuneNet.familyFromInt (case N.byteOf (a, 0) of
                               4 => N.inet
                             | 6 => N.inet6
                             | 1 => N.unix
                             | 2 => N.unix
                             | _ => ~1)

    (* A socket is made close-on-exec, so that a child does not inherit it,
       and blocking. *)
    fun socket' (af, ty, protocol) =
      SOCK (check (socket'' (RuneNet.familyToInt af, RuneNet.typeToInt ty, protocol, 0)))
    fun socket (af, ty) = socket' (af, ty, 0)
    (* the pairs are of the Unix family, whose only protocol is 0 *)
    fun socketPair' (af, ty, protocol) =
      if protocol <> 0 then raise N.error (~eprotonosupport)
      else
        case socketPair'' (RuneNet.familyToInt af, RuneNet.typeToInt ty, 0) of
          [a, b] => (SOCK a, SOCK b)
        | [r] => raise N.error r
        | _ => raise N.invalid ()
    fun socketPair (af, ty) = socketPair' (af, ty, 0)

    (* An accept or a connect of the ...NB functions is the call with the
       handle in non-blocking mode, and NONE where it would have to wait; a
       send or a receive asks the call alone not to wait. *)
    fun nonBlocking (fd, f : unit -> 'a) : 'a =
      let
        val old = check (nonBlocking' (fd, 1))
        val r = f () handle e => (ignore (nonBlocking' (fd, old)); raise e)
      in ignore (nonBlocking' (fd, old)); r end
    fun maybe (r, ok) = if r >= 0 then SOME (ok r) else if N.again r then NONE else raise N.error r

    fun addrOf (fd, name) =
      let val b = N.addrBuffer ()
      in ADDR (RuneBytes.extract (b, 0, check (name (fd, b)))) end

    (* The family of a socket and of an address are the same variable, which
       is why these say so with an explicit one. *)
    fun 'af bind (SOCK fd : ('af, 'sock_type) sock, ADDR a : 'af sock_addr) = ignore (check (bind' (fd, a)))
    fun 'af connect (SOCK fd : ('af, 'sock_type) sock, ADDR a : 'af sock_addr) = ignore (check (connect' (fd, a)))
    fun 'af connectNB (SOCK fd : ('af, 'sock_type) sock, ADDR a : 'af sock_addr) =
      nonBlocking (fd, fn () => case maybe (connect' (fd, a), fn _ => ()) of SOME () => true | NONE => false)
    fun 'af listen (SOCK fd : ('af, passive stream) sock, backlog) = ignore (check (listen' (fd, backlog)))
    fun 'af accept (SOCK fd : ('af, passive stream) sock) : ('af, active stream) sock * 'af sock_addr =
      let val peer = N.addrBuffer ()
          val got = check (accept' (fd, 0, peer))
      in (SOCK got, ADDR (N.addrIn peer)) end
    fun 'af acceptNB (SOCK fd : ('af, passive stream) sock) : (('af, active stream) sock * 'af sock_addr) option =
      let val peer = N.addrBuffer ()
      in nonBlocking (fd, fn () => maybe (accept' (fd, 0, peer), fn got => (SOCK got, ADDR (N.addrIn peer)))) end
    fun close (SOCK fd) = ignore (check (close' fd))

    datatype shutdown_mode = NO_RECVS | NO_SENDS | NO_RECVS_OR_SENDS
    fun 'mode shutdown (SOCK fd : ('af, 'mode stream) sock, mode) =
      ignore (check (shutdown' (fd, case mode of NO_RECVS => 0 | NO_SENDS => 1 | NO_RECVS_OR_SENDS => 2)))

    (* Sending and receiving, on slices of bytes, read and written where
       they are. *)
    type out_flags = {don't_route : bool, oob : bool}
    type in_flags = {peek : bool, oob : bool}
    fun outFlags ({don't_route, oob} : out_flags) = (if don't_route then N.dontRoute else 0) + (if oob then N.oob else 0)
    fun inFlags ({peek, oob} : in_flags) = (if peek then N.peek else 0) + (if oob then N.oob else 0)
    val noOut = {don't_route = false, oob = false}
    val noIn = {peek = false, oob = false}
    fun sendV (fd, sl, flags) =
      let val (v, i, n) = Word8VectorSlice.base sl in send' (fd, Word8Vector.toString v, i, n, flags) end
    fun sendA (fd, sl, flags) =
      let val (a, i, n) = Word8ArraySlice.base sl in sendBytes' (fd, Word8Array.bytes a, i, n, flags) end
    fun sendVTo (fd, a, sl, flags) =
      let val (v, i, n) = Word8VectorSlice.base sl in sendTo' (fd, Word8Vector.toString v, i, n, flags, a) end
    fun sendATo (fd, a, sl, flags) =
      let val (b, i, n) = Word8ArraySlice.base sl in sendToBytes' (fd, Word8Array.bytes b, i, n, flags, a) end

    fun 'af sendVec' (SOCK fd : ('af, active stream) sock, sl, flags) = check (sendV (fd, sl, outFlags flags))
    fun 'af sendArr' (SOCK fd : ('af, active stream) sock, sl, flags) = check (sendA (fd, sl, outFlags flags))
    fun sendVec (s, sl) = sendVec' (s, sl, noOut)
    fun sendArr (s, sl) = sendArr' (s, sl, noOut)
    fun 'af sendVecNB' (SOCK fd : ('af, active stream) sock, sl, flags) =
      maybe (sendV (fd, sl, outFlags flags + N.dontWait), fn n => n)
    fun 'af sendArrNB' (SOCK fd : ('af, active stream) sock, sl, flags) =
      maybe (sendA (fd, sl, outFlags flags + N.dontWait), fn n => n)
    fun sendVecNB (s, sl) = sendVecNB' (s, sl, noOut)
    fun sendArrNB (s, sl) = sendArrNB' (s, sl, noOut)

    fun 'af sendVecTo' (SOCK fd : ('af, dgram) sock, ADDR a : 'af sock_addr, sl, flags) =
      ignore (check (sendVTo (fd, a, sl, outFlags flags)))
    fun 'af sendArrTo' (SOCK fd : ('af, dgram) sock, ADDR a : 'af sock_addr, sl, flags) =
      ignore (check (sendATo (fd, a, sl, outFlags flags)))
    fun sendVecTo (s, a, sl) = sendVecTo' (s, a, sl, noOut)
    fun sendArrTo (s, a, sl) = sendArrTo' (s, a, sl, noOut)
    fun 'af sendVecToNB' (SOCK fd : ('af, dgram) sock, ADDR a : 'af sock_addr, sl, flags) =
      isSome (maybe (sendVTo (fd, a, sl, outFlags flags + N.dontWait), fn _ => ()))
    fun 'af sendArrToNB' (SOCK fd : ('af, dgram) sock, ADDR a : 'af sock_addr, sl, flags) =
      isSome (maybe (sendATo (fd, a, sl, outFlags flags + N.dontWait), fn _ => ()))
    fun sendVecToNB (s, a, sl) = sendVecToNB' (s, a, sl, noOut)
    fun sendArrToNB (s, a, sl) = sendArrToNB' (s, a, sl, noOut)

    (* "Size if n < 0 or n > Word8Vector.maxLen". The system would wait for a
       byte to arrive even when none is asked for, but "if n is 0, then the
       empty vector will be returned": only whether the socket is open is
       looked at then. *)
    fun size n = if n < 0 orelse n > Word8Vector.maxLen then raise Size else n
    fun isOpen fd = ignore (check (getOpt' (fd, N.optKind)))
    val none = Word8Vector.fromList []
    (* a vector of what came into a fresh array of n bytes *)
    fun received (b, got) = Word8Vector.fromString (RuneBytes.extract (b, 0, got))
    (* The array a receive of at most n bytes reads into: n is the most the
       caller takes, not what it asks of the heap (docs/runtime.md, What a
       program may have). Above 64 KiB, which holds any datagram of IP, it
       is as long as what waits (FIONREAD), so that a count of 50,000,000
       gives what a socket has; a stream may give fewer bytes than asked. *)
    fun room (fd, n) =
      if n <= 65536 then RuneBytes.new (n, 0)
      else
        let val waiting = getOpt' (fd, N.optNread)
        in RuneBytes.new (Int.min (n, Int.max (65536, waiting)), 0) end

    fun recvInto (fd, sl, flags) =
      let val (a, i, n) = Word8ArraySlice.base sl
      in if n = 0 then (isOpen fd; 0) else recv' (fd, Word8Array.bytes a, i, n, flags) end
    fun 'af recvArr' (SOCK fd : ('af, active stream) sock, sl, flags) = check (recvInto (fd, sl, inFlags flags))
    fun recvArr (s, sl) = recvArr' (s, sl, noIn)
    fun 'af recvArrNB' (SOCK fd : ('af, active stream) sock, sl, flags) =
      maybe (recvInto (fd, sl, inFlags flags + N.dontWait), fn n => n)
    fun recvArrNB (s, sl) = recvArrNB' (s, sl, noIn)
    fun 'af recvVec' (SOCK fd : ('af, active stream) sock, n, flags) =
      if size n = 0 then (isOpen fd; none)
      else let val b = room (fd, n) in received (b, check (recv' (fd, b, 0, RuneBytes.length b, inFlags flags))) end
    fun recvVec (s, n) = recvVec' (s, n, noIn)
    fun 'af recvVecNB' (SOCK fd : ('af, active stream) sock, n, flags) =
      if size n = 0 then (isOpen fd; SOME none)
      else
        let val b = room (fd, n)
        in maybe (recv' (fd, b, 0, RuneBytes.length b, inFlags flags + N.dontWait), fn got => received (b, got)) end
    fun recvVecNB (s, n) = recvVecNB' (s, n, noIn)

    fun recvFromInto (fd, sl, flags, from) =
      let val (a, i, n) = Word8ArraySlice.base sl in recvFrom' (fd, Word8Array.bytes a, i, n, flags, from) end
    fun 'af recvVecFrom' (SOCK fd : ('af, dgram) sock, n, flags) : Word8Vector.vector * 'af sock_addr =
      let val b = room (fd, size n)
          val from = N.addrBuffer ()
          val got = check (recvFrom' (fd, b, 0, RuneBytes.length b, inFlags flags, from))
      in (received (b, got), ADDR (N.addrIn from)) end
    fun recvVecFrom (s, n) = recvVecFrom' (s, n, noIn)
    fun 'af recvArrFrom' (SOCK fd : ('af, dgram) sock, sl, flags) : int * 'af sock_addr =
      let val from = N.addrBuffer ()
          val got = check (recvFromInto (fd, sl, inFlags flags, from))
      in (got, ADDR (N.addrIn from)) end
    fun recvArrFrom (s, sl) = recvArrFrom' (s, sl, noIn)
    fun 'af recvVecFromNB' (SOCK fd : ('af, dgram) sock, n, flags) : (Word8Vector.vector * 'af sock_addr) option =
      let val b = room (fd, size n)
          val from = N.addrBuffer ()
      in maybe (recvFrom' (fd, b, 0, RuneBytes.length b, inFlags flags + N.dontWait, from), fn got => (received (b, got), ADDR (N.addrIn from))) end
    fun recvVecFromNB (s, n) = recvVecFromNB' (s, n, noIn)
    fun 'af recvArrFromNB' (SOCK fd : ('af, dgram) sock, sl, flags) : (int * 'af sock_addr) option =
      let val from = N.addrBuffer ()
      in maybe (recvFromInto (fd, sl, inFlags flags + N.dontWait, from), fn got => (got, ADDR (N.addrIn from))) end
    fun recvArrFromNB (s, sl) = recvArrFromNB' (s, sl, noIn)

    (* Socket.Ctl: the options of a socket, read and set, and the addresses of
       its two ends. *)
    structure Ctl =
    struct
      local
        fun getInt (SOCK fd, opt) = check (getOpt' (fd, opt))
        fun setInt (SOCK fd, opt, v) = ignore (check (setOpt' (fd, opt, v)))
        fun getBool (s, opt) = getInt (s, opt) <> 0
        fun setBool (s, opt, v) = setInt (s, opt, if v then 1 else 0)
      in
        fun getDEBUG s = getBool (s, N.optDebug)
        fun setDEBUG (s, v) = setBool (s, N.optDebug, v)
        fun getREUSEADDR s = getBool (s, N.optReuseAddr)
        fun setREUSEADDR (s, v) = setBool (s, N.optReuseAddr, v)
        fun getKEEPALIVE s = getBool (s, N.optKeepAlive)
        fun setKEEPALIVE (s, v) = setBool (s, N.optKeepAlive, v)
        fun getDONTROUTE s = getBool (s, N.optDontRoute)
        fun setDONTROUTE (s, v) = setBool (s, N.optDontRoute, v)
        fun getBROADCAST s = getBool (s, N.optBroadcast)
        fun setBROADCAST (s, v) = setBool (s, N.optBroadcast, v)
        fun getOOBINLINE s = getBool (s, N.optOobInline)
        fun setOOBINLINE (s, v) = setBool (s, N.optOobInline, v)
        fun getSNDBUF s = getInt (s, N.optSendBuffer)
        fun setSNDBUF (s, v) = setInt (s, N.optSendBuffer, v)
        fun getRCVBUF s = getInt (s, N.optReceiveBuffer)
        fun setRCVBUF (s, v) = setInt (s, N.optReceiveBuffer, v)
        fun getTYPE s : SOCK.sock_type = RuneNet.typeFromInt (getInt (s, N.optKind))
        fun getERROR s = getInt (s, N.optError) <> 0
        (* the layer reads lingering as 0 for off and the seconds plus one
           otherwise, and sets it off for a negative number *)
        fun getLINGER s =
          case getInt (s, N.optLinger) of
            0 => NONE
          | k => SOME (Time.fromSeconds (IntInf.fromInt (k - 1)))
        (* "If t is negative or too large, then the Time is raised": the
           system keeps the seconds in a C int *)
        fun setLINGER (s, NONE) = setInt (s, N.optLinger, ~1)
          | setLINGER (s, SOME t) =
              let val secs = Time.toSeconds t
              in
                if Time.< (t, Time.zeroTime) orelse IntInf.>= (secs, IntInf.pow (IntInf.fromInt 2, 31))
                then raise Time.Time
                else setInt (s, N.optLinger, IntInf.toInt secs)
              end
        fun 'af getSockName (SOCK fd : ('af, 'sock_type) sock) : 'af sock_addr = addrOf (fd, localName')
        fun 'af getPeerName (SOCK fd : ('af, 'sock_type) sock) : 'af sock_addr = addrOf (fd, peerName')
        (* the bytes that can be read at once (FIONREAD), and whether the
           next byte is the out-of-band mark (sockatmark) *)
        fun getNREAD (SOCK fd : ('af, 'sock_type) sock) = check (getOpt' (fd, N.optNread))
        fun getATMARK (SOCK fd : ('af, active stream) sock) = check (getOpt' (fd, N.optAtMark)) <> 0
      end
    end

    (* Waiting for sockets, on the poll of OS.IO, which would take a negative
       timeout for none: "This function raises SysErr ... if the timeout
       value is negative." *)
    fun select {rds : sock_desc list, wrs : sock_desc list, exs : sock_desc list, timeout} =
      let
        val () =
          case timeout of
            SOME t => if Time.< (t, Time.zeroTime) then raise N.invalid () else ()
          | NONE => ()
        fun descs (l, f) = List.map (fn d => f (valOf (RuneIODesc.pollDesc d))) l
        val all = descs (rds, RuneIODesc.pollIn) @ descs (wrs, RuneIODesc.pollOut)
                  @ descs (exs, RuneIODesc.pollPri)
        val ready = RuneIODesc.poll (all, timeout)
        fun pick test =
          List.map (fn info => RuneIODesc.pollToIODesc (RuneIODesc.infoToPollDesc info))
                   (List.filter test ready)
      in {rds = pick RuneIODesc.isIn, wrs = pick RuneIODesc.isOut, exs = pick RuneIODesc.isPri} end
  end
end

(* Socket: sockets of every family: addresses, options, connecting,
   listening, sending and receiving, and waiting for several at once.

   Implements: SOCKET

   Status: optional *)
structure Socket = RuneSocket
