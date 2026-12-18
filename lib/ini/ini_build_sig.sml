(* Validating SML '97 combinators for constructing INI documents guaranteed to
   serialize cleanly under a chosen dialect.

   Every combinator validates UTF-8 strings, dialect section/key naming rules,
   and duplicate policies eagerly.

   Area: Data formats *)
signature INI_BUILD =
sig
  (* An entry item fragment inside a section or root block. *)
  type item

  (* A top-level section or root block fragment. *)
  type block

  (* ---- Entry combinators ---- *)

  (* `entry (k, v)` creates a valued entry `k = v`. *)
  val entry : string * string -> item

  (* `optEntry (k, vo)` creates `[entry (k, v)]` when `vo = SOME v`, or `[]` on `NONE`. *)
  val optEntry : string * string option -> item list

  (* `flag k` creates a valueless bare key `k` (or `k = true` in Git mode). *)
  val flag : string -> item

  (* `boolEntry (k, b)` formats `b` as `"true"` / `"false"`. *)
  val boolEntry : string * bool -> item

  (* `intEntry (k, n)` formats `n` in ASCII decimal (never SML `~`). *)
  val intEntry : string * int -> item

  (* `intInfEntry (k, n)` formats `n` in ASCII decimal. *)
  val intInfEntry : string * IntInf.int -> item

  (* `realEntry (k, x)` formats finite `x` in ASCII decimal (never SML `~`). *)
  val realEntry : string * real -> item

  (* `listEntry sep (k, xs)` joins `xs` with separator `sep` (escaping `sep`
     in Freedesktop mode). *)
  val listEntry : char -> string * string list -> item

  (* `localizedEntry (k, locale, v)` builds a Freedesktop localized key `k[locale] = v`. *)
  val localizedEntry : string * string * string -> item

  (* `arrayPushEntry (k, v)` builds a PHP `k[] = v` entry. *)
  val arrayPushEntry : string * string -> item

  (* `arrayAssocEntry (k, sub, v)` builds a PHP `k[sub] = v` entry. *)
  val arrayAssocEntry : string * string * string -> item

  (* `comment text` attaches a standalone comment line (preserved by `render`). *)
  val comment : string -> item

  (* `blank` inserts a blank separator line (preserved by `render`). *)
  val blank : item

  (* ---- Block & document combinators ---- *)

  (* `root items` constructs root-level entries appearing before any `[section]`. *)
  val root : item list -> block

  (* `section (name, items)` constructs a `[name]` section block. *)
  val section : string * item list -> block

  (* `subsection (name, sub, items)` constructs a Git `[name "sub"]` section block. *)
  val subsection : string * string * item list -> block

  (* `sectionComment text` inserts a standalone top-level comment block. *)
  val sectionComment : string -> block

  (* `build cfg blocks` validates and compiles `blocks` into an `Ini.document`
     under `cfg`.

     Raises: `IniPos.IniError` on invalid section/key names, UTF-8 errors, or
     policy violations under `cfg`.

     Example: `Ini.get (IniBuild.build IniConfig.default [IniBuild.section ("app", [IniBuild.entry ("name", "rune"), IniBuild.intEntry ("port", 8080)])], Ini.sec "app", "port") = SOME "8080"` *)
  val build : IniConfig.config -> block list -> Ini.document

  (* `render opts blocks` validates and renders `blocks` directly as an INI
     string preserving `comment` and `blank` items. *)
  val render : IniConfig.emit_config -> block list -> string
end
