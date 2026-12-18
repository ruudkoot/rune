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
end
