(* Dap: the Debug Adapter Protocol's messages over Json.

   Implements: DAP *)
structure Dap :> DAP =
struct
  datatype message =
      Request of {seq : int, command : string, arguments : Json.value option}
    | Response of {seq : int, requestSeq : int, success : bool, command : string,
                   message : string option, body : Json.value option}
    | Event of {seq : int, event : string, body : Json.value option}

  fun opt (name, SOME v) = [(name, v)]
    | opt (_, NONE) = []

  fun toJson m =
    case m of
      Request {seq, command, arguments} =>
        Json.Object ([("seq", Json.int seq), ("type", Json.String "request"), ("command", Json.String command)]
                     @ opt ("arguments", arguments))
    | Response {seq, requestSeq, success, command, message, body} =>
        Json.Object ([("seq", Json.int seq), ("type", Json.String "response"), ("request_seq", Json.int requestSeq),
                      ("success", Json.Bool success), ("command", Json.String command)]
                     @ opt ("message", Option.map Json.String message) @ opt ("body", body))
    | Event {seq, event, body} =>
        Json.Object ([("seq", Json.int seq), ("type", Json.String "event"), ("event", Json.String event)]
                     @ opt ("body", body))

  fun mergeKeys (xs : string list, ys : string list, acc : string list) : string list =
    case (xs, ys) of
      ([], _) => List.revAppend (acc, ys)
    | (_, []) => List.revAppend (acc, xs)
    | (x :: xs', y :: ys') =>
        if String.<= (x, y) then mergeKeys (xs', ys, x :: acc)
        else mergeKeys (xs, ys', y :: acc)

  fun hasDuplicateKeys (fields : (string * Json.value) list) : bool =
    let
      fun pass ([], acc) = List.rev acc
        | pass ([a], acc) = List.rev (a :: acc)
        | pass (a :: b :: rest, acc) = pass (rest, mergeKeys (a, b, []) :: acc)
      fun sortRuns [] = []
        | sortRuns [r] = r
        | sortRuns rs = sortRuns (pass (rs, []))
      fun hasAdjDup [] = false
        | hasAdjDup [_] = false
        | hasAdjDup (a :: (rest as b :: _)) = a = b orelse hasAdjDup rest
      val runs = List.foldl (fn ((k, _), acc) => [k] :: acc) [] fields
    in
      hasAdjDup (sortRuns runs)
    end

  fun fromJson (Json.Object fields) =
        if hasDuplicateKeys fields then NONE
        else
          let
            val seqOpt = ref NONE
            val typeOpt = ref NONE
            val commandOpt = ref NONE
            val reqSeqOpt = ref NONE
            val successOpt = ref NONE
            val messageOpt = ref NONE
            val eventOpt = ref NONE
            val argumentsOpt = ref NONE
            val bodyOpt = ref NONE
            val () = List.app (fn (k, v) =>
              case k of
                "seq" => seqOpt := SOME v
              | "type" => typeOpt := SOME v
              | "command" => commandOpt := SOME v
              | "request_seq" => reqSeqOpt := SOME v
              | "success" => successOpt := SOME v
              | "message" => messageOpt := SOME v
              | "event" => eventOpt := SOME v
              | "arguments" => argumentsOpt := SOME v
              | "body" => bodyOpt := SOME v
              | _ => ()) fields
            fun nonNegInt (SOME v) =
                  (case Json.toInt v of
                     SOME n => if n >= 0 then SOME n else NONE
                   | NONE => NONE)
              | nonNegInt NONE = NONE
            fun nonEmptyStr (SOME (Json.String s)) = if s <> "" then SOME s else NONE
              | nonEmptyStr _ = NONE
            fun optStr NONE = SOME NONE
              | optStr (SOME (Json.String s)) = SOME (SOME s)
              | optStr (SOME _) = NONE
          in
            case (nonNegInt (!seqOpt), !typeOpt) of
              (SOME seq, SOME (Json.String "request")) =>
                (case nonEmptyStr (!commandOpt) of
                   SOME c => SOME (Request {seq = seq, command = c, arguments = !argumentsOpt})
                 | NONE => NONE)
            | (SOME seq, SOME (Json.String "response")) =>
                (case (nonNegInt (!reqSeqOpt), !successOpt, nonEmptyStr (!commandOpt), optStr (!messageOpt)) of
                   (SOME r, SOME (Json.Bool ok), SOME c, SOME m) =>
                     SOME (Response {seq = seq, requestSeq = r, success = ok, command = c,
                                     message = m, body = !bodyOpt})
                 | _ => NONE)
            | (SOME seq, SOME (Json.String "event")) =>
                (case nonEmptyStr (!eventOpt) of
                   SOME e => SOME (Event {seq = seq, event = e, body = !bodyOpt})
                 | NONE => NONE)
            | _ => NONE
          end
    | fromJson _ = NONE

  fun encode m = Framing.frame (Framing.ContentLength, Json.encode (toJson m))

  fun decode body = fromJson (Json.decode body) handle JsonPos.JsonError _ => NONE

  fun reply {seq, request = Request {seq = r, command, ...}, body} =
        SOME (Response {seq = seq, requestSeq = r, success = true, command = command, message = NONE, body = body})
    | reply _ = NONE

  fun refuse {seq, request = Request {seq = r, command, ...}, message} =
        SOME (Response {seq = seq, requestSeq = r, success = false, command = command, message = SOME message,
                        body = SOME (Json.Object [("error", Json.Object [("id", Json.int 1), ("format", Json.String message)])])})
    | refuse _ = NONE

  fun initialized seq = Event {seq = seq, event = "initialized", body = NONE}

  fun stopped {seq, reason, threadId, text} =
    Event {seq = seq, event = "stopped",
           body = SOME (Json.Object ([("reason", Json.String reason), ("threadId", Json.int threadId)]
                                     @ opt ("text", Option.map Json.String text)))}

  fun output {seq, category, output = text} =
    Event {seq = seq, event = "output",
           body = SOME (Json.Object [("category", Json.String category), ("output", Json.String text)])}

  fun terminated seq = Event {seq = seq, event = "terminated", body = NONE}

  fun exited {seq, exitCode} =
    Event {seq = seq, event = "exited", body = SOME (Json.Object [("exitCode", Json.int exitCode)])}
end
