(* Full ANSI Common Lisp Chapter 2/23 programmable reader, span-preserving
   datum AST, numeric literal parser, `#` dispatch macros, `#n=`/`#n#` datum
   labels, and interactive completeness probe (docs/plans/language/lisp.md, M4).

   Area: Compiler and languages *)
signature CL_READER =
sig
  (* ---- Numeric and datum AST types ---- *)

  (* CLHS section 23.1.1 `*read-default-float-format*` float format selector. *)
  datatype float_format =
      ShortFloat
    | SingleFloat
    | DoubleFloat
    | LongFloat

  (* Common Lisp numeric literal preserving exactness and float precision. *)
  datatype num_lit =
      NumInt of IntInf.int
    | NumRat of IntInf.int * IntInf.int
    | NumSFloat of real
    | NumDFloat of real
    | NumComp of num_lit * num_lit

  (* Atomic Common Lisp datum. *)
  datatype atom =
      ANil
    | AT
    | ASym of ClSym.sym
    | AChar of int
    | ANum of num_lit

  (* Unspanned Common Lisp datum, including `#S`, `#A`, `#P`, `#B`/`#*`, and
     `#n=`/`#n#` graph nodes. *)
  datatype datum =
      DAtom of atom
    | DStr of string
    | DCons of datum * datum
    | DVec of datum vector
    | DBitVec of bool vector
    | DPath of string
    | DStruct of {typeName : ClSym.sym, slots : (ClSym.sym * datum) list}
    | DArray of {rank : int, dims : int list, elems : datum vector}
    | DLabelDef of int * datum
    | DLabelRef of int

  (* Spanned Common Lisp datum node paired with its `ClSource.span`. *)
  datatype spanned_node =
      SAtom of atom
    | SStr of string
    | SCons of spanned * spanned
    | SVec of spanned vector
    | SBitVec of bool vector
    | SPath of string
    | SStruct of {typeName : ClSym.sym, slots : (ClSym.sym * spanned) list}
    | SArray of {rank : int, dims : int list, elems : spanned vector}
    | SLabelDef of int * spanned
    | SLabelRef of int

  (* Datum node annotated with source span information. *)
  and spanned = Spanned of spanned_node * ClSource.span

  (* ---- Errors and reader configuration ---- *)

  (* Classification of reader failures (used by `isComplete` and diagnostics). *)
  datatype err_kind =
      ErrEof
    | ErrSyntax
    | ErrPackage
    | ErrReadEval

  (* Raised on any lexical, syntactic, package-visibility, or `#.` error. *)
  exception ReadError of {span : ClSource.span, kind : err_kind, message : string}

  (* Interactive multi-line completeness status for REPL input scanning. *)
  datatype completeness_status =
      Complete
    | Incomplete
    | Invalid of ClSource.span * string

  (* Mutable dynamic reader state for the Common Lisp reader.

     Mirrors ANSI `*package*`, `*readtable*`, `*read-base*`, `*read-suppress*`,
     `*read-eval*`, `*read-default-float-format*`, `*features*`, and the `#.`
     evaluation hook. *)
  type config = {
    pkgReg : ClPackage.registry,
    package : ClPackage.package ref,
    readtable : spanned ClReadtable.readtable ref,
    readBase : int ref,
    readSuppress : bool ref,
    readEval : bool ref,
    defaultFloatFormat : float_format ref,
    features : ClSym.sym list ref,
    evalHook : (spanned -> spanned) option ref
  }

  (* Imperative UTF-8 character/datum reader stream. *)
  type stream

  (* Direct buffer-backed character source descriptor for fast reading. *)
  datatype input_source =
    SrcBytes of {
      buf : Word8Vector.vector ref,
      pos : int ref,
      unread : int list ref,
      latin1 : bool,
      refill : unit -> bool,
      readSlow : unit -> int option,
      unreadSlow : int -> unit
    }
  | SrcCodeArray of {
      codes : int array,
      cursor : int ref,
      endIdx : int,
      unread : int list ref
    }
  | SrcCallbacks of {
      readChar : unit -> int option,
      unreadChar : int -> unit,
      peekChar : unit -> int option
    }

  (* ---- Canonical backquote marker symbols ---- *)

  (* Canonical marker symbol emitted for backquote syntax. *)
  val quasiquoteSym : ClSym.sym

  (* Canonical marker symbol emitted for unquote `,x`. *)
  val unquoteSym : ClSym.sym

  (* Canonical marker symbol emitted for splicing unquote `,@x`. *)
  val unquoteSplicingSym : ClSym.sym

  (* Canonical marker symbol emitted for destructive splicing `,.x`. *)
  val unquoteNsplicingSym : ClSym.sym

  (* ---- Configuration and stream construction ---- *)

  (* `defaultConfig reg` creates a fresh ANSI reader config over `reg`.

     Initializes `*package* = CL-USER`, `*read-base* = 10`,
     `*read-eval* = true`, and `*read-default-float-format* = SingleFloat`. *)
  val defaultConfig : ClPackage.registry -> config

  (* `openString (cfg, file, src)` opens a reader stream over UTF-8 string
     `src` with source file name `file`. *)
  val openString : config * string * string -> stream

  (* `openInStream (cfg, file, ins)` opens a reader stream over `ins`. *)
  val openInStream : config * string * TextIO.instream -> stream

  (* `openInputSource (cfg, file, src, trackSpans)` opens a reader stream backed
     by `src`, optionally skipping span tracking when `trackSpans` is `false`. *)
  val openInputSource : config * string * input_source * bool -> stream

  (* `streamPos strm` returns the current 1-based line, 1-based column, and
     0-based byte offset of `strm`. *)
  val streamPos : stream -> {line : int, col : int, offset : int}

  (* ---- ANSI reader entry points ---- *)

  (* `read strm` reads the next spanned datum from `strm`, consuming trailing
     terminating whitespace, or returns `NONE` at end of input.

     Raises: `ReadError` on premature EOF, syntax, package, or `#.` errors. *)
  val read : stream -> spanned option

  (* `readPreservingWhitespace strm` reads the next spanned datum without
     consuming terminating whitespace, returning `NONE` at end of input.

     Raises: `ReadError` on premature EOF, syntax, package, or `#.` errors. *)
  val readPreservingWhitespace : stream -> spanned option

  (* `readDelimitedList (strm, delimCp, recursiveP)` reads forms up to closing
     code point `delimCp`, sharing `#n=`/`#n#` labels when `recursiveP` is `true`.

     Raises: `ReadError` on premature EOF or syntax errors. *)
  val readDelimitedList : stream * int * bool -> spanned list

  (* `readFromString (cfg, src)` reads one datum from `src`, returning
     `(datumOpt, nextByteOffset)`.

     Raises: `ReadError` on syntax, package, or `#.` errors. *)
  val readFromString : config * string -> spanned option * int

  (* `readFromStringRange (cfg, src, startByte, endByteOpt, preserveWs)` reads
     one datum from the slice `[startByte, endByteOpt)` of `src`.

     Raises: `ReadError` on invalid slice bounds or reader errors. *)
  val readFromStringRange : config * string * int * int option * bool -> spanned option * int

  (* `readAll (cfg, file, src)` reads every top-level spanned datum in `src`.

     Raises: `ReadError` on any reader error. *)
  val readAll : config * string * string -> spanned list

  (* `readAllPlain (cfg, file, src)` reads every top-level unspanned `datum`
     in `src`.

     Raises: `ReadError` on any reader error. *)
  val readAllPlain : config * string * string -> datum list

  (* ---- Interactive REPL completeness and datum utilities ---- *)

  (* `isComplete (cfg, src)` returns `true` iff `src` contains no unterminated
     lists, strings, comments, escapes, or prefix reader macros. *)
  val isComplete : config * string -> bool

  (* `completeness (cfg, src)` classifies `src` as `Complete`, `Incomplete`, or
     `Invalid (span, msg)` for interactive REPL scanning. *)
  val completeness : config * string -> completeness_status

  (* `spanOf sp` returns the `ClSource.span` attached to `sp`. *)
  val spanOf : spanned -> ClSource.span

  (* `nodeOf sp` returns the underlying `spanned_node` of `sp`. *)
  val nodeOf : spanned -> spanned_node

  (* `toPlain sp` strips all source spans from `sp` recursively. *)
  val toPlain : spanned -> datum

  (* `fromPlain d` wraps `d` with `ClSource.noSpan` at every node. *)
  val fromPlain : datum -> spanned

  (* `numLitEq (a, b)` tests structural equality of numeric literals,
     distinguishing `+0.0` from `-0.0` and float precisions. *)
  val numLitEq : num_lit * num_lit -> bool

  (* `equal (a, b)` tests structural equality of two unspanned datums. *)
  val equal : datum * datum -> bool

  (* `formatError err` formats a `ReadError` payload as a human-readable
     diagnostic string. *)
  val formatError : {span : ClSource.span, kind : err_kind, message : string} -> string

  (* `setOpaqueSeqHook f` installs a runtime hook that unpacks an opaque marker
     symbol produced by `#.` into its sequence elements for `#nA`. *)
  val setOpaqueSeqHook : (ClSym.sym -> spanned list option) -> unit

  (* `setOpaqueStrHook f` installs a runtime hook that extracts a UTF-8 string
     from an opaque marker symbol produced by `#.` for `#P` and `#S`. *)
  val setOpaqueStrHook : (ClSym.sym -> string option) -> unit
end
