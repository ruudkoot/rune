(* Zmtp: ZeroMQ's sockets over ZMTP 3.1 on `lib/net` (`Tcp`, `NetConn`,
   `NetLoop`, `NetDeadline`, `NetResolver`), supporting IPv4, IPv6, monotonic
   deadlines, and deterministic `SimNet` testing.

   Implements: ZMTP *)
structure Zmtp :> ZMTP =
struct
  datatype kind = Router | Dealer | Rep | Req | Pub | Sub
  exception Error of string

  fun kindName k =
    case k of Router => "ROUTER" | Dealer => "DEALER" | Rep => "REP" | Req => "REQ" | Pub => "PUB" | Sub => "SUB"

  datatype state = Greeting | Handshake | Ready | Closed

  type peer = {
    conn : NetConn.conn,
    readBuf : Word8Array.array,
    greetBuf : ByteBuf.t,
    outFront : Word8VectorSlice.slice list ref,
    outBackRev : Word8VectorSlice.slice list ref,
    state : state ref,
    reader : ZmtpWire.reader ref,
    identity : string ref,
    topics : string Queue.t ref,
    parts : string list ref
  }

  type socket = {
    kind : kind,
    listener : NetConn.listener option,
    loop : NetLoop.loop,
    peers : peer Queue.t ref,
    inbox : string list Queue.t ref,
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

  fun newPeer (s : socket, conn : NetConn.conn) : peer =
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
      ) handle ZmtpWire.Malformed m => raise Error m
      val p : peer = {
        conn = conn,
        readBuf = Word8Array.array (65536, 0w0),
        greetBuf = ByteBuf.new 64,
        outFront = ref [Word8VectorSlice.full (ByteBuf.toVector initBuf)],
        outBackRev = ref [],
        state = ref Greeting,
        reader = ref ZmtpWire.reader,
        identity = ref "",
        topics = ref Queue.empty,
        parts = ref []
      }
    in
      (NetConn.set (conn, SockOpt.noDelay, true) handle NetError.Error _ => ());
      #peers s := Queue.enqueue (!(#peers s), p);
      p
    end

  fun listenAddresses (host : string, port : int) : NetConn.listener =
    if host = "*" orelse host = "" then
      Tcp.listenAny port
    else
      let val h = stripBrackets host in
        case IpAddr.fromString h of
          SOME a => Tcp.listen (SockAddr.ip (a, port))
        | NONE =>
            let
              val addrs = NetResolver.lookupHost h
              fun tryListen [] = NetError.raiseKind (NetError.NameNotFound, "bind", NONE)
                | tryListen [a] = Tcp.listen (SockAddr.ip (a, port))
                | tryListen (a :: rest) =
                    (Tcp.listen (SockAddr.ip (a, port))
                     handle NetError.Error _ => tryListen rest)
            in
              tryListen addrs
            end
      end

  fun bind (k, {host, port}) =
    let
      val l =
        listenAddresses (host, port)
        handle Error m => raise Error m
             | NetError.Error e => raise Error ("bind: " ^ NetError.toString e)
      val boundPort =
        case NetConn.listenerAddresses l of
          a :: _ => Option.getOpt (SockAddr.port a, port)
        | [] => port
    in
      {
        kind = k,
        listener = SOME l,
        loop = NetLoop.create (),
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
      val cleanHost = stripBrackets host
      val conn =
        Tcp.connectHost' {
          host = cleanHost,
          port = port,
          resolver = NetResolver.system,
          family = NetResolver.AnyFamily,
          deadline = NetDeadline.never,
          attemptDelay = Tcp.defaultAttemptDelay,
          settings = [SockOpt.set (SockOpt.noDelay, true)]
        }
        handle NetError.Error e => raise Error ("connect: " ^ NetError.toString e)
      val s = {
        kind = k,
        listener = NONE,
        loop = NetLoop.create (),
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
      ignore (newPeer (s, conn));
      s
    end

  fun port (s : socket) = #port s

  fun subscribe (s : socket, prefix) =
    if #kind s <> Sub then raise Error "subscribe: not a SUB socket"
    else
      let
        val frame =
          ZmtpWire.encode (ZmtpWire.Command {name = "SUBSCRIBE", data = prefix})
          handle ZmtpWire.Malformed m => raise Error m
      in
        #subscriptions s := Queue.enqueue (!(#subscriptions s), prefix);
        List.app (fn p => queueString (p, frame)) (Queue.toList (!(#peers s)))
      end

  fun live (s : socket) = List.filter (fn p => !(#state p) <> Closed) (Queue.toList (!(#peers s)))

  fun encodeMessage parts =
    ZmtpWire.message parts
    handle ZmtpWire.Malformed m => raise Error m

  fun send (s : socket, parts) =
    case #kind s of
      Router =>
        (case parts of
           id :: rest =>
             (case List.find (fn p => !(#identity p) = id) (live s) of
                SOME p => queueString (p, encodeMessage rest)
              | NONE => ())
         | [] => ())
    | Dealer =>
        (case live s of
           [] => ()
         | ps =>
             let val p = List.nth (ps, !(#turn s) mod List.length ps) in
               #turn s := !(#turn s) + 1;
               queueString (p, encodeMessage parts)
             end)
    | Req =>
        (case live s of
           p :: _ => queueString (p, encodeMessage ("" :: parts))
         | [] => ())
    | Rep =>
        (case !(#last s) of
           SOME (p, envelope) => (#last s := NONE; queueString (p, encodeMessage (envelope @ parts)))
         | NONE => raise Error "send: a REP socket has no request to answer")
    | Pub =>
        let
          val first = case parts of x :: _ => x | [] => ""
          val msg = encodeMessage parts
        in
          List.app (fn p =>
            if List.exists (fn t => String.isPrefix t first) (Queue.toList (!(#topics p))) then
              queueString (p, msg)
            else ()) (live s)
        end
    | Sub => raise Error "send: a SUB socket does not send"

  fun receive (s : socket) =
    case Queue.dequeue (!(#inbox s)) of
      NONE => NONE
    | SOME (m, rest) => (#inbox s := rest; SOME m)

  fun shut (p : peer) =
    if !(#state p) = Closed then ()
    else (#state p := Closed; NetConn.close (#conn p) handle NetError.Error _ => ())

  (* a whole message from a peer, as the socket's kind receives it *)
  fun deliver (s : socket, p : peer, parts) =
    let fun put m = #inbox s := Queue.enqueue (!(#inbox s), m) in
      case #kind s of
        Router => put (!(#identity p) :: parts)
      | Rep =>
          let
            fun split ([], _) = NONE
              | split ("" :: rest, env) = SOME (rev ("" :: env), rest)
              | split (x :: rest, env) = split (rest, x :: env)
          in
            case split (parts, []) of
              SOME (envelope, body) => (#last s := SOME (p, envelope); put body)
            | NONE => (#last s := SOME (p, []); put parts)
          end
      | Req => put (case parts of "" :: rest => rest | _ => parts)
      | Pub =>
          (* a subscription of ZMTP 3.0: 1 or 0 and the prefix *)
          (case parts of
             [m] =>
               if size m > 0 andalso String.sub (m, 0) = #"\001" then
                 #topics p := Queue.enqueue (!(#topics p), String.extract (m, 1, NONE))
               else if size m > 0 andalso String.sub (m, 0) = #"\000" then
                 #topics p := Queue.fromList (List.filter (fn t => t <> String.extract (m, 1, NONE)) (Queue.toList (!(#topics p))))
               else ()
           | _ => ())
      | _ => put parts
    end

  fun handle' (s : socket, p : peer, f) =
    case (!(#state p), f) of
      (Handshake, ZmtpWire.Command {name = "READY", data}) =>
        let
          val props = ZmtpWire.properties data handle ZmtpWire.Malformed _ => []
          val given = case List.find (fn (k, _) => k = "Identity") props of SOME (_, v) => v | NONE => ""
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
    | (Ready, ZmtpWire.Data {more, body}) =>
        if more then #parts p := body :: !(#parts p)
        else (deliver (s, p, rev (body :: !(#parts p))); #parts p := [])
    | (Ready, ZmtpWire.Command {name = "PING", data}) =>
        let
          val context = if size data >= 2 then String.extract (data, 2, NONE) else ""
          val pong = ZmtpWire.encode (ZmtpWire.Command {name = "PONG", data = context})
            handle ZmtpWire.Malformed _ => ""
        in
          if pong <> "" then queueString (p, pong) else ()
        end
    | (Ready, ZmtpWire.Command {name = "SUBSCRIBE", data}) =>
        #topics p := Queue.enqueue (!(#topics p), data)
    | (Ready, ZmtpWire.Command {name = "CANCEL", data}) =>
        #topics p := Queue.fromList (List.filter (fn t => t <> data) (Queue.toList (!(#topics p))))
    | (_, ZmtpWire.Command {name = "ERROR", ...}) => shut p
    | _ => ()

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
                SOME {mechanism = "NULL", ...} => #state p := Handshake
              | _ => shut p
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
          List.app (fn f => handle' (s, p, f)) frames
        end
        handle ZmtpWire.Malformed _ => shut p
      else ()
    end

  fun takeAllOut (p : peer) : Word8VectorSlice.slice list =
    let val fs = normOut p in
      #outFront p := [];
      #outBackRev p := [];
      fs
    end

  fun deadlineOfTimeout NONE = NetDeadline.never
    | deadlineOfTimeout (SOME t) =
        if Time.<= (t, Time.zeroTime) then NetDeadline.now () else NetDeadline.after t

  (* what is left of the slices once n bytes of them are written *)
  fun unsent (slices, 0) = slices
    | unsent ([], _) = []
    | unsent (sl :: rest, n) =
        let val k = Word8VectorSlice.length sl
        in if n >= k then unsent (rest, n - k) else Word8VectorSlice.subslice (sl, n, NONE) :: rest end

  (* One poll may find several connections ready, and the loop stops at the
     first message: the others' bytes are then read, or written, and their
     functions not yet called. So nothing of a wait is left in the loop when
     it ends (finish): what was begun is cancelled or has completed, and each
     function is called, which begins nothing new once the wait is `over`. A
     read left there would lose its bytes to the next wait's, which reads into
     the same buffer. *)
  fun runLoopUntil (loop : NetLoop.loop, ss : socket list, timeout : Time.time option, stopCond : unit -> bool) =
    let
      val deadline = deadlineOfTimeout timeout
      val tickets : NetLoop.ticket list ref = ref []
      val over = ref false
      fun checkStop () = if not (!over) andalso stopCond () then NetLoop.stop loop else ()
      fun finish () =
        (over := true;
         List.app NetLoop.cancel (!tickets);
         NetLoop.runUntil (loop, NetDeadline.now ()))

      fun armWrite (p : peer) =
        if !over then ()
        else if !(#state p) = Closed then checkStop ()
        else
          case takeAllOut p of
            [] => checkStop ()
          | slices =>
              let
                val t =
                  NetLoop.write (loop, #conn p, slices, fn out =>
                    case out of
                      NetError.Done () => armWrite p
                    | NetError.Failed {kind = NetError.Cancelled, transferred, ...} =>
                        (* what was not written goes before what was queued since *)
                        #outFront p := unsent (slices, transferred) @ takeAllOut p
                    | NetError.Failed _ => (shut p; checkStop ()))
              in
                tickets := t :: !tickets
              end

      fun armRead (s : socket, p : peer) =
        if !over orelse !(#state p) = Closed then ()
        else
          let
            val t =
              NetLoop.read (loop, #conn p, Word8ArraySlice.full (#readBuf p), fn out =>
                case out of
                  NetError.Done 0 => (shut p; checkStop ())
                | NetError.Done n =>
                    (absorbSlice (s, p, Word8ArraySlice.subslice (Word8ArraySlice.full (#readBuf p), 0, SOME n));
                     if !(#state p) <> Closed andalso hasOut p then armWrite p else ();
                     checkStop ();
                     if !(#state p) <> Closed andalso not (stopCond ()) then armRead (s, p) else ())
                | NetError.Failed {kind = NetError.Cancelled, ...} => ()
                | NetError.Failed _ => (shut p; checkStop ()))
          in
            tickets := t :: !tickets
          end

      fun armSocket (s : socket) =
        let
          val () = #peers s := Queue.fromList (List.filter (fn p => !(#state p) <> Closed) (Queue.toList (!(#peers s))))
          val () =
            case #listener s of
              NONE => ()
            | SOME l =>
                let
                  val t =
                    NetLoop.acceptEach (loop, l, fn out =>
                      case out of
                        NetError.Done conn =>
                          ((NetConn.set (conn, SockOpt.noDelay, true) handle NetError.Error _ => ());
                           let val p = newPeer (s, conn) in
                             armWrite p;
                             armRead (s, p)
                           end)
                      | NetError.Failed _ => ())
                in
                  tickets := t :: !tickets
                end
          val () = List.app (fn p => (armWrite p; armRead (s, p))) (Queue.toList (!(#peers s)))
        in
          ()
        end

      val () = List.app armSocket ss
      val () = checkStop ()
      val () =
        NetLoop.runUntil (loop, deadline)
        handle e => (finish (); raise e)
      val () = finish ()
    in
      List.app (fn s => #peers s := Queue.fromList (List.filter (fn p => !(#state p) <> Closed) (Queue.toList (!(#peers s))))) ss
    end

  fun wait ([], _) = []
    | wait (ss as (first :: _), timeout) =
        let
          fun hasInbox () = List.exists (fn s => not (Queue.isEmpty (!(#inbox s)))) ss
        in
          runLoopUntil (#loop first, ss, timeout, hasInbox);
          List.filter (fn s => not (Queue.isEmpty (!(#inbox s)))) ss
        end

  fun flush (s : socket, timeout) =
    let
      fun allFlushed () =
        List.all (fn p => !(#state p) = Closed orelse not (hasOut p)) (Queue.toList (!(#peers s)))
    in
      runLoopUntil (#loop s, [s], timeout, allFlushed)
    end

  fun close (s : socket) =
    (List.app shut (Queue.toList (!(#peers s)));
     #peers s := Queue.empty;
     case #listener s of SOME l => (NetConn.closeListener l handle NetError.Error _ => ()) | NONE => ())
end
