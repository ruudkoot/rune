(* CPP for Haskell (the haskell2010 roadmap's D12 and M20): lib/language/cpp's
   traditional preprocessor over lines of Haskell, read as Haskell reads
   them, so that Haskell's own tokens pass.

   A line of code is cut where Haskell cuts it: a string literal (a gap in
   it going on over lines), a character literal, a `--` comment and a
   nested `{-` comment pass as they stand, and macros are expanded in the
   rest, a pragma `{-# ... #-}` among it. A name is Haskell's: a letter or
   an underscore, then letters, digits, underscores and primes, so that
   `x'` is no use of a macro `x`. In this it departs from `ghc -cpp`, whose
   C preprocessor reads `'` as the start of a character literal, expands
   macros in comments, joins a line that ends in a backslash to the next,
   and drops C's comments from code; a directive line is C's in both.

   Area: Compiler and languages *)
signature HS_CPP =
sig
  (* `reader ()` reads lines of Haskell from the start of a file, what a
     line leaves open (a nested comment, a string gap) carried to the next. *)
  val reader : unit -> Cpp.reader

  (* `run {file, text, predefined, resolve}` preprocesses the text of the
     module `file` as rhc does, giving `Cpp.run`'s result.

     `predefined` are the macros defined first, as for `Cpp.run`; no
     condition is wider than 64 bits; and `MIN_VERSION_p (a, b, c)` is 0
     for every `p`, since rhc offers no package.

     Raises: `Cpp.Error` as `Cpp.run` raises it. *)
  val run : {file : string, text : string, predefined : (string * string) list, resolve : Cpp.resolver} ->
            {text : string, lines : Cpp.location vector, warnings : (Cpp.location * string) list, macros : string list}

  (* `program {file, bytes, root}` is the program text after CPP of the
     module of the file `file`, whose bytes are `bytes`.

     It is `run`'s text, of GHC's unlit of a literate file
     (`HsLiterate.Kept`, the haskell2010 roadmap's C10) and of the bytes of
     another, with no macro predefined (no `__GLASGOW_HASKELL__`) and
     `#include` confined to the directory `root` (`Cpp.confined`): a quoted
     name beside the file that includes it, within `root`, and no other.
     The text says each line where the file has it
     (`HsSource.preprocessed`), a line an `#include` inserts at the
     `#include`; `warnings` are the `#warning`s, each at the start of its
     line in the text.

     Raises: `HsSource.Error` where a literate file does not unlit, and at
     a CPP error, where the file has it; an error of a file it includes is
     at the file's start, and names that file's place. *)
  val program : {file : string, bytes : string, root : string} ->
                {text : HsSource.text, warnings : {at : int, msg : string} list}
end
