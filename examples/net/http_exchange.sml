(* A tiny HTTP/1.1 exchange on the loopback interface, in direct style: a
   server that reads a request's head with a bounded reader and answers with
   a body, and a client that connects by name (Happy Eyeballs over
   "localhost"), sends a request through a buffered writer and reads the
   status, the headers and exactly as many bytes of body as Content-Length
   says. Every wait has a deadline. The two ends take turns in one program,
   since each call returns when its part is done. *)
structure HttpExchange =
struct
  fun crlf s = s ^ "\r\n"

  (* the head of a message: its lines up to the blank one, each at most 8 KiB *)
  fun readHead reader =
    let
      fun lines acc =
        case NetStream.Reader.line (reader, 8192) of
          NONE => List.rev acc
        | SOME "" => List.rev acc
        | SOME l => lines (l :: acc)
    in lines [] end

  fun header (name, lines) =
    let
      fun matches l =
        case String.fields (fn c => c = #":") l of
          key :: _ => String.map Char.toLower key = String.map Char.toLower name
        | [] => false
    in
      case List.find matches lines of
        SOME l => SOME (String.extract (l, size name + 2, NONE))
      | NONE => NONE
    end

  fun main () =
    let
      val listener = Tcp.listen (SockAddr.ip (IpAddr.loopbackV4, 0))
      val port = valOf (SockAddr.port (hd (NetConn.listenerAddresses listener)))
      val deadline = NetDeadline.after (Time.fromSeconds 10)

      (* the client sends its request *)
      val client = Tcp.connectHost' {host = "localhost", port = port, resolver = NetResolver.system,
                                     family = NetResolver.AnyFamily, deadline = deadline,
                                     attemptDelay = Tcp.defaultAttemptDelay, settings = [SockOpt.set (SockOpt.noDelay, true)]}
      val () = NetConn.setDeadline (client, deadline)
      val writer = NetStream.Writer.new (NetConn.toStream client, 1024)
      val () = List.app (fn l => NetStream.Writer.writeString (writer, crlf l))
                        ["GET /greeting HTTP/1.1", "Host: localhost:" ^ Int.toString port, "Accept: text/plain", ""]
      val () = NetStream.Writer.flush writer

      (* the server reads it and answers *)
      val conn = NetConn.accept' (listener, deadline)
      val () = NetConn.setDeadline (conn, deadline)
      val request = readHead (NetStream.Reader.new (NetConn.toStream conn, 512))
      val target = case request of l :: _ => (case String.tokens Char.isSpace l of [_, t, _] => t | _ => "?") | [] => "?"
      val body = "Hello from " ^ target ^ ".\n"
      val () = NetConn.writeString (conn, String.concat (List.map crlf
                 ["HTTP/1.1 200 OK", "Content-Type: text/plain", "Content-Length: " ^ Int.toString (size body),
                  "Connection: close", ""]) ^ body)
      val () = NetConn.close conn

      (* the client reads the answer *)
      val reader = NetStream.Reader.new (NetConn.toStream client, 512)
      val response = readHead reader
      val length = valOf (Int.fromString (valOf (header ("Content-Length", tl response))))
      val got = Byte.bytesToString (NetStream.Reader.exactly (reader, length))
    in
      print ("the server was asked for: " ^ target ^ "\n");
      print ("status: " ^ hd response ^ "\n");
      print ("content type: " ^ getOpt (header ("Content-Type", tl response), "none") ^ "\n");
      print ("body: " ^ got);
      print ("after the body: " ^ (case NetStream.Reader.line (reader, 100) of NONE => "the end" | SOME l => l) ^ "\n");
      NetConn.close client;
      NetConn.closeListener listener
    end
end

val () = HttpExchange.main ()
