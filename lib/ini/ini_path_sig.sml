(* Structured path expressions for addressing root keys, sections, Git
   subsections, keys, and multi-valued entry occurrences in INI documents,
   with RFC 6901 JSON Pointer interoperability.

   Area: Data formats *)
signature INI_PATH =
sig
  (* A concrete or indexed target inside an INI document. Pure `eqtype`. *)
  datatype target =
      DocRoot
    | SectionTarget of Ini.section_key
    | KeyTarget of Ini.section_key * string
    | IndexTarget of Ini.section_key * string * int

  (* A compiled INI path. Pure `eqtype`. *)
  type path

  (* The document root path (`""`). *)
  val root : path

  (* `section s` targets section `s`. *)
  val section : Ini.section_key -> path

  (* `key (s, k)` targets key `k` in section `s`. *)
  val key : Ini.section_key * string -> path

  (* `index (s, k, i)` targets occurrence `i` (0-based, or negative from end)
     of multi-valued key `k` in section `s`. *)
  val index : Ini.section_key * string * int -> path

  (* `targetOf p` exposes the structured `target` of `p`. *)
  val targetOf : path -> target

  (* `equal (a, b)` tests structural path equality. *)
  val equal : path * path -> bool

  (* `parse s` parses a native INI path string into a compiled `path`.

     Accepts `""` (`DocRoot`), `"[db]"` / `"db"` (section),
     `"[remote \"origin\"]"` (Git subsection), `".root_key"` (root key),
     `"db.host"` (section key), and `"remote.\"origin\".fetch[0]"` (indexed
     multi-value).

     Raises: `IniPos.IniError` (`Path`) on malformed path syntax.

     Example: `IniPath.toString (IniPath.parse "db.host") = "db.host"` *)
  val parse : string -> path

  (* `toString p` renders `p` in canonical INI path syntax. *)
  val toString : path -> string

  (* `parseJsonPointer s` parses an RFC 6901 JSON Pointer (`""`, `"/db"`,
     `"/db/host"`, `"/remote.origin/fetch/0"`, `"//root_key"`).

     Raises: `IniPos.IniError` (`Path`) on malformed JSON Pointer. *)
  val parseJsonPointer : string -> path

  (* `toJsonPointer p` renders `p` as an RFC 6901 JSON Pointer. *)
  val toJsonPointer : path -> string

  (* `get (p, d)` evaluates `p` against `d`, returning the targeted string value
     (or `NONE` if `p` points to a section/root or is absent). *)
  val get : path * Ini.document -> string option

  (* `getAll (p, d)` returns all string values matched by `p` in `d`. *)
  val getAll : path * Ini.document -> string list

  (* `exists (p, d)` is `true` iff `p` resolves to an existing section, key, or
     occurrence in `d`. *)
  val exists : path * Ini.document -> bool
end
