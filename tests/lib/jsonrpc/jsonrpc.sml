(* libraries: test/unit random json *)
(* JsonRpc against the examples of the JSON-RPC 2.0 specification (its
   section 7), messages written and read back, a server's answers; and
   Framing on every split of a stream, in both framings. *)
structure JsonRpcTest =
struct
  val check = Expect.that

  open JsonRpc
  fun codes text = map (fn Invalid ({code, ...}, _) => code | Message _ => 0) (decode text)

  fun specification () =
    (check ("a call", decode "{\"jsonrpc\": \"2.0\", \"method\": \"subtract\", \"params\": [42, 23], \"id\": 1}"
                      = [Message (Request {id = Number 1, method = "subtract",
                                           params = SOME (Json.Array [Json.Number "42", Json.Number "23"])})]);
     check ("named parameters", decode "{\"jsonrpc\": \"2.0\", \"method\": \"subtract\", \"params\": {\"a\": 1}, \"id\": \"x\"}"
                                = [Message (Request {id = String "x", method = "subtract",
                                                     params = SOME (Json.Object [("a", Json.Number "1")])})]);
     check ("a notification", decode "{\"jsonrpc\": \"2.0\", \"method\": \"update\", \"params\": [1,2]}"
                              = [Message (Notification {method = "update",
                                                        params = SOME (Json.Array [Json.Number "1", Json.Number "2"])})]);
     check ("invalid JSON", codes "{\"jsonrpc\": \"2.0\", \"method\": \"foobar, \"params\": \"bar\", \"baz]" = [parseError]);
     check ("an invalid request", codes "{\"jsonrpc\": \"2.0\", \"method\": 1, \"params\": \"bar\"}" = [invalidRequest]);
     check ("a batch of invalid JSON", codes "[{\"jsonrpc\": \"2.0\", \"method\": \"sum\", \"params\": [1,2,4], \"id\": \"1\"},{\"jsonrpc\": \"2.0\", \"method\"\n]" = [parseError]);
     check ("an empty batch", codes "[]" = [invalidRequest]);
     check ("a batch of a number", codes "[1]" = [invalidRequest]);
     check ("a batch of numbers", codes "[1,2,3]" = [invalidRequest, invalidRequest, invalidRequest]);
     check ("a mixed batch", codes ("[{\"jsonrpc\": \"2.0\", \"method\": \"sum\", \"params\": [1,2,4], \"id\": \"1\"},"
                                    ^ "{\"jsonrpc\": \"2.0\", \"method\": \"notify_hello\", \"params\": [7]},"
                                    ^ "{\"foo\": \"boo\"},"
                                    ^ "{\"jsonrpc\": \"2.0\", \"method\": \"get_data\", \"id\": \"9\"}]")
                             = [0, 0, invalidRequest, 0]);
     check ("the id of an invalid request is kept",
            decode "{\"jsonrpc\": \"2.0\", \"method\": 1, \"id\": 7}"
            = [Invalid ({code = invalidRequest, message = "Invalid Request: a method that is no string", data = NONE},
                        SOME (Number 7))]);
     check ("a version other than 2.0", codes "{\"jsonrpc\": \"1.0\", \"method\": \"m\", \"id\": 1}" = [invalidRequest]);
     check ("a response", decode "{\"jsonrpc\": \"2.0\", \"result\": 19, \"id\": 1}"
                          = [Message (Response {id = SOME (Number 1), outcome = Result (Json.Number "19")})]);
     check ("an error", decode "{\"jsonrpc\": \"2.0\", \"error\": {\"code\": -32601, \"message\": \"Method not found\"}, \"id\": \"1\"}"
                        = [Message (Response {id = SOME (String "1"),
                                              outcome = Error {code = methodNotFound, message = "Method not found", data = NONE}})]))

  fun roundTrip () =
    let
      val ms = [Request {id = Number 1, method = "a", params = NONE},
                Request {id = String "s", method = "b", params = SOME (Json.Array [Json.Null, Json.Bool true])},
                Notification {method = "n", params = SOME (Json.Object [("k", Json.String "v\n")])},
                Response {id = SOME (Number ~5), outcome = Result Json.Null},
                Response {id = NONE, outcome = Error {code = parseError, message = "m", data = SOME (Json.Number "1")}},
                cancel (Number 3)]
    in
      check ("each written and read", List.all (fn m => decode (encode [m]) = [Message m]) ms);
      check ("a batch written and read", decode (encode ms) = map Message ms);
      check ("encode", encode [Notification {method = "exit", params = NONE}] = "{\"jsonrpc\":\"2.0\",\"method\":\"exit\"}")
    end

  fun serving () =
    let
      fun serve ("add", SOME (Json.Array [a, b])) =
            Json.int (valOf (Json.toInt a) + valOf (Json.toInt b))
        | serve ("add", _) = raise Failed {code = invalidParams, message = "two numbers", data = NONE}
        | serve _ = raise Unknown
      fun req (m, p) = Request {id = Number 9, method = m, params = p}
    in
      check ("an answer", answer (serve, req ("add", SOME (Json.Array [Json.int 2, Json.int 3])))
                          = SOME (Response {id = SOME (Number 9), outcome = Result (Json.int 5)}));
      check ("a failure", answer (serve, req ("add", NONE))
                          = SOME (Response {id = SOME (Number 9),
                                            outcome = Error {code = invalidParams, message = "two numbers", data = NONE}}));
      check ("no such method", case answer (serve, req ("sub", NONE)) of
                                 SOME (Response {outcome = Error {code, ...}, ...}) => code = methodNotFound
                               | _ => false);
      check ("a notification has no answer", answer (serve, Notification {method = "add", params = NONE}) = NONE);
      check ("cancel", cancelled (cancel (String "r")) = SOME (String "r") andalso cancelled (req ("x", NONE)) = NONE)
    end

  fun integerWidth () =
    let
      val numbers = List.map (valOf o IntInf.fromString)
        ["2147483647", "-2147483648", "18446744073709551616", "-18446744073709551616"]
      fun one n =
        let val request = Request {id = Number n, method = "width", params = NONE}
            val response = Response {id = SOME (Number n), outcome = Error {code = n, message = "wide", data = NONE}}
        in check ("wide request id", decode (encode [request]) = [Message request]);
           check ("wide response/error code", decode (encode [response]) = [Message response]);
           check ("wide cancellation", cancelled (cancel (Number n)) = SOME (Number n)) end
    in
      List.app one numbers;
      check ("fractional id refused", codes "{\"jsonrpc\":\"2.0\",\"id\":1.5,\"method\":\"m\"}" = [invalidRequest]);
      check ("exponent id refused", codes "{\"jsonrpc\":\"2.0\",\"id\":1e2,\"method\":\"m\"}" = [invalidRequest])
    end

  fun framing () =
    let
      fun all (f, s) =
        let
          fun feedAll parts =
            let val (ms, r) = foldl (fn (p, (acc, r)) => let val (ms, r) = Framing.feed (r, p) in (acc @ ms, r) end)
                                    ([], Framing.reader f) parts
            in (ms, Framing.pending r) end
          fun at i = feedAll [String.substring (s, 0, i), String.extract (s, i, NONE)]
          val whole = feedAll [s]
        in
          if List.all (fn i => at i = whole) (List.tabulate (size s + 1, fn i => i))
             andalso feedAll (map String.str (explode s)) = whole
          then whole else ([], false)
        end
      val bodies = ["{\"a\":1}", "", "x\r\ny", "\226\130\172"]
      val headed = String.concat (map (fn b => Framing.frame (Framing.ContentLength, b)) bodies)
    in
      check ("lines, every split", all (Framing.Lines, "a\r\nb\n\nc\npartial") = (["a", "b", "c"], true));
      check ("Content-Length, every split", all (Framing.ContentLength, headed) = (bodies, false)
                                            andalso bodies <> []);
      check ("Content-Length with another header",
             #1 (Framing.feed (Framing.reader Framing.ContentLength,
                               "Content-Type: x\r\ncontent-length:  3\r\n\r\nabc")) = ["abc"]);
      check ("a header without a length",
             (ignore (Framing.feed (Framing.reader Framing.ContentLength, "X: 1\r\n\r\n")); false)
             handle Framing.Header _ => true)
    end

  fun boundedFraming () =
    let
      fun reader () = Framing.bounded {framing = Framing.ContentLength, maxHeaderBytes = 256, maxBodyBytes = 16}
      fun header text = (ignore (Framing.feed (reader (), text)); false) handle Framing.Header _ => true
      fun limit text = (ignore (Framing.feed (reader (), text)); false) handle Framing.Limit _ => true
      val () = List.app (fn input => check ("malformed header", header input))
        ["Content-Length: -1\r\n\r\n", "Content-Length: +1\r\n\r\n", "Content-Length: 1 2\r\n\r\n",
         "Content-Length: 1\r\nContent-Length: 1\r\n\r\na",
         "Content-Length: 1\r\ncontent-length: 2\r\n\r\nab",
         "Content-Type: application/json; charset=utf-16\r\nContent-Length: 1\r\n\r\na",
         "Content-Type: application/json; charset = utf-16\r\nContent-Length: 1\r\n\r\na",
         "Content-Type: application/json; charset\r\nContent-Length: 1\r\n\r\na",
         "Content-Length: 1\nX: v\r\n\r\na", "Content-Length: 1\r\nX: \001\r\n\r\na"]
      val () = check ("advertised body bound", limit "Content-Length: 17\r\n\r\n")
      val () = check ("length above 32 bits is bounded before host conversion", limit "Content-Length: 4294967296\r\n\r\n")
      val () = check ("header bound", limit (String.implode (List.tabulate (257, fn _ => #"A"))))
      val short = Framing.bounded {framing = Framing.ContentLength, maxHeaderBytes = 21, maxBodyBytes = 3}
      val (messages, pending) = Framing.feed (short, "Content-Length: 3\r\n\r\n")
      val () = check ("header alone awaits its body", messages = [] andalso Framing.pending pending)
      val (a, ra) = Framing.feed (pending, "abc")
      val (b, rb) = Framing.feed (pending, "xyz")
      val () = check ("reader snapshots are independent", a = ["abc"] andalso b = ["xyz"]
                     andalso not (Framing.pending ra) andalso not (Framing.pending rb) andalso Framing.pending pending)
      val wire = Framing.frame (Framing.ContentLength, "\226\130\172")
      val (bytes, final) = List.foldl (fn (c, (messages, state)) =>
        let val (more, state) = Framing.feed (state, str c) in (messages @ more, state) end) ([], short) (explode wire)
      val () = check ("every byte split with exact bounds", bytes = ["\226\130\172"] andalso not (Framing.pending final))
      val () = check ("quoted legacy UTF8 charset", #1 (Framing.feed (reader (),
        "Content-Type: application/json; charset=\"UTF8\"\r\nContent-Length: 2\r\n\r\n{}")) = ["{}"])
      val line = Framing.bounded {framing = Framing.Lines, maxHeaderBytes = 1, maxBodyBytes = 3}
      val () = check ("line exact bound", #1 (Framing.feed (line, "abc\n")) = ["abc"])
      val () = check ("line overflow", (ignore (Framing.feed (line, "abcd")); false) handle Framing.Limit _ => true)
      val () = List.app (fn input => check ("smuggled or non-CRLF header rejected", header input))
        ["Content-Length : 2\r\n\r\n{}",
         " Content-Length: 2\r\n\r\n{}",
         "Content-Length: 2\n\n{}",
         "Content-Length: 2\rX",
         "Content-Length: 2\r\r\n\r\n{}",
         "Content-Type: application/json; note=\"unterminated\r\nContent-Length: 2\r\n\r\n{}"]
      val () = check ("quoted semicolon in Content-Type parameter does not confuse charset",
        #1 (Framing.feed (reader (),
          "Content-Type: application/json; note=\"a;charset=utf-16\"; charset=utf-8\r\nContent-Length: 2\r\n\r\n{}")) = ["{}"])
    in
      check ("invalid configured bound", (ignore (Framing.bounded {framing = Framing.Lines,
        maxHeaderBytes = 0, maxBodyBytes = 1}); false) handle Domain => true)
    end

  fun strictProtocol () =
    (check ("request with null id rejected",
            codes "{\"jsonrpc\":\"2.0\",\"method\":\"m\",\"id\":null}" = [invalidRequest]);
     check ("response missing id rejected",
            codes "{\"jsonrpc\":\"2.0\",\"result\":1}" = [invalidRequest]
            andalso codes "{\"jsonrpc\":\"2.0\",\"error\":{\"code\":-32600,\"message\":\"bad\"}}" = [invalidRequest]);
     check ("result response with null id rejected",
            codes "{\"jsonrpc\":\"2.0\",\"id\":null,\"result\":1}" = [invalidRequest]);
     check ("error response with null id accepted",
            case decode "{\"jsonrpc\":\"2.0\",\"id\":null,\"error\":{\"code\":-32700,\"message\":\"parse\"}}" of
              [Message (Response {id = NONE, outcome = Error {code, ...}})] => code = parseError
            | _ => false);
     check ("response with both result and error rejected",
            codes "{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":1,\"error\":{\"code\":-1,\"message\":\"x\"}}" = [invalidRequest]);
     check ("request with result or error rejected",
            codes "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"m\",\"result\":1}" = [invalidRequest]
            andalso codes "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"m\",\"error\":{\"code\":-1,\"message\":\"x\"}}" = [invalidRequest]);
     check ("response with params rejected",
            codes "{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":1,\"params\":[]}" = [invalidRequest]);
     check ("duplicate envelope keys rejected",
            codes "{\"jsonrpc\":\"2.0\",\"id\":1,\"id\":2,\"method\":\"m\"}" = [invalidRequest]
            andalso codes "{\"jsonrpc\":\"2.0\",\"jsonrpc\":\"1.0\",\"id\":1,\"method\":\"m\"}" = [invalidRequest]
            andalso codes "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"a\",\"method\":\"b\"}" = [invalidRequest]);
     check ("duplicate error object keys rejected",
            codes "{\"jsonrpc\":\"2.0\",\"id\":1,\"error\":{\"code\":-1,\"code\":-2,\"message\":\"x\"}}" = [invalidRequest]);
     check ("invalid UTF-8 produces parseError",
            codes "{\"jsonrpc\":\"2.0\",\"method\":\"\255\254\"}" = [parseError]);
     check ("duplicate id in cancelRequest params rejected",
            cancelled (Notification {method = "$/cancelRequest",
                                     params = SOME (Json.Object [("id", Json.int 1), ("id", Json.int 2)])}) = NONE))

  val tests =
    Test.describe "jsonrpc"
      [Test.it "specification" specification, Test.it "round-trip" roundTrip, Test.it "serving" serving,
       Test.it "framing" framing, Test.it "integer-width" integerWidth, Test.it "bounded-framing" boundedFraming,
       Test.it "strict-protocol" strictProtocol]
end

structure JsonRpcMain = Main (struct val name = "jsonrpc" val tests = JsonRpcTest.tests end)
val () = JsonRpcMain.main ()
