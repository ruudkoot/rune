(* Linear-time O(n * m) worst-case glob pattern matching supporting `*`, `?`,
   and `[...]` / `[!...]` / `[^...]` character classes (`lib/collections`).

   Replaces the exponential matcher in `lib/test/unit/filter.sml` and duplicates
   in `lib/test/runner/expectations.sml` and `lib/sqlite`.

   Area: Data structures, binary, and I/O *)
signature GLOB =
sig
  (* `matches (pattern, text)` reports whether `text` matches glob `pattern` in linear worst-case time.

     Example: `Glob.matches ("lib/*/test_[0-9]?.sml", "lib/io/test_4a.sml")` *)
  val matches : string * string -> bool

  (* `matchesCaseInsensitive (pattern, text)` matches ASCII case-insensitively. *)
  val matchesCaseInsensitive : string * string -> bool

  (* A pre-compiled UTF-8 codepoint glob pattern for repeated matching. *)
  type compiled_utf8

  (* `compileUtf8 pattern` compiles `pattern` over Unicode codepoints for repeated matching. *)
  val compileUtf8 : string -> compiled_utf8

  (* `matchesCompiledUtf8 (compiled, text)` reports whether UTF-8 `text` matches `compiled` in linear worst-case time. *)
  val matchesCompiledUtf8 : compiled_utf8 * string -> bool

  (* `matchesUtf8 (pattern, text)` reports whether UTF-8 `text` matches `pattern` by Unicode codepoints in linear worst-case time.

     Example: `Glob.matchesUtf8 ("a?c", "a\195\169c")` *)
  val matchesUtf8 : string * string -> bool
end
