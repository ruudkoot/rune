(* RFC 6901 JSON Pointer parsing, URI fragment encoding, lookup, and pure
   functional updates over `Json.value`.

   Area: Data formats *)
signature JSON_POINTER =
sig
  (* A compiled RFC 6901 JSON Pointer (pure `eqtype`). *)
  eqtype pointer

  (* The root pointer `""`. *)
  val root : pointer

  (* `fromTokens ts` builds a pointer from unescaped reference tokens `ts`. *)
  val fromTokens : string list -> pointer

  (* `tokens p` returns the unescaped reference tokens of `p`. *)
  val tokens : pointer -> string list

  (* `child (p, k)` appends object member token `k` to `p`. *)
  val child : pointer * string -> pointer

  (* `index (p, i)` appends non-negative array index `i` to `p`.

     Raises: `JsonPos.JsonError` (`Pointer`) if `i < 0`. *)
  val index : pointer * int -> pointer

  (* `append p` appends the RFC 6901 `"-"` end-of-array token to `p`. *)
  val append : pointer -> pointer

  (* `concat (p1, p2)` concatenates `p1` followed by `p2`. *)
  val concat : pointer * pointer -> pointer

  (* `isProperPrefix (a, b)` is `true` iff `a` is a strict ancestor of `b`. *)
  val isProperPrefix : pointer * pointer -> bool

  (* `parse s` parses an RFC 6901 JSON Pointer (`""`, `"/a/b/0"`, `"/a~1b/c~0d"`).

     Raises: `JsonPos.JsonError` (`Pointer`) on missing leading `/` or invalid `~` escape.

     Example: `JsonPointer.toString (JsonPointer.parse "/a~1b/0") = "/a~1b/0"` *)
  val parse : string -> pointer

  (* `toString p` renders `p` in RFC 6901 syntax (`~` -> `~0`, `/` -> `~1`). *)
  val toString : pointer -> string

  (* `parseUriFragment s` parses an RFC 6901 section 6 URI fragment (`"#"`, `"#/a%20b/0"`). *)
  val parseUriFragment : string -> pointer

  (* `toUriFragment p` renders `p` as an RFC 6901 section 6 URI fragment. *)
  val toUriFragment : pointer -> string

  (* `get (p, v)` resolves `p` against `v`, enforcing RFC 6901 no-leading-zero array indices. *)
  val get : pointer * Json.value -> Json.value option

  (* `exists (p, v)` is `true` iff `p` resolves to a value in `v`. *)
  val exists : pointer * Json.value -> bool

  (* `set (p, newVal, doc)` inserts or replaces `newVal` at `p` in `doc`. *)
  val set : pointer * Json.value * Json.value -> Json.value

  (* `remove (p, doc)` removes the value at `p` from `doc`. *)
  val remove : pointer * Json.value -> Json.value
end
