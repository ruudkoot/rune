(* Jupyter: a kernel's side of Jupyter's messaging protocol, over Zmtp.

   Implements: JUPYTER *)
structure Jupyter :> JUPYTER =
struct
  type connection = {transport : string, ip : string, shell : int, iopub : int, stdin : int, control : int,
                     heartbeat : int, key : string, scheme : string}
  exception Connection of string

  type header = {msgId : string, session : string, username : string, date : string, msgType : string,
                 version : string}
  type message = {identities : string list, header : header, parent : Json.value, metadata : Json.value,
                  content : Json.value, buffers : string list}
  type request = {msgType : string, content : Json.value, publish : string * Json.value -> unit,
                  input : {prompt : string, password : bool} -> string option, idle : unit -> unit}

  val maxConnectionBytes = 1048576
  val maxWireParts = 1024
  val maxWireBytes = 33554432

  fun field (name, v) = Json.member (name, v)
  fun str (name, v) = case field (name, v) of SOME (Json.String s) => SOME s | _ => NONE

  fun schemeInfo (scheme : string) : string * int =
    case Ascii.toLower scheme of
      "hmac-sha256" => ("hmac-sha256", 32)
    | "hmac-sha512" => ("hmac-sha512", 64)
    | "hmac-sha384" => ("hmac-sha384", 48)
    | "hmac-sha224" => ("hmac-sha224", 28)
    | "hmac-sha1" => ("hmac-sha1", 20)
    | "hmac-md5" => ("hmac-md5", 16)
    | "hmac-sha3-256" => ("hmac-sha3-256", 32)
    | "hmac-sha3-512" => ("hmac-sha3-512", 64)
    | _ => raise Connection ("unsupported signature_scheme: " ^ scheme)

  fun macPartsFor (norm : string) ({key, parts} : {key : Word8Vector.vector, parts : Word8Vector.vector list}) : Word8Vector.vector =
    case norm of
      "hmac-sha256" => HmacSha256.macParts {key = key, parts = parts}
    | "hmac-sha512" => HmacSha512.macParts {key = key, parts = parts}
    | "hmac-sha384" => HmacSha384.macParts {key = key, parts = parts}
    | "hmac-sha224" => HmacSha224.macParts {key = key, parts = parts}
    | "hmac-sha1" => HmacSha1.macParts {key = key, parts = parts}
    | "hmac-md5" => HmacMd5.macParts {key = key, parts = parts}
    | "hmac-sha3-256" => HmacSha3_256.macParts {key = key, parts = parts}
    | "hmac-sha3-512" => HmacSha3_512.macParts {key = key, parts = parts}
    | _ => raise Connection ("unsupported signature_scheme: " ^ norm)

  fun checkPort (name : string, p : int) : int =
    if p >= 0 andalso p <= 65535 then p
    else raise Connection ("invalid " ^ name)

  fun checkTransport (t : string) : string =
    let val norm = Ascii.toLower t in
      if norm = "tcp" then norm
      else raise Connection ("unsupported transport: " ^ t)
    end

  fun readConnection text =
    let
      val () = if String.size text > maxConnectionBytes then raise Connection "connection file too large" else ()
      val v = Json.decode text handle JsonPos.JsonError e => raise Connection ("not JSON: " ^ #message e)
      val () = case v of Json.Object _ => () | _ => raise Connection "connection file must be a JSON object"
      fun needPort name =
        case field (name, v) of
          NONE => raise Connection ("no " ^ name)
        | SOME fv =>
            (case Json.toInt fv of
               SOME p => checkPort (name, p)
             | NONE => raise Connection ("invalid " ^ name))
      fun optStr (name, default) =
        case field (name, v) of
          NONE => default
        | SOME (Json.String s) => s
        | SOME _ => raise Connection ("invalid " ^ name)
      val transport = checkTransport (optStr ("transport", "tcp"))
      val (scheme, _) = schemeInfo (optStr ("signature_scheme", "hmac-sha256"))
    in
      {transport = transport, ip = optStr ("ip", "127.0.0.1"),
       shell = needPort "shell_port", iopub = needPort "iopub_port", stdin = needPort "stdin_port",
       control = needPort "control_port", heartbeat = needPort "hb_port", key = optStr ("key", ""),
       scheme = scheme}
    end

  fun headerJson ({msgId, session, username, date, msgType, version} : header) =
    Json.Object [("msg_id", Json.String msgId), ("session", Json.String session), ("username", Json.String username),
                 ("date", Json.String date), ("msg_type", Json.String msgType), ("version", Json.String version)]

  fun headerOf v =
    case v of
      Json.Object _ =>
        let
          fun optStr name =
            case field (name, v) of
              NONE => SOME ""
            | SOME (Json.String s) => SOME s
            | SOME _ => NONE
        in
          case (str ("msg_id", v), str ("msg_type", v),
                optStr "session", optStr "username", optStr "date", optStr "version") of
            (SOME id, SOME t, SOME session, SOME username, SOME date, SOME version) =>
              SOME {msgId = id, session = session, username = username,
                    date = date, msgType = t, version = version}
          | _ => NONE
        end
    | _ => NONE

  fun signWithNorm (norm, key, parts) =
    if key = "" then ""
    else Hex.encode (macPartsFor norm {key = Byte.stringToBytes key, parts = List.map Byte.stringToBytes parts})

  fun signWith (scheme, key, parts) =
    let val (norm, _) = schemeInfo scheme in
      signWithNorm (norm, key, parts)
    end

  fun sign (key, parts) = signWithNorm ("hmac-sha256", key, parts)

  val delimiter = "<IDS|MSG>"

  fun encodeWith (scheme, key) ({identities, header, parent, metadata, content, buffers} : message) =
    let
      val (norm, _) = schemeInfo scheme
      val parts = map Json.encode [headerJson header, parent, metadata, content]
    in
      identities @ [delimiter, signWithNorm (norm, key, parts)] @ parts @ buffers
    end

  fun encode key m = encodeWith ("hmac-sha256", key) m

  fun verifySignatureNorm (norm, digestBytes, key, signedHex, parts) : bool =
    if key = "" then true
    else if String.size signedHex <> 2 * digestBytes then false
    else
      case Hex.decode signedHex of
        NONE => false
      | SOME got =>
          let val expected = macPartsFor norm {key = Byte.stringToBytes key, parts = List.map Byte.stringToBytes parts} in
            ConstantTime.equalBytes (got, expected)
          end

  fun wireWithinBounds parts =
    let
      fun go ([], _, _) = true
        | go (p :: rest, count, bytes) =
            let
              val count' = count + 1
              val sz = String.size p
            in
              if count' > maxWireParts orelse sz > maxWireBytes - bytes then false
              else go (rest, count', bytes + sz)
            end
    in
      go (parts, 0, 0)
    end

  fun decodeWith (scheme, key) parts =
    let
      val (norm, digestBytes) = schemeInfo scheme
      fun split ([], _) = NONE
        | split (x :: rest, ids) = if x = delimiter then SOME (rev ids, rest) else split (rest, x :: ids)
    in
      if not (wireWithinBounds parts) then NONE
      else
        case split (parts, []) of
          SOME (ids, signed :: h :: p :: m :: c :: buffers) =>
            if not (verifySignatureNorm (norm, digestBytes, key, signed, [h, p, m, c])) then NONE
            else
              ((case (headerOf (Json.decode h), Json.decode p, Json.decode m, Json.decode c) of
                  (SOME header, parent as Json.Object _, metadata as Json.Object _, content as Json.Object _) =>
                    SOME {identities = ids, header = header, parent = parent, metadata = metadata, content = content,
                          buffers = buffers}
                | _ => NONE)
               handle JsonPos.JsonError _ => NONE)
        | _ => NONE
    end

  fun decode key parts = decodeWith ("hmac-sha256", key) parts

  type kernel = {connection : connection, shell : Zmtp.socket, control : Zmtp.socket, stdin : Zmtp.socket,
                 iopub : Zmtp.socket, heartbeat : Zmtp.socket, session : string, serial : int ref}

  fun bind (c : connection) =
    let
      val (scheme, _) = schemeInfo (#scheme c)
      val transport = checkTransport (#transport c)
      val shellPort = checkPort ("shell_port", #shell c)
      val iopubPort = checkPort ("iopub_port", #iopub c)
      val stdinPort = checkPort ("stdin_port", #stdin c)
      val controlPort = checkPort ("control_port", #control c)
      val hbPort = checkPort ("hb_port", #heartbeat c)
      val c' = {transport = transport, ip = #ip c, shell = shellPort, iopub = iopubPort, stdin = stdinPort,
                control = controlPort, heartbeat = hbPort, key = #key c, scheme = scheme}
      val opened : Zmtp.socket list ref = ref []
      fun cleanup () = List.app (fn s => (Zmtp.close s handle _ => ())) (!opened)
      fun at (k, p) =
        let val s = Zmtp.bind (k, {host = #ip c', port = p})
        in opened := s :: !opened; s end
      val (shell, control, stdin, iopub, heartbeat) =
        let
          val shell = at (Zmtp.Router, shellPort)
          val control = at (Zmtp.Router, controlPort)
          val stdin = at (Zmtp.Router, stdinPort)
          val iopub = at (Zmtp.Pub, iopubPort)
          val heartbeat = at (Zmtp.Rep, hbPort)
        in
          (shell, control, stdin, iopub, heartbeat)
        end
        handle e => (cleanup (); raise e)
      val sid = Hex.encode (CryptoRandom.osBytes 16)
                handle e => (cleanup (); raise e)
    in
      {connection = c', shell = shell, control = control, stdin = stdin, iopub = iopub, heartbeat = heartbeat,
       session = "rune-" ^ sid, serial = ref 0}
    end

  fun close (k : kernel) =
    let
      val firstErr : exn option ref = ref NONE
      fun closeOne s =
        Zmtp.close s
        handle e => (case !firstErr of NONE => firstErr := SOME e | SOME _ => ())
    in
      List.app closeOne [#shell k, #control k, #stdin k, #iopub k, #heartbeat k];
      case !firstErr of NONE => () | SOME e => raise e
    end

  fun drain socket =
    case Zmtp.receive socket of
      SOME _ => drain socket
    | NONE => ()

  fun date () = Date.fmt "%Y-%m-%dT%H:%M:%SZ" (Date.fromTimeUniv (Time.now ()))

  fun header (k : kernel, msgType) =
    (#serial k := !(#serial k) + 1;
     {msgId = #session k ^ "-" ^ Int.toString (!(#serial k)), session = #session k, username = "kernel",
      date = date (), msgType = msgType, version = "5.4"})

  fun reply (k : kernel, socket, parent : message, msgType, content) =
    let val c = #connection k in
      Zmtp.send (socket, encodeWith (#scheme c, #key c)
                                    {identities = #identities parent, header = header (k, msgType),
                                     parent = headerJson (#header parent), metadata = Json.Object [],
                                     content = content, buffers = []})
    end

  fun publish (k : kernel, parent : message) (msgType, content) =
    let val c = #connection k in
      Zmtp.send (#iopub k, encodeWith (#scheme c, #key c)
                                      {identities = [msgType], header = header (k, msgType),
                                       parent = headerJson (#header parent), metadata = Json.Object [],
                                       content = content, buffers = []})
    end

  fun status (k, parent, s) = publish (k, parent) ("status", Json.Object [("execution_state", Json.String s)])

  (* what is queued written, and the heartbeat answered, without waiting *)
  fun idle (k : kernel) () =
    let fun beat () = case Zmtp.receive (#heartbeat k) of SOME m => (Zmtp.send (#heartbeat k, m); beat ()) | NONE => () in
      ignore (Zmtp.wait ([#heartbeat k], SOME Time.zeroTime));
      beat ();
      List.app (fn s => Zmtp.flush (s, SOME Time.zeroTime)) [#iopub k, #heartbeat k]
    end

  (* a line asked of the client that sent parent, on the stdin channel, where
     it allows it; the heartbeat answered while it is waited for *)
  fun input (k : kernel, parent : message) {prompt, password} =
    case field ("allow_stdin", #content parent) of
      SOME (Json.Bool false) => NONE
    | _ =>
        let
          val c = #connection k
          val scheme = #scheme c
          val key = #key c
          val () = drain (#stdin k)
          val () = Zmtp.send (#stdin k, encodeWith (scheme, key)
                                {identities = #identities parent, header = header (k, "input_request"),
                                 parent = headerJson (#header parent), metadata = Json.Object [],
                                 content = Json.Object [("prompt", Json.String prompt), ("password", Json.Bool password)],
                                 buffers = []})
          fun wait () =
            (ignore (Zmtp.wait ([#stdin k, #heartbeat k], NONE));
             idle k ();
             case Zmtp.receive (#stdin k) of
               SOME parts =>
                 (case decodeWith (scheme, key) parts of
                    SOME r =>
                      if #msgType (#header r) = "input_reply" then
                        (case field ("value", #content r) of SOME (Json.String v) => SOME v | _ => NONE)
                      else wait ()
                  | NONE => wait ())
             | NONE => wait ())
        in wait () end

  fun replyType t = if String.isSuffix "_request" t then String.substring (t, 0, size t - 8) ^ "_reply" else t ^ "_reply"

  fun serve (k : kernel, {info, respond}) =
    let
      val c = #connection k
      val scheme = #scheme c
      val key = #key c
      val sockets = [#shell k, #control k, #stdin k, #heartbeat k, #iopub k]
      (* a shutdown that came on the control channel while the shell's
         request was handled, and whether a control request is being
         handled from within one (not again: no nesting) *)
      val stopping = ref false
      val nested = ref false
      fun one (socket, m : message) =
        let
          val t = #msgType (#header m)
          val () = status (k, m, "busy")
          val stop =
            (case t of
               "kernel_info_request" =>
                 (reply (k, socket, m, "kernel_info_reply",
                         Json.Object ([("status", Json.String "ok"), ("protocol_version", Json.String "5.4")] @ info));
                  false)
             | "shutdown_request" =>
                 let
                   val restart =
                     case field ("restart", #content m) of
                       SOME (Json.Bool b) => Json.Bool b
                     | _ => Json.Bool false
                 in
                   reply (k, socket, m, "shutdown_reply",
                          Json.Object [("status", Json.String "ok"), ("restart", restart)]);
                   true
                 end
             | _ =>
                 (case respond {msgType = t, content = #content m, publish = publish (k, m), input = input (k, m),
                                idle = busy} of
                    SOME c => reply (k, socket, m, replyType t, c)
                  | NONE => ();
                  false))
            handle e =>
              ((status (k, m, "idle"); Zmtp.flush (#iopub k, SOME Time.zeroTime)) handle _ => ();
               raise e)
        in
          status (k, m, "idle");
          stop
        end
      (* a handler's idle: the queue written, the heartbeat answered, and
         the control channel's requests answered -- a debugger's, an
         interrupt's -- which come while the shell's is in hand *)
      and busy () =
        (idle k ();
         if !nested then ()
         else
           (nested := true;
            ignore (Zmtp.wait ([#control k], SOME Time.zeroTime));
            (control () handle e => (nested := false; raise e));
            nested := false))
      and control () =
        case Zmtp.receive (#control k) of
          NONE => ()
        | SOME parts =>
            ((case decodeWith (scheme, key) parts of
                SOME m => if one (#control k, m) then stopping := true else ()
              | NONE => ());
             control ())
      fun requests socket =
        case Zmtp.receive socket of
          NONE => false
        | SOME parts =>
            (case decodeWith (scheme, key) parts of
               SOME m => one (socket, m) orelse requests socket
             | NONE => requests socket)
      fun loop () =
        (ignore (Zmtp.wait (sockets, NONE));
         (* the heartbeat comes back as it came *)
         let fun beat () = case Zmtp.receive (#heartbeat k) of SOME m => (Zmtp.send (#heartbeat k, m); beat ()) | NONE => () in
           beat ()
         end;
         drain (#stdin k);
         if requests (#control k) orelse requests (#shell k) orelse !stopping then
           List.app (fn s => Zmtp.flush (s, SOME (Time.fromSeconds 2))) [#shell k, #control k, #iopub k, #heartbeat k]
         else loop ())
    in
      loop ()
    end
end
