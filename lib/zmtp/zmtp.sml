(* Zmtp: ZeroMQ's sockets over ZMTP 3.1 on `lib/net` (`NetDriver`,
   `NetDeadline`, `NetResolver`, `SockOpt`), supporting IPv4, IPv6, monotonic
   deadlines, byte-exact partial writes, strict NULL handshake validation,
   and deterministic `SimNet` testing.

   Implements: ZMTP *)
structure Zmtp :> ZMTP =
struct
  datatype kind = Router | Dealer | Rep | Req | Pub | Sub
  exception Error of string

  val maxMessageParts = 1024
  val maxMessageBytes = 33554432
  val maxTopicsPerPeer = 4096
  val maxIdentityBytes = 255

  fun kindName k =
    case k of Router => "ROUTER" | Dealer => "DEALER" | Rep => "REP" | Req => "REQ" | Pub => "PUB" | Sub => "SUB"

  fun lower s = String.map Char.toLower s
  fun upper s = String.map Char.toUpper s

  fun compatible (myKind : kind, peerType : string) : bool =
    let val pt = upper peerType in
      case myKind of
        Router => pt = "REQ" orelse pt = "DEALER" orelse pt = "ROUTER"
      | Dealer => pt = "REP" orelse pt = "DEALER" orelse pt = "ROUTER"
      | Rep    => pt = "REQ" orelse pt = "DEALER"
      | Req    => pt = "REP" orelse pt = "ROUTER"
      | Pub    => pt = "SUB" orelse pt = "XSUB"
      | Sub    => pt = "PUB" orelse pt = "XPUB"
    end

  datatype state = Greeting | Handshake | Ready | Closed

  type peer = {
    sock : NetDriver.sock,
    readBuf : Word8Array.array,
    greetBuf : ByteBuf.t,
    outFront : Word8VectorSlice.slice list ref,
    outBackRev : Word8VectorSlice.slice list ref,
    state : state ref,
    reader : ZmtpWire.reader ref,
    identity : string ref,
    topics : string list ref,
    topicCount : int ref,
    parts : string list ref,
    partsCount : int ref,
    partsBytes : int ref
  }

  type socket = {
    kind : kind,
    driver : NetDriver.t,
    listeners : NetDriver.sock list ref,
    closed : bool ref,
    peers : peer Queue.t ref,
    inbox : (string list * (peer * string list) option) Queue.t ref,
    counter : int ref,
    subscriptions : string Queue.t ref,
    last : (peer * string list) option ref,
    turn : int ref,
    identity : string option,
    port : int
  }

  fun stripBrackets host =
    let val n = size host in
      if n >= 2 andalso String.sub (host, 0) = #"[" andalso String.sub (host, n - 1) = #"]" then
        String.substring (host, 1, n - 2)
      else host
    end

  fun domainOf (addr : IpAddr.t) : NetDriver.domain =
    case IpAddr.version addr of IpAddr.V4 => NetDriver.Inet | IpAddr.V6 => NetDriver.Inet6

  fun queueBytes (p : peer, v : Word8Vector.vector) =
    if Word8Vector.length v > 0 then
      #outBackRev p := Word8VectorSlice.full v :: !(#outBackRev p)
    else ()

  fun queueString (p : peer, s : string) =
    queueBytes (p, Byte.stringToBytes s)

  fun hasOut (p : peer) =
    not (List.null (!(#outFront p))) orelse not (List.null (!(#outBackRev p)))

  fun normOut (p : peer) =
    case (!(#outFront p), !(#outBackRev p)) of
      (fs, []) => fs
    | (fs, back) =>
        let val all = fs @ List.rev back in
          #outFront p := all;
          #outBackRev p := [];
          all
        end

  fun dropSlices (slices, 0) = slices
    | dropSlices ([], _) = []
    | dropSlices (sl :: rest, n) =
        let val k = Word8VectorSlice.length sl in
          if n >= k then dropSlices (rest, n - k)
          else Word8VectorSlice.subslice (sl, n, NONE) :: rest
        end

  fun firstPieces (slices, k) =
    if k <= 0 then []
    else case slices of [] => [] | sl :: rest => sl :: firstPieces (rest, k - 1)

  fun shut (s : socket, p : peer) =
    if !(#state p) = Closed then ()
    else
      (#state p := Closed;
       #outFront p := [];
       #outBackRev p := [];
       #parts p := [];
       #partsCount p := 0;
       #partsBytes p := 0;
       #close (#driver s) (#sock p) handle NetError.Error _ => ())

  fun newPeer (s : socket, sock : NetDriver.sock) : peer =
    let
      val props = [("Socket-Type", kindName (#kind s))]
                  @ (case #identity s of SOME i => [("Identity", i)] | NONE => [])
      val initBuf = ByteBuf.new 128
      val () = (
        ByteBuf.pushString (initBuf, ZmtpWire.greeting {mechanism = "NULL", server = false});
        ByteBuf.pushString (initBuf, ZmtpWire.encode (ZmtpWire.ready props));
        if #kind s = Sub then
          List.app (fn t => ByteBuf.pushString (initBuf, ZmtpWire.encode (ZmtpWire.Command {name = "SUBSCRIBE", data = t})))
                   (Queue.toList (!(#subscriptions s)))
        else ()
      ) handle ZmtpWire.Malformed m => (#close (#driver s) sock handle NetError.Error _ => (); raise Error m)
      val p : peer = {
        sock = sock,
        readBuf = Word8Array.array (65536, 0w0),
        greetBuf = ByteBuf.new 64,
        outFront = ref [Word8VectorSlice.full (ByteBuf.toVector initBuf)],
        outBackRev = ref [],
        state = ref Greeting,
        reader = ref ZmtpWire.reader,
        identity = ref "",
        topics = ref [],
        topicCount = ref 0,
        parts = ref [],
        partsCount = ref 0,
        partsBytes = ref 0
      }
    in
      (SockOpt.apply (SockOpt.set (SockOpt.noDelay, true), #driver s, sock) handle NetError.Error _ => ());
      #peers s := Queue.enqueue (!(#peers s), p);
      p
    end

  fun bindOne (d : NetDriver.t, addr : IpAddr.t, port : int) : NetDriver.sock =
    let
      val sa = SockAddr.ip (addr, port)
      val h = #socket d (domainOf addr, NetDriver.Stream, 6)
    in
      ((SockOpt.apply (SockOpt.set (SockOpt.reuseAddress, true), d, h) handle NetError.Error _ => ());
       if addr = IpAddr.anyV6 then
         (SockOpt.apply (SockOpt.set (SockOpt.v6Only, false), d, h) handle NetError.Error _ => ())
       else ();
       #bind d (h, sa);
       #listen d (h, 1024);
       h)
      handle e => (#close d h handle NetError.Error _ => (); raise e)
    end

  fun listenAny (d : NetDriver.t, port : int) : NetDriver.sock list =
    let
      fun v4 p = [bindOne (d, IpAddr.anyV4, p)]
    in
      let val h6 = #socket d (NetDriver.Inet6, NetDriver.Stream, 6) in
        let
          val dual = (SockOpt.apply (SockOpt.set (SockOpt.v6Only, false), d, h6); true)
                     handle NetError.Error _ =>
                       (SockOpt.apply (SockOpt.set (SockOpt.v6Only, true), d, h6) handle NetError.Error _ => (); false)
          val () = (SockOpt.apply (SockOpt.set (SockOpt.reuseAddress, true), d, h6) handle NetError.Error _ => ())
          val () = #bind d (h6, SockAddr.ip (IpAddr.anyV6, port))
          val () = #listen d (h6, 1024)
        in
          if dual then [h6]
          else
            let
              val p6 = Option.getOpt (SockAddr.port (#localAddr d h6), port)
              val h4 = bindOne (d, IpAddr.anyV4, p6)
            in [h6, h4] end
        end
        handle NetError.Error _ => (#close d h6 handle NetError.Error _ => (); v4 port)
      end
      handle NetError.Error {kind = NetError.Unsupported, ...} => v4 port
    end

  fun listenAddresses (d : NetDriver.t, host : string, port : int) : NetDriver.sock list =
    if host = "*" orelse host = "" then
      listenAny (d, port)
    else
      let val h = stripBrackets host in
        case IpAddr.fromString h of
          SOME a => [bindOne (d, a, port)]
        | NONE =>
            let
              val addrs = NetResolver.lookupHost h
              fun tryListen [] = NetError.raiseKind (NetError.NameNotFound, "bind", NONE)
                | tryListen [a] = [bindOne (d, a, port)]
                | tryListen (a :: rest) =
                    ([bindOne (d, a, port)]
                     handle NetError.Error _ => tryListen rest)
            in
              tryListen addrs
            end
      end

  fun bind (k, {host, port}) =
    let
      val () = if port < 0 orelse port > 65535 then raise Error "bind: port out of range" else ()
      val d = NetDriver.current ()
      val handles =
        listenAddresses (d, host, port)
        handle Error m => raise Error m
             | NetError.Error e => raise Error ("bind: " ^ NetError.toString e)
             | Domain => raise Error "bind: invalid address or port"
      val boundPort =
        case handles of
          h :: _ =>
            (Option.getOpt (SockAddr.port (#localAddr d h), port)
             handle NetError.Error _ => port)
        | [] => port
    in
      {
        kind = k,
        driver = d,
        listeners = ref handles,
        closed = ref false,
        peers = ref Queue.empty,
        inbox = ref Queue.empty,
        counter = ref 0,
        subscriptions = ref Queue.empty,
        last = ref NONE,
        turn = ref 0,
        identity = NONE,
        port = boundPort
      }
    end

  fun connect (k, {host, port}, {identity}) =
    let
      val () = if port <= 0 orelse port > 65535 then raise Error "connect: port out of range" else ()
      val () =
        case identity of
          SOME i => if size i > maxIdentityBytes then raise Error "connect: identity exceeds 255 bytes" else ()
        | NONE => ()
      val d = NetDriver.current ()
      val cleanHost = stripBrackets host
      val addrs =
        (case IpAddr.fromString cleanHost of
           SOME a => [a]
         | NONE => NetResolver.lookupHost cleanHost)
        handle NetError.Error e => raise Error ("connect: " ^ NetError.toString e)
      fun tryConnect [] = raise Error "connect: no address resolved"
        | tryConnect (a :: rest) =
            let
              val sa = SockAddr.ip (a, port)
              val h = #socket d (domainOf a, NetDriver.Stream, 6)
            in
              ((SockOpt.apply (SockOpt.set (SockOpt.noDelay, true), d, h) handle NetError.Error _ => ());
               #connect d (h, sa, NetDeadline.never);
               h)
              handle NetError.Error e =>
                (#close d h handle NetError.Error _ => ();
                 case rest of
                   [] => raise Error ("connect: " ^ NetError.toString e)
                 | _ => tryConnect rest)
            end
      val h =
        tryConnect addrs
        handle Error m => raise Error m
             | NetError.Error e => raise Error ("connect: " ^ NetError.toString e)
             | Domain => raise Error "connect: invalid address or port"
      val s : socket = {
        kind = k,
        driver = d,
        listeners = ref [],
        closed = ref false,
        peers = ref Queue.empty,
        inbox = ref Queue.empty,
        counter = ref 0,
        subscriptions = ref Queue.empty,
        last = ref NONE,
        turn = ref 0,
        identity = identity,
        port = port
      }
    in
      ignore (newPeer (s, h));
      s
    end

  fun port (s : socket) = #port s

  fun subscribe (s : socket, prefix) =
    if !(#closed s) then raise Error "subscribe: socket is closed"
    else if #kind s <> Sub then raise Error "subscribe: not a SUB socket"
    else
      let
        val frame =
          ZmtpWire.encode (ZmtpWire.Command {name = "SUBSCRIBE", data = prefix})
          handle ZmtpWire.Malformed m => raise Error m
      in
        #subscriptions s := Queue.enqueue (!(#subscriptions s), prefix);
        List.app (fn p => if !(#state p) <> Closed then queueString (p, frame) else ())
                 (Queue.toList (!(#peers s)))
      end

  fun live (s : socket) = List.filter (fn p => !(#state p) <> Closed) (Queue.toList (!(#peers s)))

  fun encodeMessage parts =
    ZmtpWire.message parts
    handle ZmtpWire.Malformed m => raise Error m

  fun send (s : socket, parts) =
    if !(#closed s) then raise Error "send: socket is closed"
    else
      case #kind s of
        Router =>
          (case parts of
             id :: rest =>
               (case List.find (fn p => !(#state p) = Ready andalso !(#identity p) = id) (Queue.toList (!(#peers s))) of
                  SOME p => queueString (p, encodeMessage rest)
                | NONE => ())
           | [] => ())
      | Dealer =>
          (case live s of
             [] => ()
           | ps =>
               let
                 val count = List.length ps
                 val idx = !(#turn s) mod count
                 val p = List.nth (ps, idx)
               in
                 #turn s := (idx + 1) mod count;
                 queueString (p, encodeMessage parts)
               end)
      | Req =>
          (case live s of
             p :: _ => queueString (p, encodeMessage ("" :: parts))
           | [] => ())
      | Rep =>
          (case !(#last s) of
             SOME (p, envelope) =>
               (#last s := NONE;
                if !(#state p) <> Closed then queueString (p, encodeMessage (envelope @ parts)) else ())
           | NONE => raise Error "send: a REP socket has no request to answer")
      | Pub =>
          let
            val first = case parts of x :: _ => x | [] => ""
            val msg = encodeMessage parts
          in
            List.app (fn p =>
              if !(#state p) = Ready andalso List.exists (fn t => String.isPrefix t first) (!(#topics p)) then
                queueString (p, msg)
              else ()) (Queue.toList (!(#peers s)))
          end
      | Sub => raise Error "send: a SUB socket does not send"

  fun receive (s : socket) =
    case Queue.dequeue (!(#inbox s)) of
      NONE => NONE
    | SOME ((m, envOpt), rest) =>
        (#inbox s := rest;
         (case envOpt of SOME env => #last s := SOME env | NONE => ());
         SOME m)

  fun addTopic (s : socket, p : peer, topic : string) =
    if List.exists (fn t => t = topic) (!(#topics p)) then ()
    else if !(#topicCount p) >= maxTopicsPerPeer then shut (s, p)
    else (#topics p := topic :: !(#topics p); #topicCount p := !(#topicCount p) + 1)

  fun removeTopic (p : peer, topic : string) =
    let
      val filtered = List.filter (fn t => t <> topic) (!(#topics p))
    in
      #topics p := filtered;
      #topicCount p := List.length filtered
    end

  (* a whole message from a peer, as the socket's kind receives it *)
  fun deliver (s : socket, p : peer, parts) =
    let fun put (m, envOpt) = #inbox s := Queue.enqueue (!(#inbox s), (m, envOpt)) in
      case #kind s of
        Router => put (!(#identity p) :: parts, NONE)
      | Rep =>
          let
            fun split ([], _) = NONE
              | split ("" :: rest, env) = SOME (rev ("" :: env), rest)
              | split (x :: rest, env) = split (rest, x :: env)
          in
            case split (parts, []) of
              SOME (envelope, body) => put (body, SOME (p, envelope))
            | NONE => put (parts, SOME (p, []))
          end
      | Req => put (case parts of "" :: rest => rest | _ => parts, NONE)
      | Pub =>
          (* a subscription of ZMTP 3.0: 1 or 0 and the prefix *)
          (case parts of
             [m] =>
               if size m > 0 andalso String.sub (m, 0) = #"\001" then
                 addTopic (s, p, String.extract (m, 1, NONE))
               else if size m > 0 andalso String.sub (m, 0) = #"\000" then
                 removeTopic (p, String.extract (m, 1, NONE))
               else ()
           | _ => ())
      | _ => put (parts, NONE)
    end

  fun findProp (props : (string * string) list, keyLower : string) : string option =
    Option.map #2 (List.find (fn (k, _) => lower k = keyLower) props)

  fun handle' (s : socket, p : peer, f) =
    case (!(#state p), f) of
      (Handshake, ZmtpWire.Command {name = "READY", data}) =>
        (case (SOME (ZmtpWire.properties data) handle ZmtpWire.Malformed _ => NONE) of
           NONE => shut (s, p)
         | SOME props =>
             let
               val typeOk =
                 case findProp (props, "socket-type") of
                   SOME pt => compatible (#kind s, pt)
                 | NONE => false
               val given = Option.getOpt (findProp (props, "identity"), "")
             in
               if not typeOk orelse size given > maxIdentityBytes then shut (s, p)
               else
                 let
                   val id =
                     if given <> "" then given
                     else
                       let
                         val () = #counter s := !(#counter s) + 1
                         val b = ByteBuf.new 5
                       in
                         ByteBuf.pushByte (b, 0w0);
                         ByteBuf.pushU32BE (b, Word32.fromInt (!(#counter s)));
                         Byte.bytesToString (ByteBuf.toVector b)
                       end
                 in
                   #identity p := id;
                   #state p := Ready
                 end
             end)
    | (Handshake, _) => shut (s, p)
    | (Ready, ZmtpWire.Data {more, body}) =>
        let
          val nextCount = !(#partsCount p) + 1
          val bodyLen = size body
        in
          if nextCount > maxMessageParts orelse bodyLen > maxMessageBytes - !(#partsBytes p) then
            shut (s, p)
          else if more then
            (#parts p := body :: !(#parts p);
             #partsCount p := nextCount;
             #partsBytes p := !(#partsBytes p) + bodyLen)
          else
            let val msg = rev (body :: !(#parts p)) in
              #parts p := [];
              #partsCount p := 0;
              #partsBytes p := 0;
              deliver (s, p, msg)
            end
        end
    | (Ready, ZmtpWire.Command {name = "PING", data}) =>
        if size data < 2 orelse size data > 18 then shut (s, p)
        else
          let
            val context = String.extract (data, 2, NONE)
            val pong = ZmtpWire.encode (ZmtpWire.Command {name = "PONG", data = context})
              handle ZmtpWire.Malformed _ => ""
          in
            if pong <> "" then queueString (p, pong) else ()
          end
    | (Ready, ZmtpWire.Command {name = "PONG", ...}) => ()
    | (Ready, ZmtpWire.Command {name = "SUBSCRIBE", data}) =>
        if #kind s = Pub then addTopic (s, p, data) else ()
    | (Ready, ZmtpWire.Command {name = "CANCEL", data}) =>
        if #kind s = Pub then removeTopic (p, data) else ()
    | (Ready, ZmtpWire.Command {name = "READY", ...}) => shut (s, p)
    | (_, ZmtpWire.Command {name = "ERROR", ...}) => shut (s, p)
    | (Ready, ZmtpWire.Command _) => ()
    | (Greeting, _) => ()
    | (Closed, _) => ()

  fun absorbSlice (s : socket, p : peer, sl : Word8ArraySlice.slice) =
    let
      val len = Word8ArraySlice.length sl
      val off = ref 0
      val () =
        if !(#state p) = Greeting then
          let
            val have = ByteBuf.length (#greetBuf p)
            val need = Int.min (64 - have, len)
            val () =
              if need > 0 then
                let val piece = Word8ArraySlice.vector (Word8ArraySlice.subslice (sl, 0, SOME need)) in
                  ByteBuf.pushBytes (#greetBuf p, piece);
                  off := need
                end
              else ()
          in
            if ByteBuf.length (#greetBuf p) = 64 then
              case ZmtpWire.readGreeting (Byte.bytesToString (ByteBuf.toVector (#greetBuf p))) of
                SOME {mechanism = "NULL", server = false, ...} => #state p := Handshake
              | _ => shut (s, p)
            else ()
          end
        else ()
    in
      if (!(#state p) = Handshake orelse !(#state p) = Ready) andalso !off < len then
        let
          val rem = Byte.unpackString (Word8ArraySlice.subslice (sl, !off, NONE))
          val (frames, rest) = ZmtpWire.feed (!(#reader p), rem)
        in
          #reader p := rest;
          List.app (fn f => if !(#state p) <> Closed then handle' (s, p, f) else ()) frames
        end
        handle ZmtpWire.Malformed _ => shut (s, p)
      else ()
    end

  fun flushPeer (s : socket, p : peer) : unit =
    if !(#state p) = Closed then ()
    else
      case normOut p of
        [] => ()
      | slices =>
          (case #trySend (#driver s) (#sock p, firstPieces (slices, 1024)) of
             NONE => ()
           | SOME n =>
               if n <= 0 then ()
               else (#outFront p := dropSlices (slices, n); flushPeer (s, p)))
          handle NetError.Error _ => shut (s, p)

  fun readPeer (s : socket, p : peer, limit : int) : unit =
    if limit <= 0 orelse !(#state p) = Closed then ()
    else
      let
        val res =
          (SOME (#tryRecv (#driver s) (#sock p, Word8ArraySlice.full (#readBuf p))))
          handle NetError.Error _ => (shut (s, p); NONE)
      in
        case res of
          NONE => ()
        | SOME NONE => ()
        | SOME (SOME 0) => shut (s, p)
        | SOME (SOME n) =>
            (absorbSlice (s, p, Word8ArraySlice.subslice (Word8ArraySlice.full (#readBuf p), 0, SOME n));
             if !(#state p) <> Closed andalso hasOut p then flushPeer (s, p) else ();
             readPeer (s, p, limit - 1))
      end

  fun acceptAll (s : socket, lh : NetDriver.sock, limit : int) : unit =
    if limit <= 0 orelse !(#closed s) then ()
    else
      let
        val res =
          (#tryAccept (#driver s) lh)
          handle NetError.Error _ => NONE
      in
        case res of
          NONE => ()
        | SOME (ch, _) =>
            (ignore (newPeer (s, ch));
             acceptAll (s, lh, limit - 1))
      end

  fun deadlineOn (d : NetDriver.t, timeout : Time.time option) : NetDeadline.t =
    case timeout of
      NONE => NetDeadline.never
    | SOME t =>
        let
          val now = #now d ()
          val maxT = Time.fromMicroseconds (IntInf.fromInt (valOf Int.maxInt))
        in
          if Time.<= (t, Time.zeroTime) then NetDeadline.at now
          else NetDeadline.at (Time.+ (now, t) handle Time.Time => maxT)
        end

  fun isExpired (d : NetDriver.t, dl : NetDeadline.t) : bool =
    case NetDeadline.instant dl of
      NONE => false
    | SOME t => not (Time.< (#now d (), t))

  fun driveSockets (ss : socket list, timeout : Time.time option, stopCond : unit -> bool) : unit =
    case ss of
      [] => ()
    | first :: _ =>
        let
          val d = #driver first
          val dl = deadlineOn (d, timeout)
          val poller = #poller d ()
          val registered : (NetDriver.sock * int) list ref = ref []

          fun stepAll () =
            List.app (fn s =>
              if !(#closed s) then ()
              else
                (List.app (fn lh => acceptAll (s, lh, 64)) (!(#listeners s));
                 List.app (fn p => (flushPeer (s, p); readPeer (s, p, 64))) (Queue.toList (!(#peers s)));
                 #peers s := Queue.fromList (List.filter (fn p => !(#state p) <> Closed) (Queue.toList (!(#peers s))))))
              ss

          fun collectDesired () : (NetDriver.sock * int) list =
            let
              fun addOne (h, ev, acc) =
                if List.exists (fn (h', _) => h' = h) acc then acc else (h, ev) :: acc
            in
              List.foldl (fn (s, acc) =>
                if !(#closed s) then acc
                else
                  let
                    val acc1 = List.foldl (fn (lh, a) => addOne (lh, NetDriver.readable, a)) acc (!(#listeners s))
                  in
                    List.foldl (fn (p, a) =>
                      if !(#state p) = Closed then a
                      else
                        let val ev = NetDriver.readable + (if hasOut p then NetDriver.writable else 0)
                        in addOne (#sock p, ev, a) end) acc1 (Queue.toList (!(#peers s)))
                  end) [] ss
            end

          fun syncPoller () : bool =
            let
              val desired = collectDesired ()
              val old = !registered
              val () =
                List.app (fn (h, _) =>
                  if List.exists (fn (h', _) => h' = h) desired then ()
                  else (#update poller (h, 0, 0) handle NetError.Error _ => ())) old
              val () =
                List.app (fn (h, ev) =>
                  case List.find (fn (h', _) => h' = h) old of
                    SOME (_, oldEv) => if oldEv = ev then () else (#update poller (h, ev, h) handle NetError.Error _ => ())
                  | NONE => (#update poller (h, ev, h) handle NetError.Error _ => ())) desired
            in
              registered := desired;
              not (List.null desired)
            end

          fun go () =
            (stepAll ();
             if stopCond () orelse isExpired (d, dl) then ()
             else
               let val hasFds = syncPoller () in
                 if not hasFds then
                   (case NetDeadline.instant dl of
                      SOME _ => (#sleep d dl handle NetError.Error _ => ())
                    | NONE => ())
                 else
                   ((ignore (#wait poller (dl, 128)) handle NetError.Error _ => ());
                    go ())
               end)

          fun cleanup () = #close poller () handle NetError.Error _ => ()
        in
          (go () before cleanup ()) handle e => (cleanup (); raise e)
        end

  fun wait ([], _) = []
    | wait (ss, timeout) =
        let
          fun hasInbox () = List.exists (fn s => not (Queue.isEmpty (!(#inbox s)))) ss
        in
          driveSockets (ss, timeout, hasInbox);
          List.filter (fn s => not (Queue.isEmpty (!(#inbox s)))) ss
        end

  fun flush (s : socket, timeout) =
    let
      fun allFlushed () =
        !(#closed s) orelse
        List.all (fn p => !(#state p) = Closed orelse not (hasOut p)) (Queue.toList (!(#peers s)))
    in
      driveSockets ([s], timeout, allFlushed)
    end

  fun close (s : socket) =
    if !(#closed s) then ()
    else
      (#closed s := true;
       List.app (fn p => shut (s, p)) (Queue.toList (!(#peers s)));
       #peers s := Queue.empty;
       #inbox s := Queue.empty;
       #last s := NONE;
       List.app (fn lh => (#close (#driver s) lh handle NetError.Error _ => ())) (!(#listeners s));
       #listeners s := [])
end
