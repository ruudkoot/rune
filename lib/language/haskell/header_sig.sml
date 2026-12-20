(* The header of a module of Haskell (the haskell2010 roadmap's D6): the
   pragmas, comments and white space before its first token, which 12.3
   calls the file-header pragmas' place ("A file-header pragma must precede
   the module keyword in a source file"). It is read before the lexer, whose
   options a module's language sets, from the program text, a literate
   file's once unlit; its words keep their offsets in that text, which a
   literate file's unlit text keeps too, so that a diagnostic of a name is
   said where the name is written.

   A pragma's keyword is read in any case, as GHC reads it; the names it
   writes are case-sensitive, separated by commas. Of OPTIONS_GHC and
   OPTIONS, a flag `-XNAME` is the name `NAME` and `-cpp` is `CPP`, as GHC
   reads them, and any other flag is one rhc does not read. A pragma after
   the first token is not the header's.

   Area: Compiler and languages *)
signature HS_HEADER =
sig
  (* A word a pragma writes, and its offset in the text. *)
  type name = {name : string, at : int}

  (* What the header says of the module's language.

     It is a name of a LANGUAGE pragma, or of a flag of OPTIONS_GHC or
     OPTIONS that names one; or a flag of those that rhc does not read. *)
  datatype item =
      Name of name
    | Flag of name

  (* `items text` is what the pragmas of the header of the program text
     `text` say, in the order of the text. *)
  val items : string -> item list

  (* `languages text` is the names of `items text`. *)
  val languages : string -> name list

  (* `texts text` is the header's LANGUAGE, OPTIONS_GHC and OPTIONS
     pragmas of the program text `text`, each as written, in order.

     They are what the printers print before the module (D6). *)
  val texts : string -> string list

  (* `isLanguage text` is whether the text of a pragma, `{-#` to `#-}`, is
     a LANGUAGE pragma's: one after the header, which rhc does not read. *)
  val isLanguage : string -> bool
end
