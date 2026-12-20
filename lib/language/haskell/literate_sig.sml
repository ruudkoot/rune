(* Literate Haskell (the Report's section 9.4): the program text of a
   literate file.

   The program text has the length of the file, byte for byte, so that a
   position of the one is a position of the other: a program line keeps
   its bytes but for its leading `>`, which becomes a space, so that its
   columns are the file's, and every byte of a line of commentary but its
   line end becomes a space. Layout sees no line of commentary, and the
   trivia that an exact print takes from the file keep it.

   Area: Compiler and languages *)
signature HS_LITERATE =
sig
  (* `isLiterate name` is whether `name` is that of a literate file: it
     ends in `.lhs`. *)
  val isLiterate : string -> bool

  (* `unlit (file, bytes)` is the program text of the literate file
     `file`, whose bytes are `bytes`.

     A line that begins with `>` is a program line, and so is every line
     between a line that begins with `\begin{code}` and one that begins
     with `\end{code}`; every other line is commentary.

     Raises: `HsSource.Error` for a program line next to a line of
     commentary that is not blank, for a `\begin{code}` that no
     `\end{code}` closes, and for an `\end{code}` that no `\begin{code}`
     opened. *)
  val unlit : string * string -> string

  (* How unlit reads a line whose first byte is `#`.

     `Blanked` reads it as the Report's commentary, blanked, as `unlit`
     does; `Kept` as GHC's unlit, which keeps it for CPP: byte for byte but
     a `#!` line, which is blanked, and parting a program line from a line
     of commentary, as a blank line does. A `#` after the line's first
     byte, as in a program line `>#if`, is read alike by both. *)
  datatype hashes = Blanked | Kept

  (* `unlitWith hashes (file, bytes)` is `unlit (file, bytes)`, its `#`
     lines read as `hashes` says.

     Under `Kept` it is the program text of a literate file before CPP
     (the haskell2010 roadmap's C10, HsCpp).

     Raises: `HsSource.Error` as `unlit` does, but for a `#` line beside a
     program line under `Kept`. *)
  val unlitWith : hashes -> string * string -> string
end
