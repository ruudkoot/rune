(* RFC 9535 JSONPath (February 2024) query compiler and evaluator supporting
   child/index/slice/wildcard/union/recursive-descent selectors, typed filter
   expressions, RFC 9485 I-Regexp `match`/`search` via `lib/regex`, built-in
   functions, and RFC 9535 normalized paths.

   Area: Data formats *)
signature JSON_PATH =
sig
  (* A compiled RFC 9535 JSONPath query. *)
  type query

  (* A matched node paired with its RFC 9535 section 2.7 normalized path. *)
  type node = {normalizedPath : string, value : Json.value}

  (* `parse s` compiles an RFC 9535 JSONPath query string (must begin with `$`).

     Raises: `JsonPos.JsonError` (`Path`) on syntax or filter type errors.

     Example: `JsonPath.query (JsonPath.parse "$.a[1]", Json.Object [("a", Json.Array [Json.int 10, Json.int 20])]) = [Json.int 20]` *)
  val parse : string -> query

  (* `toString q` returns the canonical source form of `q`. *)
  val toString : query -> string

  (* `query (q, doc)` evaluates `q` against `doc` and returns matched values. *)
  val query : query * Json.value -> Json.value list

  (* `queryNodes (q, doc)` evaluates `q` against `doc` and returns matched nodes
     with their RFC 9535 normalized paths (`$['a'][1]`). *)
  val queryNodes : query * Json.value -> node list

  (* `queryFirst (q, doc)` returns the first matched value, or `NONE`. *)
  val queryFirst : query * Json.value -> Json.value option

  (* `exists (q, doc)` is `true` iff `q` matches at least one node in `doc`. *)
  val exists : query * Json.value -> bool
end
