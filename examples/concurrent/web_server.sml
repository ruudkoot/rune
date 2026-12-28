(* An HTTP server with a fiber for each connection, in which a request has so
   long and no longer.

   What to look at: `serveOne` reads a request, has it answered and writes the
   answer, one after the other, and each may wait. `inTime` puts the limit
   around whatever waits, be it the client, who says half of a request and no
   more, or the program that answers: neither knows of it.

   What a request is lib/http knows: `Http1` is given what comes and says what
   it was, and it neither reads nor waits. The connections are lib/net's. *)
structure WebServer =
struct
  type request = {method : HttpTypes.method, target : string, body : string, keepAlive : bool}

  (* what a server does: how long a request may take to come, and then the
     answer to be there; and the answer *)
  type service = {limit : Time.time, answer : request -> HttpTypes.response}

  (* A connection, the parser of what comes on it, and what the parser said of
     the request after the last one, as a client may ask before it has its
     answer. *)
  type conversation =
    {connection : NetConn.conn, parser : Http1.request_parser, ahead : Http1.request_head Http1.event list ref}

  (* the next request, whole, or NONE where the client has no more *)
  fun receive ({connection, parser, ahead} : conversation) =
    let
      fun more (head, parts) =
        let val bytes = NetConn.readVec (connection, 4096)
        in
          if Word8Vector.length bytes = 0 then NONE
          else take (head, parts, Http1.feedRequest (parser, Word8VectorSlice.full bytes))
        end
      and take (head, parts, []) = more (head, parts)
        | take (_, _, Http1.Head head :: events) = take (SOME head, [], events)
        | take (head, parts, Http1.BodyChunk part :: events) = take (head, part :: parts, events)
        | take (head, parts, Http1.Trailers _ :: events) = take (head, parts, events)
        | take (head, parts, Http1.MessageDone :: events) =
            let val {method, target, keepAlive, ...} = valOf head
            in
              ahead := events;
              SOME {method = method, target = target, keepAlive = keepAlive,
                    body = Byte.bytesToString (Word8Vector.concat (List.rev parts))}
            end
    in take (NONE, [], !ahead) end

  fun send (connection, response) =
    NetConn.writeAll (connection,
      List.map Word8VectorSlice.full
        [Http1.serializeResponseHead response, HttpTypes.readBodyBytes {maxBytes = valOf Int.maxInt} (#body response)])

  (* a request and its answer; then whether another may come *)
  fun serveOne ({limit, answer} : service, conversation as {connection, ...} : conversation) =
    let
      fun inTime f = SOME (Scope.runUntil (Time.+ (Runtime.clock (), limit), fn _ => f ())) handle Scope.Deadline => NONE
      fun say response = isSome (inTime (fn () => send (connection, response)))
      fun refuse status = (say (HttpTypes.textResponse (status, HttpTypes.reasonPhrase status ^ "\n")); false)
    in
      case inTime (fn () => receive conversation) of
        NONE => refuse HttpTypes.statusRequestTimeout
      | SOME NONE => false
      | SOME (SOME request) =>
          (case inTime (fn () => answer request) of
             NONE => refuse HttpTypes.statusServiceUnavailable
           | SOME response => say response andalso #keepAlive request)
    end
    handle HttpError.Error _ => (send (connection, HttpTypes.textResponse (HttpTypes.statusBadRequest, "Bad Request\n")); false)

  (* Begins the server in the scope, which goes on until that is cancelled. As in
     echo_server.sml, one fiber takes the connections, and each of the others
     closes its own whatever comes. *)
  fun serve (scope, listener, service) =
    let
      fun serves connection () =
        let
          val conversation = {connection = connection, parser = Http1.newRequestParser HttpLimits.defaults, ahead = ref []}
          fun all () = if serveOne (service, conversation) then all () else ()
        in
          (all () handle NetError.Error _ => () | e => (NetConn.close connection; raise e));
          NetConn.close connection
        end
      fun accepts () = (Scope.fork (scope, serves (NetConn.accept listener)); accepts ())
    in Scope.fork (scope, accepts) end
end
