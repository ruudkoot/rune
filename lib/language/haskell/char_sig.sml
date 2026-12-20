(* The classes of characters of the Haskell 98 Report's lexical syntax
   (chapter 2, section 9.2), by code point.

   Above ASCII the Report's classes are those of Unicode, by Rune's
   `lib/unicode`: `uniWhite` a character "defined as whitespace", of the
   property White_Space (the reading R159; the haskell2010 roadmap's D26,
   in every edition), which adds next line, U+0085, and the line and
   paragraph separators, U+2028 and U+2029, to the space separators; and
   by the general category (the haskell98 roadmap's D21) `uniSmall` a
   lowercase letter, `uniLarge` an uppercase or titlecase one, `uniDigit`
   a decimal digit, `uniSymbol` a symbol or a punctuation mark. A
   character of no class, a letter of no case (Lo, Lm), a mark, a number
   not decimal, a control other than next line or a format character, is
   refused outside a comment or a literal; the lexer reads any character in a comment or a
   literal (the reading R5). No white character above ASCII ends a line:
   2.2's `newline` is a return, a line feed or a form feed.

   Area: Compiler and languages *)
signature HS_CHAR =
sig
  (* A class of the lexical syntax. *)
  datatype class =
      Small    (* `small`: `a` to `z`, `_` and a lowercase letter *)
    | Large    (* `large`: `A` to `Z` and an uppercase or titlecase letter *)
    | Digit    (* `digit`: `0` to `9` and a decimal digit *)
    | Symbol   (* `symbol`: `ascSymbol` and a symbol or punctuation that is not `special`, `_`, `:`, a quotation mark *)
    | White    (* `whitechar`: space, tab, the line ends, vertical tab and a white space above ASCII *)
    | Special  (* `special`: one of `(),;[]` and the backquote and braces *)
    | Colon    (* `:`, which begins a constructor operator *)
    | Quote    (* the two quotation marks, `"` and `'` *)
    | Unknown  (* no class: a control character, or a character above ASCII of none of the classes above *)

  (* `classify c` is the class of the code point `c`; `Unknown` for a
     negative `c`. *)
  val classify : int -> class

  (* `isIdent c` is whether `c` may continue an identifier: a small or a
     large letter, a digit or `'`. *)
  val isIdent : int -> bool

  (* `isSymbol c` is whether `c` may continue an operator: a symbol or `:`. *)
  val isSymbol : int -> bool
end
