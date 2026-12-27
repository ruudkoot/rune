(* JsonRpc: JSON-RPC 2.0's messages over Json.

   Implements: JSON_RPC *)
structure JsonRpc :> JSON_RPC =
struct
  datatype id = Number of IntInf.int | String of string
  type error = {code : IntInf.int, message : string, data : Json.value option}
  datatype outcome = Result of Json.value | Error of error
  datatype message =
      Request of {id : id, method : string, params : Json.value option}
    | Notification of {method : string, params : Json.value option}
    | Response of {id : id option, outcome : outcome}
  datatype read = Message of message | Invalid of error * id option

  val parseError = IntInf.fromInt ~32700
  val invalidRequest = IntInf.fromInt ~32600
  val methodNotFound = IntInf.fromInt ~32601
  val invalidParams = IntInf.fromInt ~32602
  val internalError = IntInf.fromInt ~32603
  val requestCancelled = IntInf.fromInt ~32800

  exception Unknown
  exception Failed of error

  val integerJson = Json.intInf
  val integerOf = Json.toIntInf
  fun idJson (Number n) = integerJson n
    | idJson (String s) = Json.String s

  fun errorJson ({code, message, data} : error) =
    Json.Object ([("code", integerJson code), ("message", Json.String message)]
                 @ (case data of SOME d => [("data", d)] | NONE => []))

  fun toJson m =
    let
      val version = ("jsonrpc", Json.String "2.0")
      fun params NONE = []
        | params (SOME p) = [("params", p)]
    in
      case m of
        Request {id, method, params = p} =>
          Json.Object ([version, ("id", idJson id), ("method", Json.String method)] @ params p)
      | Notification {method, params = p} => Json.Object ([version, ("method", Json.String method)] @ params p)
      | Response {id, outcome} =>
          Json.Object ([version, ("id", case id of SOME i => idJson i | NONE => Json.Null)]
                       @ (case outcome of Result r => [("result", r)] | Error e => [("error", errorJson e)]))
    end

  fun bad (why, id) = Invalid ({code = invalidRequest, message = "Invalid Request: " ^ why, data = NONE}, id)

  fun idOf v =
    case v of
      Json.Number _ => Option.map Number (integerOf v)
    | Json.String s => SOME (String s)
    | _ => NONE

  fun hasDuplicates (names : string list, members : (string * Json.value) list) : bool =
    List.exists (fn name =>
      let
        fun count ([], c) = c > 1
          | count ((k, _) :: rest, c) =
              if k = name then (if c >= 1 then true else count (rest, c + 1))
              else count (rest, c)
      in count (members, 0) end) names

  fun fromJson v =
    case v of
      Json.Object members =>
        if hasDuplicates (["jsonrpc", "id", "method", "params", "result", "error"], members) then
          bad ("duplicate envelope member", NONE)
        else
          let
            fun get name = Json.member (name, v)
            val rawId = get "id"
            val id = Option.mapPartial idOf rawId
            val idOk = case rawId of NONE => true | SOME Json.Null => true | SOME i => isSome (idOf i)
            val params = get "params"
            val paramsOk = case params of NONE => true | SOME (Json.Object _) => true | SOME (Json.Array _) => true | _ => false
            val res = get "result"
            val err = get "error"
          in
            if get "jsonrpc" <> SOME (Json.String "2.0") then bad ("\"jsonrpc\" is not \"2.0\"", id)
            else if not idOk then bad ("an id that is no number or string", NONE)
            else
              case get "method" of
                SOME (Json.String m) =>
                  if isSome res orelse isSome err then
                    bad ("message mixes request and response members", id)
                  else if not paramsOk then bad ("params that are no array or object", id)
                  else (case rawId of
                          NONE => Message (Notification {method = m, params = params})
                        | SOME _ => (case id of
                                       SOME i => Message (Request {id = i, method = m, params = params})
                                     | NONE => bad ("a request whose id is null", NONE)))
              | SOME _ => bad ("a method that is no string", id)
              | NONE =>
                  if isSome params then bad ("a response with params", id)
                  else
                    (case rawId of
                       NONE => bad ("a response without an id", NONE)
                     | SOME _ =>
                         (case (res, err) of
                            (SOME r, NONE) =>
                              (case id of
                                 SOME _ => Message (Response {id = id, outcome = Result r})
                               | NONE => bad ("a result response whose id is null", NONE))
                          | (NONE, SOME (e as Json.Object ems)) =>
                              if hasDuplicates (["code", "message", "data"], ems) then
                                bad ("duplicate error member", id)
                              else
                                (case (Option.mapPartial integerOf (Json.member ("code", e)), Json.member ("message", e)) of
                                   (SOME code, SOME (Json.String msg)) =>
                                     Message (Response {id = id, outcome = Error {code = code, message = msg,
                                                                                 data = Json.member ("data", e)}})
                                 | _ => bad ("an error without a code and a message", id))
                          | _ => bad ("neither a method, nor one of a result and an error", id)))
          end
    | _ => bad ("not an object", NONE)

  datatype parsed = Parsed of Json.value | Unparsed of string

  fun decode text =
    case (Parsed (Json.decode text) handle JsonPos.JsonError e => Unparsed (#message e)) of
      Unparsed why => [Invalid ({code = parseError, message = "Parse error: " ^ why, data = NONE}, NONE)]
    | Parsed (Json.Array []) => [bad ("an empty batch", NONE)]
    | Parsed (Json.Array vs) => map fromJson vs
    | Parsed v => [fromJson v]

  fun encode [m] = Json.encode (toJson m)
    | encode ms = Json.encode (Json.Array (map toJson ms))

  fun answer (serve, m) =
    case m of
      Request {id, method, params} =>
        SOME (Response {id = SOME id,
                        outcome = (Result (serve (method, params))
                                   handle Unknown => Error {code = methodNotFound, message = "Method not found: " ^ method,
                                                            data = NONE}
                                        | Failed e => Error e)})
    | Notification {method, params} => ((ignore (serve (method, params)) handle Unknown => () | Failed _ => ()); NONE)
    | Response _ => NONE

  fun cancel i = Notification {method = "$/cancelRequest", params = SOME (Json.Object [("id", idJson i)])}

  fun cancelled (Notification {method = "$/cancelRequest", params = SOME (p as Json.Object ms)}) =
        if hasDuplicates (["id"], ms) then NONE
        else Option.mapPartial idOf (Json.member ("id", p))
    | cancelled _ = NONE
end
