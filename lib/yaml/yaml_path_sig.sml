(* Typed YAML path expressions supporting RFC 6901 JSON Pointer and dot/yq
   navigation syntax for querying and surgically updating YAML documents.

   Area: Data formats *)
signature YAML_PATH =
sig
  (* A single navigation step in a YAML path. *)
  datatype segment =
      Key of string          (* String mapping key, e.g. `.services` or `/services`. *)
    | ValueKey of Yaml.value (* Arbitrary non-string YAML mapping key. *)
    | Index of int           (* 0-based (or negative from-end) sequence index. *)
    | Append                 (* RFC 6901 `/-` append-to-sequence target. *)
    | Wildcard               (* `[]` or `.*`: all sequence items or mapping values. *)
    | Recursive              (* `..`: recursive descent over all descendant nodes. *)

  (* A compiled path sequence from document root to target node(s). *)
  type path

  (* The root path (zero segments). *)
  val root : path

  (* `fromSegments segs` builds a `path` from explicit segments. *)
  val fromSegments : segment list -> path

  (* `segments p` returns the segment list of `p`. *)
  val segments : path -> segment list

  (* `child (p, k)` appends `Key k` to `p`. *)
  val child : path * string -> path

  (* `index (p, i)` appends `Index i` to `p`. *)
  val index : path * int -> path

  (* `append p` appends the `Append` (`-`) segment to `p`. *)
  val append : path -> path

  (* `concat (p1, p2)` concatenates `p1` followed by `p2`. *)
  val concat : path * path -> path

  (* `isConcrete p` is `true` iff `p` contains no `Wildcard` or `Recursive`
     segments (valid as a single-target update path). *)
  val isConcrete : path -> bool

  (* `equal (p1, p2)` tests path equality using `Yaml.equal` on `ValueKey`s. *)
  val equal : path * path -> bool

  (* `parseJsonPointer s` parses an RFC 6901 JSON Pointer (`""`, `"/a/b/0"`,
     `"/a~1b/c~0d/-"`).

     Raises: `YamlPos.YamlError` (`Path`) on missing leading `/` or invalid `~` escape.

     Example: `YamlPath.toJsonPointer (YamlPath.parseJsonPointer "/a/b/0") = "/a/b/0"` *)
  val parseJsonPointer : string -> path

  (* `toJsonPointer p` renders a concrete string/index/append path as RFC 6901.

     Raises: `YamlPos.YamlError` (`Path`) if `p` contains wildcards or non-string keys. *)
  val toJsonPointer : path -> string

  (* `parseDot s` parses a dot/yq path expression (`"."`, `".services.web.ports[0]"`,
     `".items[].name"`, `".\"a.b\"[-1]"`).

     Raises: `YamlPos.YamlError` (`Path`) on invalid syntax.

     Example: `YamlPath.toDot (YamlPath.parseDot ".services.web.ports[0]") = ".services.web.ports[0]"` *)
  val parseDot : string -> path

  (* `toDot p` renders `p` in canonical dot/yq syntax. *)
  val toDot : path -> string

  (* `get (p, v)` evaluates concrete path `p` against `v`, returning `SOME target`
     or `NONE`. *)
  val get : path * Yaml.value -> Yaml.value option

  (* `getAll (p, v)` evaluates general path `p` (including wildcards and
     recursive descent) against `v`, returning all matched values in document order. *)
  val getAll : path * Yaml.value -> Yaml.value list

  (* `exists (p, v)` is `true` iff `p` matches at least one node in `v`. *)
  val exists : path * Yaml.value -> bool
end
