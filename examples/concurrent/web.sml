(* The server of web_server.sml, asked in words.

       web          what it says to ten requests and to one that is not whole
       web serve    the server alone, on a port that it prints, until Ctrl-C:
                    for a browser, or curl *)
structure Web =
struct
  fun answer ({method, target, body, ...} : WebServer.request) =
    case (method, String.tokens (fn c => c = #"/") target) of
      (HttpTypes.Get, []) => HttpTypes.textResponse (200, "hello\n")
    | (HttpTypes.Get, ["square", n]) =>
        (case IntInf.fromString n of
           SOME n => HttpTypes.textResponse (200, IntInf.toString (n * n) ^ "\n")
         | NONE => HttpTypes.textResponse (400, n ^ " is not a number\n"))
    | (HttpTypes.Post, ["upper"]) => HttpTypes.textResponse (200, String.map Char.toUpper body)
    | (HttpTypes.Get, ["never"]) => Fiber.park (Fiber.wait ())
    | _ => HttpTypes.textResponse (404, "there is nothing here\n")

  (* The first line and the text of each reply, until the server closes the
     connection. A connection is two streams of TextIO here, and the client
     waits in `inputLine` as it would at a terminal. *)
  fun replies input =
    case TextIO.inputLine input of
      NONE => []
    | SOME status =>
        let
          fun head length =
            case String.tokens Char.isSpace (String.map Char.toLower (getOpt (TextIO.inputLine input, ""))) of
              ["content-length:", n] => head (valOf (Int.fromString n))
            | [] => length
            | _ => head length
          val text = TextIO.inputN (input, head 0)
        in String.substring (status, 0, size status - 2) ^ ": " ^ text :: replies input end

  fun ask (address, text) =
    let val (input, output) = NetStream.toTextIO (NetConn.toStream (Tcp.connect address))
    in
      TextIO.output (output, text);
      TextIO.flushOut output;
      replies input before TextIO.closeIn input
    end

  fun request (line, headers, body) = String.concat [line, " HTTP/1.1\r\nHost: here\r\n", headers, "\r\n", body]
  fun get path = request ("GET " ^ path, "", "")
  fun getLast path = request ("GET " ^ path, "Connection: close\r\n", "")

  (* on a port that the system chooses, and that this machine alone can connect to *)
  fun listen () =
    let val listener = Tcp.listen (SockAddr.ip (IpAddr.loopbackV4, 0))
    in (listener, hd (NetConn.listenerAddresses listener)) end

  fun demonstrate () =
    let
      val (patient, patientAt) = listen ()
      val (hasty, hastyAt) = listen ()
      fun show (what, address, text) =
        (print (what ^ "\n"); List.app (fn reply => print ("  " ^ reply)) (ask (address, text)))
      val right = Atomic.new 0
      fun client i =
        if ask (patientAt, getLast ("/square/" ^ Int.toString i)) = ["HTTP/1.1 200 OK: " ^ Int.toString (i * i) ^ "\n"]
        then ignore (Atomic.fetchAdd (right, 1))
        else ()
    in
      Scope.run (fn servers =>
        (WebServer.serve (servers, patient, {limit = Time.fromSeconds 60, answer = answer});
         WebServer.serve (servers, hasty, {limit = Time.fromMilliseconds 50, answer = answer});
         show ("four requests at once, on one connection:", patientAt,
               get "/" ^ get "/square/111111111" ^ request ("POST /upper", "Content-Length: 9\r\n", "in words\n") ^ getLast "/up");
         show ("what is no request:", patientAt, "hello?\r\n\r\n");
         Scope.run (fn clients => List.app (fn i => Scope.fork (clients, fn () => client i)) (List.tabulate (20, fn i => i)));
         print ("twenty clients at once: " ^ Int.toString (Atomic.get right) ^ " answered\n");
         show ("half of a request, and a server that waits a twentieth of a second:", hastyAt, "GET / HTTP/1.1\r\nHos");
         show ("an answer that never comes, from that server:", hastyAt, get "/never");
         Scope.cancel servers));
      NetConn.closeListener patient;
      NetConn.closeListener hasty
    end

  fun serve () =
    let val (listener, address) = listen ()
    in
      ignore (Runtime.catchInterrupt ());
      TextIO.print ("listening on http://" ^ SockAddr.toString address ^ "/\n");
      Scope.run (fn server => WebServer.serve (server, listener, {limit = Time.fromSeconds 10, answer = answer}))
      handle SML90.Interrupt => print "stopped\n"
    end

  val () = case CommandLine.arguments () of ["serve"] => serve () | _ => demonstrate ()
end
