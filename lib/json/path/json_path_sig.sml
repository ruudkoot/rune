(* RFC 9535 JSONPath query compiler and evaluator over `lib/json`.

   Supports child, index, slice, wildcard, union, and recursive-descent
   selectors, typed filter expressions, RFC 9485 I-Regexp `match`/`search` via
   `lib/regex`, built-in functions (`length`, `count`, `value`), RFC 9535
   section 2.7 normalized paths, and bounded parser and evaluation limits.

   Area: Data formats *)
signature JSON_PATH =
sig
  (* A compiled RFC 9535 JSONPath query. *)
  type query

  (* A matched node paired with its RFC 9535 section 2.7 normalized path. *)
  type node = {normalizedPath : string, value : Json.value}

  (* Parser nesting and evaluation work limits for untrusted queries. *)
  type limits = {
    maxDepth : int,     (* Maximum filter, parenthesis, and function nesting depth. *)
    maxEvalNodes : int  (* Maximum nodes visited or emitted per evaluation. *)
  }

  (* Default resource bounds (`maxDepth = 256`, `maxEvalNodes = 100000`).

     Example: `#maxDepth JsonPath.defaultLimits = 256 andalso #maxEvalNodes JsonPath.defaultLimits = 100000` *)
  val defaultLimits : limits

  (* `parseWith lim s` compiles an RFC 9535 JSONPath query string under `lim`.

     Raises: `Domain` when `maxDepth` or `maxEvalNodes` in `lim` is not positive.

     Raises: `JsonPos.JsonError` (`Path` or `Limit`) on syntax, type, or depth errors. *)
  val parseWith : limits -> string -> query

  (* `parse s` compiles an RFC 9535 JSONPath query string (must begin with `$`).

     Raises: `JsonPos.JsonError` (`Path` or `Limit`) on syntax, type, or depth errors.

     Example: `JsonPath.query (JsonPath.parse "$.a[1]", Json.Object [("a", Json.Array [Json.int 10, Json.int 20])]) = [Json.int 20]` *)
  val parse : string -> query

  (* `toString q` returns the canonical source form of `q`. *)
  val toString : query -> string

  (* `queryWith lim (q, doc)` evaluates `q` against `doc` under `lim` and returns matched values.

     Raises: `Domain` when `maxDepth` or `maxEvalNodes` in `lim` is not positive.

     Raises: `JsonPos.JsonError` (`Limit`) when evaluation exceeds `maxEvalNodes`. *)
  val queryWith : limits -> query * Json.value -> Json.value list

  (* `queryNodesWith lim (q, doc)` evaluates `q` against `doc` under `lim` and returns matched nodes.

     Raises: `Domain` when `maxDepth` or `maxEvalNodes` in `lim` is not positive.

     Raises: `JsonPos.JsonError` (`Limit`) when evaluation exceeds `maxEvalNodes`. *)
  val queryNodesWith : limits -> query * Json.value -> node list

  (* `query (q, doc)` evaluates `q` against `doc` and returns matched values.

     Raises: `JsonPos.JsonError` (`Limit`) when evaluation exceeds `defaultLimits`. *)
  val query : query * Json.value -> Json.value list

  (* `queryNodes (q, doc)` evaluates `q` against `doc` and returns matched nodes.

     Each matched node carries its RFC 9535 normalized path (`$['a'][1]`).

     Raises: `JsonPos.JsonError` (`Limit`) when evaluation exceeds `defaultLimits`. *)
  val queryNodes : query * Json.value -> node list

  (* `queryFirst (q, doc)` returns the first matched value, or `NONE`.

     Raises: `JsonPos.JsonError` (`Limit`) when evaluation exceeds `defaultLimits`. *)
  val queryFirst : query * Json.value -> Json.value option

  (* `exists (q, doc)` is `true` iff `q` matches at least one node in `doc`.

     Raises: `JsonPos.JsonError` (`Limit`) when evaluation exceeds `defaultLimits`. *)
  val exists : query * Json.value -> bool
end
