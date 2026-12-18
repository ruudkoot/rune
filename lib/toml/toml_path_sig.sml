(* Typed TOML path expressions supporting native TOML dotted-key + index syntax
   and RFC 6901 JSON Pointer for querying and surgically updating TOML documents.

   Area: Data formats *)
signature TOML_PATH =
sig
  (* A single navigation step in a TOML path. *)
  datatype segment =
      Key of string (* Table key segment, e.g. `package` or `"serde.json"`. *)
    | Index of int  (* 0-based (or negative from-end) array / array-of-tables index. *)
    | Append        (* Append-to-array (`-` in RFC 6901) target. *)
    | Wildcard      (* `[]` or `.*`: all array elements or all table values. *)
    | Recursive     (* `..`: recursive descent over all descendant values. *)

  (* A compiled path sequence from document root to target node(s). *)
  type path

  (* The root path (zero segments, targeting the root table). *)
  val root : path

  (* `fromSegments segs` builds a `path` from explicit segments. *)
  val fromSegments : segment list -> path

  (* `segments p` returns the segment list of `p`. *)
  val segments : path -> segment list

  (* `child (p, k)` appends `Key k` to `p`. *)
  val child : path * string -> path

  (* `index (p, i)` appends `Index i` to `p`. *)
  val index : path * int -> path

  (* `append p` appends the `Append` segment to `p`. *)
  val append : path -> path

  (* `concat (p1, p2)` concatenates `p1` followed by `p2`. *)
  val concat : path * path -> path

  (* `isConcrete p` is `true` iff `p` contains no `Wildcard` or `Recursive`
     segments (valid as a single-target update path). *)
  val isConcrete : path -> bool

  (* `equal (p1, p2)` tests structural path equality. *)
  val equal : path * path -> bool

  (* `parse s` parses a native TOML path (`""`, `"package.version"`,
     `"dependencies.\"serde-json\".features[0]"`, `"bin[-1].name"`,
     `"products[].price"`).

     Raises: `TomlPos.TomlError` (`Path`) on invalid syntax.

     Example: `TomlPath.toString (TomlPath.parse "package.version") = "package.version"` *)
  val parse : string -> path

  (* `toString p` renders `p` in canonical TOML path syntax. *)
  val toString : path -> string

  (* `parseJsonPointer s` parses an RFC 6901 JSON Pointer (`""`, `"/package/name"`,
     `"/bin/0/name"`, `"/a~1b/c~0d/-"`).

     Raises: `TomlPos.TomlError` (`Path`) on missing leading `/` or bad `~` escape.

     Example: `TomlPath.toJsonPointer (TomlPath.parseJsonPointer "/package/name") = "/package/name"` *)
  val parseJsonPointer : string -> path

  (* `toJsonPointer p` renders a concrete path as RFC 6901 JSON Pointer.

     Raises: `TomlPos.TomlError` (`Path`) if `p` contains wildcards or recursion. *)
  val toJsonPointer : path -> string

  (* `get (p, v)` evaluates concrete path `p` against `v`, returning `SOME target`
     or `NONE`. *)
  val get : path * Toml.value -> Toml.value option

  (* `getAll (p, v)` evaluates general path `p` (including wildcards and
     recursive descent) against `v`, returning all matched values in document order. *)
  val getAll : path * Toml.value -> Toml.value list

  (* `exists (p, v)` is `true` iff `p` matches at least one value in `v`. *)
  val exists : path * Toml.value -> bool
end
