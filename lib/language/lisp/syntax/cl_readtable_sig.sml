(* Programmable ANSI Common Lisp Chapter 2/23 readtables, syntactic traits,
   `readtable-case` modes, and macro/dispatch-macro tables
   (docs/plans/language/lisp.md, M4).

   Models standard and user-extensible readtables parameterized over the
   target datum representation `'d` so user macro callbacks interoperate with
   `ClReader` streams without circular dependencies.

   Area: Compiler and languages *)
signature CL_READTABLE =
sig
  (* ---- Types and exceptions ---- *)

  (* ANSI CLHS section 2.1.4 character syntax types. *)
  datatype syntax_trait =
      Constituent
    | Whitespace
    | SingleEscape
    | MultipleEscape
    | TerminatingMacro
    | NonTerminatingMacro

  (* ANSI CLHS section 23.1.2 `readtable-case` case-conversion modes. *)
  datatype readtable_case =
      Upcase
    | Downcase
    | Preserve
    | Invert

  (* Result of invoking a reader macro or dispatch macro function. *)
  datatype 'd macro_result =
      MacroNoValue    (* macro produced no object (e.g. comment or skipped `#+`) *)
    | MacroValue of 'd  (* macro produced one datum *)

  (* Built-in standard ANSI reader macro dispatch tags. *)
  datatype std_macro =
      StdLParen
    | StdRParen
    | StdQuote
    | StdSemicolon
    | StdString
    | StdBackquote
    | StdComma
    | StdDispatch

  (* Built-in standard ANSI `#` dispatching macro tags. *)
  datatype std_dispatch =
      DispSharpQuote
    | DispLParen
    | DispStar
    | DispColon
    | DispDot
    | DispRadix of int
    | DispComplex
    | DispArray
    | DispStruct
    | DispPathname
    | DispLabelDef
    | DispLabelRef
    | DispFeature of bool
    | DispBlockComment
    | DispChar
    | DispUnknown

  (* Reader stream callback interface passed to programmable macro functions. *)
  type 'd stream_ops = {
    peekChar : unit -> int option,
    readChar : unit -> int option,
    unreadChar : int -> unit,
    read : unit -> 'd,
    readPreservingWhitespace : unit -> 'd,
    readDelimitedList : int * bool -> 'd list,
    readSuppress : unit -> bool,
    span : unit -> ClSource.span
  }

  (* Macro character handler: either a standard built-in tag or user callback. *)
  datatype 'd macro_handler =
      BuiltinMacro of std_macro
    | UserMacro of ('d stream_ops * int -> 'd macro_result)

  (* Dispatch macro handler: either a standard built-in tag or user callback. *)
  datatype 'd dispatch_handler =
      BuiltinDispatch of std_dispatch
    | UserDispatch of ('d stream_ops * int * IntInf.int option -> 'd macro_result)

  (* Mutable ANSI Common Lisp readtable parameterized over datum type `'d`. *)
  type 'd readtable

  (* Raised on invalid readtable operations (e.g. non-dispatch character or
     digit subcharacter). *)
  exception ReadtableError of string

  (* ---- Standard readtable and copying ---- *)

  (* `standardReadtable ()` constructs a fresh readtable initialized with ANSI
     standard syntax (`:upcase`, `(`, `)`, `'`, `;`, `"`, backquote, `,`, `#`). *)
  val standardReadtable : unit -> 'd readtable

  (* `copyReadtable rtOpt` returns a fresh copy of `rtOpt` (or of the standard
     readtable when `rtOpt` is `NONE`). *)
  val copyReadtable : 'd readtable option -> 'd readtable

  (* `copyReadtableInto (fromOpt, toRt)` copies `fromOpt` (or the standard
     readtable when `NONE`) destructively into `toRt` and returns `toRt`. *)
  val copyReadtableInto : 'd readtable option * 'd readtable -> 'd readtable

  (* `isStandard rt` returns `true` iff `rt` has unmodified standard readtable
     traits, macros, and `:upcase` case sensitivity. *)
  val isStandard : 'd readtable -> bool

  (* ---- Readtable case ---- *)

  (* `readtableCase rt` returns the current `readtable-case` mode of `rt`. *)
  val readtableCase : 'd readtable -> readtable_case

  (* `setReadtableCase (rt, mode)` sets the `readtable-case` mode of `rt`. *)
  val setReadtableCase : 'd readtable * readtable_case -> unit

  (* `applyCase (mode, chars)` converts extended token `(cp, escaped)` pairs
     into a UTF-8 symbol/package name string according to `mode`. *)
  val applyCase : readtable_case * (int * bool) list -> string

  (* ---- Syntactic traits and macro character operations ---- *)

  (* `syntaxTrait (rt, cp)` returns the CLHS section 2.1.4 syntactic trait of code
     point `cp` in `rt`. *)
  val syntaxTrait : 'd readtable * int -> syntax_trait

  (* `isInvalidConstituent cp` returns `true` iff `cp` is an unescaped invalid
     constituent character (Backspace, Rubout, or non-whitespace C0 control). *)
  val isInvalidConstituent : int -> bool

  (* `isDispatchMacroChar (rt, cp)` returns `true` iff `cp` is configured as a
     dispatching macro character in `rt`. *)
  val isDispatchMacroChar : 'd readtable * int -> bool

  (* `getMacroCharacter (rt, cp)` returns `(handlerOpt, nonTerminatingP)` for
     `cp` in `rt`. *)
  val getMacroCharacter : 'd readtable * int -> 'd macro_handler option * bool

  (* `setMacroCharacter (rt, cp, handler, nonTerminatingP)` installs `handler`
     on `cp` in `rt` as a terminating or non-terminating macro character. *)
  val setMacroCharacter : 'd readtable * int * 'd macro_handler * bool -> unit

  (* `clearMacroCharacter (rt, cp)` resets `cp` in `rt` to a plain
     `Constituent` without a macro handler. *)
  val clearMacroCharacter : 'd readtable * int -> unit

  (* `makeDispatchMacroCharacter (rt, cp, nonTerminatingP)` registers `cp` as a
     dispatching macro character with an empty subcharacter table. *)
  val makeDispatchMacroCharacter : 'd readtable * int * bool -> unit

  (* `getDispatchMacroCharacter (rt, dispCp, subCp)` returns the dispatch
     handler for `(dispCp, subCp)` in `rt` (case-folding `subCp` to upper).

     Raises: `ReadtableError` if `dispCp` is not a dispatch macro character or
     `subCp` is an ASCII decimal digit. *)
  val getDispatchMacroCharacter : 'd readtable * int * int -> 'd dispatch_handler option

  (* `setDispatchMacroCharacter (rt, dispCp, subCp, handlerOpt)` installs or
     clears the dispatch handler for `(dispCp, subCp)` in `rt`.

     Raises: `ReadtableError` if `dispCp` is not a dispatch macro character or
     `subCp` is an ASCII decimal digit. *)
  val setDispatchMacroCharacter : 'd readtable * int * int * 'd dispatch_handler option -> unit

  (* `setSyntaxFromChar (toRt, toCp, fromRt, fromCp)` copies the syntactic trait,
     macro handler, and dispatch table (if any) of `fromCp` in `fromRt` onto
     `toCp` in `toRt`. *)
  val setSyntaxFromChar : 'd readtable * int * 'd readtable * int -> unit
end
