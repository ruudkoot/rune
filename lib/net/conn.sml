(* The connections and listeners of stream sockets, whole: the library's
   own (Tcp, UnixSocket, NetLoop and NetCompat make them and take them
   apart); a program sees NetConn, below. *)
structure NetConnImpl =
struct
  (* onClose: what a loop that waits on the socket does before it is
     closed (NetLoop): its operations fail with Closed (R4) *)
  datatype conn = Conn of {driver : NetDriver.t, sock : int ref,
                           readDeadline : NetDeadline.t ref, writeDeadline : NetDeadline.t ref,
                           localCache : SockAddr.t option ref, peerCache : SockAddr.t option ref,
                           onClose : (unit -> unit) list ref}

  datatype listener = Listener of {driver : NetDriver.t, handles : int list ref, addrs : SockAddr.t list,
                                   poller : NetDriver.poller option ref, onClose : (unit -> unit) list ref}

  fun make (driver, h, peer) =
    Conn {driver = driver, sock = ref h, readDeadline = ref NetDeadline.never,
          writeDeadline = ref NetDeadline.never, localCache = ref NONE, peerCache = ref peer, onClose = ref []}

  fun makeListener (driver, handles, addrs) =
    Listener {driver = driver, handles = ref handles, addrs = addrs, poller = ref NONE, onClose = ref []}

  fun runClosers closers = let val fs = !closers in closers := []; List.app (fn f => f ()) fs end
  fun whenClosed (Conn {onClose, ...}, f) = onClose := f :: !onClose
  fun whenListenerClosed (Listener {onClose, ...}, f) = onClose := f :: !onClose

  fun closed operation = NetError.raiseKind (NetError.Closed, operation, NONE)

  fun handleOf (Conn {sock, ...}, operation) = let val h = !sock in if h < 0 then closed operation else h end
  fun driverOf (Conn {driver, ...}) = driver
  fun readDeadlineOf (Conn {readDeadline, ...}) = !readDeadline
  fun writeDeadlineOf (Conn {writeDeadline, ...}) = !writeDeadline
  fun listenerHandles (Listener {handles, ...}) = !handles
  fun listenerDriver (Listener {driver, ...}) = driver

  fun accept' (Listener {driver, handles, poller, ...}, d) =
    case !handles of
      [] => closed "accept"
    | [h] => let val (c, peer) = #accept driver (h, d) in make (driver, c, SOME peer) end
    | hs =>
        if NetDeadline.expired d then NetError.raiseKind (NetError.TimedOut, "accept", NONE)
        else
          let
            val p = case !poller of
                      SOME p => p
                    | NONE =>
                        let val p = #poller driver ()
                        in
                          (List.app (fn (i, h) => #update p (h, NetDriver.readable, i))
                                    (ListPair.zip (List.tabulate (length hs, fn i => i), hs));
                           poller := SOME p; p)
                          handle e => (#close p () handle _ => (); raise e)
                        end
            val hArr = Array.fromList hs
            fun first [] = NONE
              | first (h :: rest) = case #tryAccept driver h of SOME got => SOME got | NONE => first rest
            fun tryReady [] = NONE
              | tryReady ((tok, _) :: rest) =
                  if tok >= 0 andalso tok < Array.length hArr then
                    (case #tryAccept driver (Array.sub (hArr, tok)) of
                       SOME got => SOME got
                     | NONE => tryReady rest)
                  else tryReady rest
            fun loop ready =
              if null (!handles) then closed "accept"
              else
                case (case tryReady ready of SOME got => SOME got | NONE => first (!handles)) of
                  SOME (c, peer) => make (driver, c, SOME peer)
                | NONE =>
                    if NetDeadline.expired d then NetError.raiseKind (NetError.TimedOut, "accept", NONE)
                    else
                      let val evs = #wait p (d, 8)
                      in if null (!handles) then closed "accept" else loop evs end
          in loop [] end

  fun accept l = accept' (l, NetDeadline.never)
  fun listenerAddresses (Listener {addrs, ...}) = addrs
  fun closeListener (Listener {driver, handles, poller, onClose, ...}) =
    let val hs = !handles
    in
      handles := [];
      (runClosers onClose handle _ => ());
      (case !poller of SOME p => (poller := NONE; #close p () handle _ => ()) | NONE => ());
      List.app (fn h => #close driver h handle NetError.Error _ => ()) hs
    end

  fun read (c as Conn {driver, readDeadline, ...}, sl) =
    if Word8ArraySlice.length sl = 0 then (ignore (handleOf (c, "read")); 0)
    else #recv driver (handleOf (c, "read"), sl, !readDeadline)

  fun readVec (c, n) =
    if n < 0 orelse n > Word8Vector.maxLen then raise Size
    else
      let
        val a = Word8Array.array (n, 0w0)
        val k = read (c, Word8ArraySlice.full a)
      in Word8ArraySlice.vector (Word8ArraySlice.slice (a, 0, SOME k)) end

  fun readExactly (c, sl) =
    let
      val total = Word8ArraySlice.length sl
      fun loop k =
        if k >= total then ()
        else
          case read (c, Word8ArraySlice.subslice (sl, k, NONE)) of
            0 => raise NetError.Error {kind = NetError.UnexpectedEnd, operation = "read", address = NONE, transferred = k}
          | n => loop (k + n)
    in loop 0 end

  fun drop (slices, 0) = slices
    | drop ([], _) = []
    | drop (sl :: rest, n) =
        let val k = Word8VectorSlice.length sl
        in if n >= k then drop (rest, n - k) else Word8VectorSlice.subslice (sl, n, NONE) :: rest end
  (* at most 1024 slices a call, as the driver's send takes *)
  fun firstPieces (slices, k) = if k = 0 then [] else case slices of [] => [] | s :: r => s :: firstPieces (r, k - 1)

  fun writeSome (c as Conn {driver, writeDeadline, ...}, slices) =
    #send driver (handleOf (c, "write"), slices, !writeDeadline)
  fun write (c, slices) =
    let val nonEmpty = List.filter (fn sl => Word8VectorSlice.length sl > 0) slices
    in
      if null nonEmpty then (ignore (handleOf (c, "write")); 0)
      else writeSome (c, firstPieces (nonEmpty, 1024))
    end
  fun writeArr (c as Conn {driver, writeDeadline, ...}, sl) =
    if Word8ArraySlice.length sl = 0 then (ignore (handleOf (c, "write")); 0)
    else #sendArr driver (handleOf (c, "write"), sl, !writeDeadline)

  fun writeAll (c, slices) =
    let
      val nonEmpty = List.filter (fn sl => Word8VectorSlice.length sl > 0) slices
      fun loop ([], _) = ()
        | loop (left, moved) =
            let val n = writeSome (c, firstPieces (left, 1024))
                        handle NetError.Error {kind, operation, address, transferred} =>
                          raise NetError.Error {kind = kind, operation = operation, address = address,
                                                transferred = moved + transferred}
            in
              if n <= 0 then
                raise NetError.Error {kind = NetError.UnexpectedEnd, operation = "write", address = NONE, transferred = moved}
              else loop (drop (left, n), moved + n)
            end
    in
      if null nonEmpty then ignore (handleOf (c, "write"))
      else loop (nonEmpty, 0)
    end
  fun writeString (c, text) = writeAll (c, [Word8VectorSlice.full (Byte.stringToBytes text)])

  fun sendFile (c as Conn {driver, writeDeadline, ...}, {file, offset, length}) =
    let
      val () = ignore (handleOf (c, "sendFile"))
      val () =
        if Position.< (offset, Position.fromInt 0) then
          NetError.raiseKind (NetError.Other NONE, "sendFile", NONE)
        else ()
      val fd = SysWord.toInt (Posix.FileSys.fdToWord file)
      fun writeArrAll (sl, baseSent) =
        let
          val total = Word8ArraySlice.length sl
          fun go off =
            if off >= total then ()
            else
              let
                val k =
                  #sendArr driver (handleOf (c, "sendFile"), Word8ArraySlice.subslice (sl, off, NONE), !writeDeadline)
                  handle NetError.Error {kind, operation, address, transferred} =>
                    raise NetError.Error {kind = kind, operation = operation, address = address,
                                          transferred = baseSent + off + transferred}
              in
                if k <= 0 then
                  raise NetError.Error {kind = NetError.UnexpectedEnd, operation = "sendFile", address = NONE,
                                        transferred = baseSent + off}
                else go (off + k)
              end
        in go 0 end
      (* by reading and writing, where the system has no copy of its own *)
      fun copy () =
        let
          val _ =
            Posix.IO.lseek (file, offset, Posix.IO.SEEK_SET)
            handle OS.SysErr (_, SOME e) => NetError.raiseKind (NetError.fromSysError e, "sendFile", NONE)
                 | OS.SysErr (_, NONE) => NetError.raiseKind (NetError.Other NONE, "sendFile", NONE)
          val buffer = Word8Array.array (65536, 0w0)
          fun loop sent =
            if sent >= length then sent
            else
              let
                val n =
                  Posix.IO.readArr (file, Word8ArraySlice.slice (buffer, 0, SOME (Int.min (65536, length - sent))))
                  handle OS.SysErr (_, SOME e) =>
                           raise NetError.Error {kind = NetError.fromSysError e, operation = "sendFile",
                                                 address = NONE, transferred = sent}
                       | OS.SysErr (_, NONE) =>
                           raise NetError.Error {kind = NetError.Other NONE, operation = "sendFile",
                                                 address = NONE, transferred = sent}
              in
                if n = 0 then sent
                else (writeArrAll (Word8ArraySlice.slice (buffer, 0, SOME n), sent); loop (sent + n))
              end
        in loop 0 end
      fun system sent =
        if sent >= length then sent
        else
          let
            val k =
              #sendFile driver (handleOf (c, "sendFile"), fd, Position.+ (offset, Position.fromInt sent),
                                length - sent, !writeDeadline)
              handle NetError.Error {kind, operation, address, transferred} =>
                raise NetError.Error {kind = kind, operation = operation, address = address,
                                      transferred = sent + transferred}
          in
            if k = 0 then sent else system (sent + k)
          end
    in
      if length <= 0 then 0
      else system 0 handle NetError.Error {kind = NetError.Unsupported, ...} => copy ()
    end

  fun shutdownWrite (c as Conn {driver, ...}) = #shutdown driver (handleOf (c, "shutdown"), 1)

  fun close (Conn {driver, sock, onClose, ...}) =
    let val h = !sock
    in if h < 0 then () else (sock := ~1; (runClosers onClose handle _ => ()); #close driver h) end

  fun isClosed (Conn {sock, ...}) = !sock < 0

  (* the handle given up to another owner: the connection closed without
     closing the socket *)
  fun release (c as Conn {sock, onClose, ...}) =
    let val h = handleOf (c, "release") in sock := ~1; (runClosers onClose handle _ => ()); h end

  fun abort (c as Conn {driver, sock, ...}) =
    if !sock < 0 then ()
    else ((SockOpt.apply (SockOpt.set (SockOpt.linger, SOME Time.zeroTime), driver, !sock)
           handle NetError.Error _ => ());
          close c)

  fun localAddr (c as Conn {driver, localCache, ...}) =
    case !localCache of
      SOME a => a
    | NONE => let val a = #localAddr driver (handleOf (c, "localAddr")) in localCache := SOME a; a end

  fun peerAddr (c as Conn {driver, peerCache, ...}) =
    case !peerCache of
      SOME a => a
    | NONE => let val a = #peerAddr driver (handleOf (c, "peerAddr")) in peerCache := SOME a; a end

  val getReadDeadline = readDeadlineOf
  val getWriteDeadline = writeDeadlineOf
  fun setReadDeadline (Conn {readDeadline, ...}, d) = readDeadline := d
  fun setWriteDeadline (Conn {writeDeadline, ...}, d) = writeDeadline := d
  fun setDeadline (c, d) = (setReadDeadline (c, d); setWriteDeadline (c, d))

  fun get (c as Conn {driver, ...}, k) = SockOpt.read (k, driver, handleOf (c, "get " ^ SockOpt.name k))
  fun set (c as Conn {driver, ...}, k, v) = SockOpt.apply (SockOpt.set (k, v), driver, handleOf (c, "set " ^ SockOpt.name k))
  fun getListener (Listener {driver, handles, ...}, k) =
    case !handles of
      h :: _ => SockOpt.read (k, driver, h)
    | [] => closed ("get " ^ SockOpt.name k)

  fun toStream c =
    NetStream.make {name = (SockAddr.toString (peerAddr c) handle NetError.Error _ => "connection"),
                    read = fn sl => read (c, sl),
                    write = fn slices => write (c, slices),
                    shutdownWrite = fn () => shutdownWrite c,
                    close = fn () => close c,
                    setReadDeadline = fn d => setReadDeadline (c, d),
                    setWriteDeadline = fn d => setWriteDeadline (c, d)}
end

(* Implements: NET_CONN *)
structure NetConn :> NET_CONN where type conn = NetConnImpl.conn where type listener = NetConnImpl.listener =
  NetConnImpl
