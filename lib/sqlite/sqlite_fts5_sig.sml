(* file: lib/sqlite/sqlite_fts5_sig.sml *)
(* SQLite FTS5 Full-Text Search virtual table module with binary-compatible
   shadow tables (`%_data`, `%_idx`, `%_content`, `%_docsize`, `%_config`),
   built-in tokenizers, BM25 ranking, `highlight`, and `snippet`.

   Area: Databases *)
signature SQLITE_FTS5 =
sig
  (* A single token emitted by an FTS5 tokenizer with UTF-8 byte offsets. *)
  type token =
    {text : string,
     startByte : int,
     endByte : int,
     colocated : bool}

  (* Pluggable FTS5 tokenizer specification. *)
  type tokenizer =
    {name : string,
     tokenize : string -> token list}

  (* `unicode61Tokenizer opts` builds the default SQLite FTS5 `unicode61`
     tokenizer with configurable diacritic removal (`0`, `1`, or `2`), extra
     `tokenChars`, and `separators`.

     Example: `#name (SqliteFts5.unicode61Tokenizer {removeDiacritics = 1, tokenChars = "", separators = ""}) = "unicode61"` *)
  val unicode61Tokenizer :
    {removeDiacritics : int, tokenChars : string, separators : string} -> tokenizer

  (* `asciiTokenizer opts` builds the FTS5 ASCII-only case-folding tokenizer.

     Example: `#name (SqliteFts5.asciiTokenizer {tokenChars = "", separators = ""}) = "ascii"` *)
  val asciiTokenizer : {tokenChars : string, separators : string} -> tokenizer

  (* `porterTokenizer base` wraps `base` with the Porter English stemmer.

     Example: `#name (SqliteFts5.porterTokenizer (SqliteFts5.asciiTokenizer {tokenChars = "", separators = ""})) = "porter"` *)
  val porterTokenizer : tokenizer -> tokenizer

  (* `trigramTokenizer {caseSensitive}` builds the FTS5 3-character substring
     tokenizer supporting `LIKE` and `GLOB` acceleration.

     Example: `#name (SqliteFts5.trigramTokenizer {caseSensitive = false}) = "trigram"` *)
  val trigramTokenizer : {caseSensitive : bool} -> tokenizer

  (* `moduleImpl extraTokenizers` constructs the `fts5` virtual table module
     registered by default on every `Sqlite.db` connection. *)
  val moduleImpl : tokenizer list -> SqliteVtab.module_impl
end
