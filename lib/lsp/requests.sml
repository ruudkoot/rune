(* Pending request ids and their ownership, independent of transports.

   Implements: LSP_REQUESTS *)
structure LspRequests :> LSP_REQUESTS =
struct
  datatype 'a t = Table of {prefix : string, limit : int, next : IntInf.int ref,
                           count : int ref, pending : (JsonRpc.id * 'a) list ref}
  exception Full
  fun new {prefix, maxPending} =
    if maxPending <= 0 orelse not (Utf8.isValid prefix) then raise Domain
    else Table {prefix = prefix, limit = maxPending, next = ref (IntInf.fromInt 0),
                count = ref 0, pending = ref []}
  fun size (Table {count, ...}) = !count
  fun reserve (Table {limit, count, pending, ...}, id, data) =
    let val _ = LspProtocol.idToJson id
    in if List.exists (fn (key, _) => key = id) (!pending) then false
       else if !count >= limit then raise Full
       else (pending := (id, data) :: !pending; count := !count + 1; true) end
  fun issue (table as Table {prefix, limit, next, count, pending}, {method, params, data}) =
    let val () = if !count >= limit then raise Full else ()
        fun fresh n =
          let val id = JsonRpc.String (prefix ^ IntInf.toString n)
          in if List.exists (fn (key, _) => key = id) (!pending) then fresh (IntInf.+ (n, 1)) else (id, n) end
        val (id, n) = fresh (!next)
        val message = JsonRpc.Request {id = id, method = method, params = params}
        val _ = LspProtocol.encode message
        val _ = reserve (table, id, data)
        val () = next := IntInf.+ (n, 1)
    in message end
  fun take (Table {count, pending, ...}, id) =
    let
      fun loop ([], _) = NONE
        | loop ((entry as (key, data)) :: rest, acc) =
            if key = id then
              (pending := List.revAppend (acc, rest);
               count := !count - 1;
               SOME data)
            else loop (rest, entry :: acc)
    in loop (!pending, []) end
  fun resolve (table, JsonRpc.Response {id = SOME id, outcome}) = Option.map (fn data => (data, outcome)) (take (table, id))
    | resolve _ = NONE
  fun cancel (table, id) = Option.map (fn data => (JsonRpc.cancel id, data)) (take (table, id))
  fun clear (Table {count, pending, ...}) =
    let val entries = !pending in pending := []; count := 0; List.map #2 entries end
end
