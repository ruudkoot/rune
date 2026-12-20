(* Traditional C preprocessing of the text of another language: the
   directives of a C preprocessor run over lines, as `cpp -traditional`
   runs them, with what the language's lines hold read by the language.

   Area: Compiler and languages *)
signature CPP =
sig
  (* A place in a source: its file, one-based line and one-based column. *)
  type location = {file : string, line : int, column : int}
  (* A piece of a line as its language reads it: code, in which macros are
     expanded, or text that passes as it stands, such as a string or a
     comment. *)
  datatype piece = Code of string | Text of string
  (* What the preprocessor is told of a language: how a line is cut, and
     what a name is.

     `pieces line` cuts a line into pieces, carrying from line to line what
     a line leaves open (a comment, a string); `start` and `continues` say
     which characters begin a name and which go on with it, in code. *)
  type reader = {pieces : string -> piece list, start : char -> bool, continues : char -> bool}
  (* An include resolver, from what an `#include` names to a source.

     It is given the file that includes, the name it gives, and whether in
     angle brackets, and returns the source's identity and text, or `NONE`
     where there is none or it may not be read. *)
  type resolver = {from : string, name : string, system : bool} -> {file : string, text : string} option
  (* A preprocessing error at its place: a malformed directive, an
     unterminated conditional or argument list, an include not resolved, an
     `#error`, a limit passed. *)
  exception Error of location * string

  (* `cReader ()` reads lines of C: strings and character literals are
     text, the rest code, names C's identifiers. It is the reader of a
     condition's expression. *)
  val cReader : unit -> reader

  (* `run {source, predefined, reader, resolve, call, width, maxDepth,
     maxExpansions}` preprocesses `source`, every line of its text where
     it stood.

     A directive line and a line a conditional skips become empty lines,
     and a macro invocation over several lines is written on its first and
     leaves the others empty, so that the text has the source's lines but
     where an `#include` inserts a file's.

     A directive is a line whose first character is `#`: `#if`, `#ifdef`,
     `#ifndef`, `#elif`, `#else` and `#endif`; `#define` and `#undef` of
     an object-like or function-like macro (`...` among the parameters
     names `__VA_ARGS__`); `#include`; `#line` and `# N "FILE"`, which say
     where the following lines come from; `#error`, `#warning` and
     `#pragma`, which is dropped. A line `#` and nothing else is empty; a
     line `#` and a word that is no directive passes as it stands, as an
     assembler's would. A directive line ending in a backslash goes on on
     the next, and its C comments are dropped, also over lines. Macros are
     expanded in code as traditional C preprocessors expand them: a body
     and an argument are text, substituted as they stand and read again
     with the text after them, a macro not expanded within its own
     expansion; `__LINE__` and `__FILE__` are the line and the file.

     A condition is C's integer expression over `width` bits (`CConst`),
     after `defined NAME` and `defined (NAME)` and the macros: a name no
     macro has is 0, and a name no macro has applied to arguments is what
     `call (name, arguments)` gives, an error where it gives `NONE`.
     `predefined` are the macros defined first, each a `#define`'s text,
     the name (with its parameters) and the body. `reader ()` reads each
     file, and each body read again, from its start. An `#include "F"` or
     `#include <F>` reads what `resolve` gives, at most `maxDepth` deep.
     The result's `lines` gives each line's place in the source, `warnings`
     the `#warning`s, `macros` the names defined at the end.

     Raises: `Error` for a malformed directive or macro, an unterminated
     conditional or argument list, an include `resolve` does not give, an
     active `#error`, or more than `maxExpansions` expansions. *)
  val run : {source : {file : string, text : string}, predefined : (string * string) list,
             reader : unit -> reader, resolve : resolver, call : string * string list -> int option,
             width : int, maxDepth : int, maxExpansions : int} ->
            {text : string, lines : location vector, warnings : (location * string) list, macros : string list}

  (* `confined root` resolves a quoted name beside the file that includes
     it, and only within the directory `root`.

     Symbolic links are followed: an absolute name, a name in angle
     brackets, a file outside `root` and a file that is not there give
     `NONE`. *)
  val confined : string -> resolver
end
