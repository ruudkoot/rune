(* The lexer of Haskell 98: the Report's chapter 2 and section 9.2, over
   program text.

   The whole of a file becomes a vector of tokens before anything is
   parsed, and nothing here depends on layout or on the parser, so that
   this much of the language is a function of the text. Each token keeps
   the trivia before it, and the end of the input keeps the trivia after
   the last token, so that every byte of the text is in exactly one
   token or one stretch of trivia.

   The readings it makes, of `results/E9/readings.md` in the haskell98
   roadmap's evidence:

   - R4: the end of the file ends a line comment.
   - R5: any character at all in a comment or a literal; identifiers and
     operators by the Report's classes (`HsChar`).
   - R6: ASCII digits only in a numeric literal.
   - R7: `F..` is the operator `.` qualified by `F`; `F.=` is `F` then
     `.=`; `M.where` is `M`, `.` and `where`; and, by the longest lexeme
     the text gives, `x F.-- y` is `x F.- - y` (R77), since `--` is dashes
     and no operator, and `x F.-> y` is `x F.- > y`.
   - R8: `--:` is an operator; a numeric escape above 0x10FFFF is an
     error.
   - A byte that is not part of a sequence of UTF-8 is read as the code
     point of its value, as Latin-1 would (the Report is silent on the
     bytes of a file).
   - A byte order mark at the head of the file is trivia.

   Area: Compiler and languages *)
signature HS_LEXER =
sig
  (* How to read: the language of the module read (HsLanguage).

     The lexer tests its HierarchicalModules: a dotted module name, such as
     Data.List, read as one qualifier, which Haskell 98's `modid` is not
     (the haskell98 roadmap's D35, Haskell 2010's 5.1); and GHC's lexical
     extensions (the haskell2010 roadmap's M19), as GHC 9.14.1's
     GHC/Parser/Lexer.x has them: BinaryLiterals' `0b`, HexFloatLiterals' `0x1.8p4`,
     NumericUnderscores' `1_000`; NegativeLiterals' and LexicalNegation's
     negative literal, a `-` and a digit after no closing token, its value
     and its text with the sign; LexicalNegation's `PREFIXMINUS`, the
     other `-` a `VARSYM`; MultilineStrings' `"""`; and UnicodeSyntax's
     symbols for `::`, `=>`, `->` and `<-`, and for `forall` where
     ExplicitForAll is on (refused where it is off), refusing that for the
     linear arrow, which rhc does not support. Each changes how some valid
     program of the Report is read, so a module without it is read as the
     Report reads it. *)
  type options = {language : HsLanguage.t}

  (* Haskell 98's. *)
  val defaults : options

  (* `tokens (options, file, text)` is the tokens of the program text
     `text` of the file `file`, the last of them `EOF`.

     Raises: `HsSource.Error` for a lexical error: a character outside
     the Report's classes, a literal or a nested comment left open, an
     escape that is none. *)
  val tokens : options * string * string -> HsToken.item vector
end
