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
        let
          val p = case !poller of
                    SOME p => p
                  | NONE =>
                      let val p = #poller driver ()
                      in List.app (fn (i, h) => #update p (h, NetDriver.readable, i))
                                  (ListPair.zip (List.tabulate (length hs, fn i => i), hs));
                         poller := SOME p; p
                      end
          fun first [] = NONE
            | first (h :: rest) = case #tryAccept driver h of SOME got => SOME got | NONE => first rest
          fun loop () =
            case first (!handles) of
              SOME (c, peer) => make (driver, c, SOME peer)
            | NONE =>
                if NetDeadline.expired d then NetError.raiseKind (NetError.TimedOut, "accept", NONE)
                else (ignore (#wait p (d, 8)); if null (!handles) then closed "accept" else loop ())
        in loop () end

  fun accept l = accept' (l, NetDeadline.never)
  fun listenerAddresses (Listener {addrs, ...}) = addrs
  fun closeListener (Listener {driver, handles, poller, onClose, ...}) =
    (runClosers onClose;
     List.app (fn h => #close driver h handle NetError.Error _ => ()) (!handles);
     handles := [];
     case !poller of SOME p => (#close p (); poller := NONE) | NONE => ())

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

  fun writeSome (c as Conn {driver, writeDeadline, ...}, slices) =
    #send driver (handleOf (c, "write"), slices, !writeDeadline)
  fun write (c, slices) =
    if List.all (fn sl => Word8VectorSlice.length sl = 0) slices then 0
    else writeSome (c, slices)
  fun writeArr (c as Conn {driver, writeDeadline, ...}, sl) =
    if Word8ArraySlice.length sl = 0 then 0 else #sendArr driver (handleOf (c, "write"), sl, !writeDeadline)

  fun drop (slices, 0) = slices
    | drop ([], _) = []
    | drop (sl :: rest, n) =
        let val k = Word8VectorSlice.length sl
        in if n >= k then drop (rest, n - k) else Word8VectorSlice.subslice (sl, n, NONE) :: rest end
  (* at most 1024 slices a call, as the driver's send takes *)
  fun firstPieces (slices, k) = if k = 0 then [] else case slices of [] => [] | s :: r => s :: firstPieces (r, k - 1)
  fun writeAll (c, slices) =
    let
      fun loop ([], _) = ()
        | loop (left, moved) =
            let val n = writeSome (c, firstPieces (left, 1024))
                        handle NetError.Error {kind, operation, address, transferred} =>
                          raise NetError.Error {kind = kind, operation = operation, address = address,
                                                transferred = moved + transferred}
            in loop (drop (left, n), moved + n) end
    in loop (List.filter (fn sl => Word8VectorSlice.length sl > 0) slices, 0) end
  fun writeString (c, text) = writeAll (c, [Word8VectorSlice.full (Byte.stringToBytes text)])

  fun sendFile (c as Conn {driver, writeDeadline, ...}, {file, offset, length}) =
    let
      val fd = SysWord.toInt (Posix.FileSys.fdToWord file)
      (* by reading and writing, where the system has no copy of its own *)
      fun copy () =
        let
          val _ = Posix.IO.lseek (file, offset, Posix.IO.SEEK_SET)
          val buffer = Word8Array.array (65536, 0w0)
          fun loop sent =
            if sent >= length then sent
            else
              case Posix.IO.readArr (file, Word8ArraySlice.slice (buffer, 0, SOME (Int.min (65536, length - sent)))) of
                0 => sent
              | n => (writeAll (c, [Word8VectorSlice.full (Word8ArraySlice.vector (Word8ArraySlice.slice (buffer, 0, SOME n)))]);
                      loop (sent + n))
        in loop 0 end
      fun system sent =
        if sent >= length then sent
        else
          case #sendFile driver (handleOf (c, "sendFile"), fd, Position.+ (offset, Position.fromInt sent),
                                 length - sent, !writeDeadline) of
            0 => sent
          | n => system (sent + n)
    in
      if length <= 0 then 0
      else system 0 handle NetError.Error {kind = NetError.Unsupported, ...} => copy ()
    end

  fun shutdownWrite (c as Conn {driver, ...}) = #shutdown driver (handleOf (c, "shutdown"), 1)

  fun close (Conn {driver, sock, onClose, ...}) =
    let val h = !sock
    in if h < 0 then () else (runClosers onClose; sock := ~1; #close driver h) end

  fun isClosed (Conn {sock, ...}) = !sock < 0

  (* the handle given up to another owner: the connection closed without
     closing the socket *)
  fun release (c as Conn {sock, onClose, ...}) =
    let val h = handleOf (c, "release") in runClosers onClose; sock := ~1; h end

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
                    write = fn slices => if List.all (fn sl => Word8VectorSlice.length sl = 0) slices then 0
                                         else writeSome (c, List.filter (fn sl => Word8VectorSlice.length sl > 0) slices),
                    shutdownWrite = fn () => shutdownWrite c,
                    close = fn () => close c,
                    setReadDeadline = fn d => setReadDeadline (c, d),
                    setWriteDeadline = fn d => setWriteDeadline (c, d)}
end

(* Implements: NET_CONN *)
structure NetConn :> NET_CONN where type conn = NetConnImpl.conn where type listener = NetConnImpl.listener =
  NetConnImpl
