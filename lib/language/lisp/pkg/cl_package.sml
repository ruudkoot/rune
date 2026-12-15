(* Full ANSI Common Lisp Chapter 11 packages, conflict detection/resolution,
   `DEFPACKAGE`, package iterators, and opt-in Package-Local Nicknames.

   Implements: CL_PACKAGE *)
structure ClPackage :> CL_PACKAGE =
struct
  datatype status =
      Internal
    | External
    | Inherited

  datatype symbol_type =
      IterInternal
    | IterExternal
    | IterInherited

  datatype conflict_kind =
      ImportConflict
    | ExportConflict
    | ExportInaccessible
    | UsePackageConflict
    | UninternConflict
    | DeleteUsedConflict

  datatype package = Pkg of {
    id : int,
    name : string option ref,
    nicknames : string list ref,
    doc : string option ref,
    internal : ClSym.sym StringMap.map ref,
    external : ClSym.sym StringMap.map ref,
    shadowing : ClSym.sym list ref,
    useList : package list ref,
    usedByList : package list ref,
    pln : package StringMap.map ref
  }

  type conflict = {
    kind : conflict_kind,
    targetPkg : package,
    symName : string,
    existing : ClSym.sym option,
    incoming : ClSym.sym list,
    message : string
  }

  datatype resolution =
      KeepExisting
    | UseIncoming of ClSym.sym
    | UninternExisting
    | ShadowSymbol of ClSym.sym
    | ContinueAction
    | AbortConflict

  type resolver = conflict -> resolution

  type defpackage_spec = {
    name : string,
    nicknames : string list,
    documentation : string option,
    size : int option,
    shadows : string list,
    shadowingImportFrom : (string * string list) list,
    use : string list option,
    importFrom : (string * string list) list,
    interns : string list,
    exports : string list,
    localNicknames : (string * string) list
  }

  type registry = {
    nextId : int ref,
    gentempCounter : IntInf.int ref,
    plnEnabled : bool ref,
    byName : package StringMap.map ref,
    allPkgs : package list ref,
    clPkg : package,
    clUserPkg : package,
    keywordPkg : package
  }

  exception PackageError of {pkgName : string option, message : string}

  val allClSymbolNames : string list = [
    "&ALLOW-OTHER-KEYS", "&AUX", "&BODY", "&ENVIRONMENT", "&KEY", "&OPTIONAL", "&REST", "&WHOLE",
    "*", "**", "***", "*BREAK-ON-SIGNALS*", "*COMPILE-FILE-PATHNAME*", "*COMPILE-FILE-TRUENAME*",
    "*COMPILE-PRINT*", "*COMPILE-VERBOSE*", "*DEBUG-IO*", "*DEBUGGER-HOOK*",
    "*DEFAULT-PATHNAME-DEFAULTS*", "*ERROR-OUTPUT*", "*FEATURES*", "*GENSYM-COUNTER*",
    "*LOAD-PATHNAME*", "*LOAD-PRINT*", "*LOAD-TRUENAME*", "*LOAD-VERBOSE*", "*MACROEXPAND-HOOK*",
    "*MODULES*", "*PACKAGE*", "*PRINT-ARRAY*", "*PRINT-BASE*", "*PRINT-CASE*", "*PRINT-CIRCLE*",
    "*PRINT-ESCAPE*", "*PRINT-GENSYM*", "*PRINT-LENGTH*", "*PRINT-LEVEL*", "*PRINT-LINES*",
    "*PRINT-MISER-WIDTH*", "*PRINT-PPRINT-DISPATCH*", "*PRINT-PRETTY*", "*PRINT-RADIX*",
    "*PRINT-READABLY*", "*PRINT-RIGHT-MARGIN*", "*QUERY-IO*", "*RANDOM-STATE*", "*READ-BASE*",
    "*READ-DEFAULT-FLOAT-FORMAT*", "*READ-EVAL*", "*READ-SUPPRESS*", "*READTABLE*",
    "*STANDARD-INPUT*", "*STANDARD-OUTPUT*", "*TERMINAL-IO*", "*TRACE-OUTPUT*", "+", "++", "+++",
    "-", "/", "//", "///", "/=", "1+", "1-", "<", "<=", "=", ">", ">=", "ABORT", "ABS", "ACONS",
    "ACOS", "ACOSH", "ADD-METHOD", "ADJOIN", "ADJUST-ARRAY", "ADJUSTABLE-ARRAY-P",
    "ALLOCATE-INSTANCE", "ALPHA-CHAR-P", "ALPHANUMERICP", "AND", "APPEND", "APPLY", "APROPOS",
    "APROPOS-LIST", "AREF", "ARITHMETIC-ERROR", "ARITHMETIC-ERROR-OPERANDS",
    "ARITHMETIC-ERROR-OPERATION", "ARRAY", "ARRAY-DIMENSION", "ARRAY-DIMENSION-LIMIT",
    "ARRAY-DIMENSIONS", "ARRAY-DISPLACEMENT", "ARRAY-ELEMENT-TYPE", "ARRAY-HAS-FILL-POINTER-P",
    "ARRAY-IN-BOUNDS-P", "ARRAY-RANK", "ARRAY-RANK-LIMIT", "ARRAY-ROW-MAJOR-INDEX",
    "ARRAY-TOTAL-SIZE", "ARRAY-TOTAL-SIZE-LIMIT", "ARRAYP", "ASH", "ASIN", "ASINH", "ASSERT",
    "ASSOC", "ASSOC-IF", "ASSOC-IF-NOT", "ATAN", "ATANH", "ATOM", "BASE-CHAR", "BASE-STRING",
    "BIGNUM", "BIT", "BIT-AND", "BIT-ANDC1", "BIT-ANDC2", "BIT-EQV", "BIT-IOR", "BIT-NAND",
    "BIT-NOR", "BIT-NOT", "BIT-ORC1", "BIT-ORC2", "BIT-VECTOR", "BIT-VECTOR-P", "BIT-XOR",
    "BLOCK", "BOOLE", "BOOLE-1", "BOOLE-2", "BOOLE-AND", "BOOLE-ANDC1", "BOOLE-ANDC2",
    "BOOLE-C1", "BOOLE-C2", "BOOLE-CLR", "BOOLE-EQV", "BOOLE-IOR", "BOOLE-NAND", "BOOLE-NOR",
    "BOOLE-ORC1", "BOOLE-ORC2", "BOOLE-SET", "BOOLE-XOR", "BOOLEAN", "BOTH-CASE-P", "BOUNDP",
    "BREAK", "BROADCAST-STREAM", "BROADCAST-STREAM-STREAMS", "BUILT-IN-CLASS", "BUTLAST", "BYTE",
    "BYTE-POSITION", "BYTE-SIZE", "CAAAAR", "CAAADR", "CAAAR", "CAADAR", "CAADDR", "CAADR",
    "CAAR", "CADAAR", "CADADR", "CADAR", "CADDAR", "CADDDR", "CADDR", "CADR",
    "CALL-ARGUMENTS-LIMIT", "CALL-METHOD", "CALL-NEXT-METHOD", "CAR", "CASE", "CATCH", "CCASE",
    "CDAAAR", "CDAADR", "CDAAR", "CDADAR", "CDADDR", "CDADR", "CDAR", "CDDAAR", "CDDADR",
    "CDDAR", "CDDDAR", "CDDDDR", "CDDDR", "CDDR", "CDR", "CEILING", "CELL-ERROR",
    "CELL-ERROR-NAME", "CERROR", "CHANGE-CLASS", "CHAR", "CHAR-CODE", "CHAR-CODE-LIMIT",
    "CHAR-DOWNCASE", "CHAR-EQUAL", "CHAR-GREATERP", "CHAR-INT", "CHAR-LESSP", "CHAR-NAME",
    "CHAR-NOT-EQUAL", "CHAR-NOT-GREATERP", "CHAR-NOT-LESSP", "CHAR-UPCASE", "CHAR/=", "CHAR<",
    "CHAR<=", "CHAR=", "CHAR>", "CHAR>=", "CHARACTER", "CHARACTERP", "CHECK-TYPE", "CIS",
    "CLASS", "CLASS-NAME", "CLASS-OF", "CLEAR-INPUT", "CLEAR-OUTPUT", "CLOSE", "CLRHASH",
    "CODE-CHAR", "COERCE", "COMPILATION-SPEED", "COMPILE", "COMPILE-FILE",
    "COMPILE-FILE-PATHNAME", "COMPILED-FUNCTION", "COMPILED-FUNCTION-P", "COMPILER-MACRO",
    "COMPILER-MACRO-FUNCTION", "COMPLEMENT", "COMPLEX", "COMPLEXP", "COMPUTE-APPLICABLE-METHODS",
    "COMPUTE-RESTARTS", "CONCATENATE", "CONCATENATED-STREAM", "CONCATENATED-STREAM-STREAMS",
    "COND", "CONDITION", "CONJUGATE", "CONS", "CONSP", "CONSTANTLY", "CONSTANTP", "CONTINUE",
    "CONTROL-ERROR", "COPY-ALIST", "COPY-LIST", "COPY-PPRINT-DISPATCH", "COPY-READTABLE",
    "COPY-SEQ", "COPY-STRUCTURE", "COPY-SYMBOL", "COPY-TREE", "COS", "COSH", "COUNT", "COUNT-IF",
    "COUNT-IF-NOT", "CTYPECASE", "DEBUG", "DECF", "DECLAIM", "DECLARATION", "DECLARE",
    "DECODE-FLOAT", "DECODE-UNIVERSAL-TIME", "DEFCLASS", "DEFCONSTANT", "DEFGENERIC",
    "DEFINE-COMPILER-MACRO", "DEFINE-CONDITION", "DEFINE-METHOD-COMBINATION",
    "DEFINE-MODIFY-MACRO", "DEFINE-SETF-EXPANDER", "DEFINE-SYMBOL-MACRO", "DEFMACRO",
    "DEFMETHOD", "DEFPACKAGE", "DEFPARAMETER", "DEFSETF", "DEFSTRUCT", "DEFTYPE", "DEFUN",
    "DEFVAR", "DELETE", "DELETE-DUPLICATES", "DELETE-FILE", "DELETE-IF", "DELETE-IF-NOT",
    "DELETE-PACKAGE", "DENOMINATOR", "DEPOSIT-FIELD", "DESCRIBE", "DESCRIBE-OBJECT",
    "DESTRUCTURING-BIND", "DIGIT-CHAR", "DIGIT-CHAR-P", "DIRECTORY", "DIRECTORY-NAMESTRING",
    "DISASSEMBLE", "DIVISION-BY-ZERO", "DO", "DO*", "DO-ALL-SYMBOLS", "DO-EXTERNAL-SYMBOLS",
    "DO-SYMBOLS", "DOCUMENTATION", "DOLIST", "DOTIMES", "DOUBLE-FLOAT", "DOUBLE-FLOAT-EPSILON",
    "DOUBLE-FLOAT-NEGATIVE-EPSILON", "DPB", "DRIBBLE", "DYNAMIC-EXTENT", "ECASE", "ECHO-STREAM",
    "ECHO-STREAM-INPUT-STREAM", "ECHO-STREAM-OUTPUT-STREAM", "ED", "EIGHTH", "ELT",
    "ENCODE-UNIVERSAL-TIME", "END-OF-FILE", "ENDP", "ENOUGH-NAMESTRING",
    "ENSURE-DIRECTORIES-EXIST", "ENSURE-GENERIC-FUNCTION", "EQ", "EQL", "EQUAL", "EQUALP",
    "ERROR", "ETYPECASE", "EVAL", "EVAL-WHEN", "EVENP", "EVERY", "EXP", "EXPORT", "EXPT",
    "EXTENDED-CHAR", "FBOUNDP", "FCEILING", "FDEFINITION", "FFLOOR", "FIFTH", "FILE-AUTHOR",
    "FILE-ERROR", "FILE-ERROR-PATHNAME", "FILE-LENGTH", "FILE-NAMESTRING", "FILE-POSITION",
    "FILE-STREAM", "FILE-STRING-LENGTH", "FILE-WRITE-DATE", "FILL", "FILL-POINTER", "FIND",
    "FIND-ALL-SYMBOLS", "FIND-CLASS", "FIND-IF", "FIND-IF-NOT", "FIND-METHOD", "FIND-PACKAGE",
    "FIND-RESTART", "FIND-SYMBOL", "FINISH-OUTPUT", "FIRST", "FIXNUM", "FLET", "FLOAT",
    "FLOAT-DIGITS", "FLOAT-PRECISION", "FLOAT-RADIX", "FLOAT-SIGN", "FLOATING-POINT-INEXACT",
    "FLOATING-POINT-INVALID-OPERATION", "FLOATING-POINT-OVERFLOW", "FLOATING-POINT-UNDERFLOW",
    "FLOATP", "FLOOR", "FMAKUNBOUND", "FORCE-OUTPUT", "FORMAT", "FORMATTER", "FOURTH",
    "FRESH-LINE", "FROUND", "FTRUNCATE", "FTYPE", "FUNCALL", "FUNCTION", "FUNCTION-KEYWORDS",
    "FUNCTION-LAMBDA-EXPRESSION", "FUNCTIONP", "GCD", "GENERIC-FUNCTION", "GENSYM", "GENTEMP",
    "GET", "GET-DECODED-TIME", "GET-DISPATCH-MACRO-CHARACTER", "GET-INTERNAL-REAL-TIME",
    "GET-INTERNAL-RUN-TIME", "GET-MACRO-CHARACTER", "GET-OUTPUT-STREAM-STRING", "GET-PROPERTIES",
    "GET-SETF-EXPANSION", "GET-UNIVERSAL-TIME", "GETF", "GETHASH", "GO", "GRAPHIC-CHAR-P",
    "HANDLER-BIND", "HANDLER-CASE", "HASH-TABLE", "HASH-TABLE-COUNT", "HASH-TABLE-P",
    "HASH-TABLE-REHASH-SIZE", "HASH-TABLE-REHASH-THRESHOLD", "HASH-TABLE-SIZE",
    "HASH-TABLE-TEST", "HOST-NAMESTRING", "IDENTITY", "IF", "IGNORABLE", "IGNORE",
    "IGNORE-ERRORS", "IMAGPART", "IMPORT", "IN-PACKAGE", "INCF", "INITIALIZE-INSTANCE", "INLINE",
    "INPUT-STREAM-P", "INSPECT", "INTEGER", "INTEGER-DECODE-FLOAT", "INTEGER-LENGTH", "INTEGERP",
    "INTERACTIVE-STREAM-P", "INTERN", "INTERNAL-TIME-UNITS-PER-SECOND", "INTERSECTION",
    "INVALID-METHOD-ERROR", "INVOKE-DEBUGGER", "INVOKE-RESTART", "INVOKE-RESTART-INTERACTIVELY",
    "ISQRT", "KEYWORD", "KEYWORDP", "LABELS", "LAMBDA", "LAMBDA-LIST-KEYWORDS",
    "LAMBDA-PARAMETERS-LIMIT", "LAST", "LCM", "LDB", "LDB-TEST", "LDIFF",
    "LEAST-NEGATIVE-DOUBLE-FLOAT", "LEAST-NEGATIVE-LONG-FLOAT",
    "LEAST-NEGATIVE-NORMALIZED-DOUBLE-FLOAT", "LEAST-NEGATIVE-NORMALIZED-LONG-FLOAT",
    "LEAST-NEGATIVE-NORMALIZED-SHORT-FLOAT", "LEAST-NEGATIVE-NORMALIZED-SINGLE-FLOAT",
    "LEAST-NEGATIVE-SHORT-FLOAT", "LEAST-NEGATIVE-SINGLE-FLOAT", "LEAST-POSITIVE-DOUBLE-FLOAT",
    "LEAST-POSITIVE-LONG-FLOAT", "LEAST-POSITIVE-NORMALIZED-DOUBLE-FLOAT",
    "LEAST-POSITIVE-NORMALIZED-LONG-FLOAT", "LEAST-POSITIVE-NORMALIZED-SHORT-FLOAT",
    "LEAST-POSITIVE-NORMALIZED-SINGLE-FLOAT", "LEAST-POSITIVE-SHORT-FLOAT",
    "LEAST-POSITIVE-SINGLE-FLOAT", "LENGTH", "LET", "LET*", "LISP-IMPLEMENTATION-TYPE",
    "LISP-IMPLEMENTATION-VERSION", "LIST", "LIST*", "LIST-ALL-PACKAGES", "LIST-LENGTH", "LISTEN",
    "LISTP", "LOAD", "LOAD-LOGICAL-PATHNAME-TRANSLATIONS", "LOAD-TIME-VALUE", "LOCALLY", "LOG",
    "LOGAND", "LOGANDC1", "LOGANDC2", "LOGBITP", "LOGCOUNT", "LOGEQV", "LOGICAL-PATHNAME",
    "LOGICAL-PATHNAME-TRANSLATIONS", "LOGIOR", "LOGNAND", "LOGNOR", "LOGNOT", "LOGORC1",
    "LOGORC2", "LOGTEST", "LOGXOR", "LONG-FLOAT", "LONG-FLOAT-EPSILON",
    "LONG-FLOAT-NEGATIVE-EPSILON", "LONG-SITE-NAME", "LOOP", "LOOP-FINISH", "LOWER-CASE-P",
    "MACHINE-INSTANCE", "MACHINE-TYPE", "MACHINE-VERSION", "MACRO-FUNCTION", "MACROEXPAND",
    "MACROEXPAND-1", "MACROLET", "MAKE-ARRAY", "MAKE-BROADCAST-STREAM",
    "MAKE-CONCATENATED-STREAM", "MAKE-CONDITION", "MAKE-DISPATCH-MACRO-CHARACTER",
    "MAKE-ECHO-STREAM", "MAKE-HASH-TABLE", "MAKE-INSTANCE", "MAKE-INSTANCES-OBSOLETE",
    "MAKE-LIST", "MAKE-LOAD-FORM", "MAKE-LOAD-FORM-SAVING-SLOTS", "MAKE-METHOD", "MAKE-PACKAGE",
    "MAKE-PATHNAME", "MAKE-RANDOM-STATE", "MAKE-SEQUENCE", "MAKE-STRING",
    "MAKE-STRING-INPUT-STREAM", "MAKE-STRING-OUTPUT-STREAM", "MAKE-SYMBOL",
    "MAKE-SYNONYM-STREAM", "MAKE-TWO-WAY-STREAM", "MAKUNBOUND", "MAP", "MAP-INTO", "MAPC",
    "MAPCAN", "MAPCAR", "MAPCON", "MAPHASH", "MAPL", "MAPLIST", "MASK-FIELD", "MAX", "MEMBER",
    "MEMBER-IF", "MEMBER-IF-NOT", "MERGE", "MERGE-PATHNAMES", "METHOD", "METHOD-COMBINATION",
    "METHOD-COMBINATION-ERROR", "METHOD-QUALIFIERS", "MIN", "MINUSP", "MISMATCH", "MOD",
    "MOST-NEGATIVE-DOUBLE-FLOAT", "MOST-NEGATIVE-FIXNUM", "MOST-NEGATIVE-LONG-FLOAT",
    "MOST-NEGATIVE-SHORT-FLOAT", "MOST-NEGATIVE-SINGLE-FLOAT", "MOST-POSITIVE-DOUBLE-FLOAT",
    "MOST-POSITIVE-FIXNUM", "MOST-POSITIVE-LONG-FLOAT", "MOST-POSITIVE-SHORT-FLOAT",
    "MOST-POSITIVE-SINGLE-FLOAT", "MUFFLE-WARNING", "MULTIPLE-VALUE-BIND", "MULTIPLE-VALUE-CALL",
    "MULTIPLE-VALUE-LIST", "MULTIPLE-VALUE-PROG1", "MULTIPLE-VALUE-SETQ",
    "MULTIPLE-VALUES-LIMIT", "NAME-CHAR", "NAMESTRING", "NBUTLAST", "NCONC", "NEXT-METHOD-P",
    "NIL", "NINTERSECTION", "NINTH", "NO-APPLICABLE-METHOD", "NO-NEXT-METHOD", "NOT", "NOTANY",
    "NOTEVERY", "NOTINLINE", "NRECONC", "NREVERSE", "NSET-DIFFERENCE", "NSET-EXCLUSIVE-OR",
    "NSTRING-CAPITALIZE", "NSTRING-DOWNCASE", "NSTRING-UPCASE", "NSUBLIS", "NSUBST", "NSUBST-IF",
    "NSUBST-IF-NOT", "NSUBSTITUTE", "NSUBSTITUTE-IF", "NSUBSTITUTE-IF-NOT", "NTH", "NTH-VALUE",
    "NTHCDR", "NULL", "NUMBER", "NUMBERP", "NUMERATOR", "NUNION", "ODDP", "OPEN",
    "OPEN-STREAM-P", "OPTIMIZE", "OR", "OTHERWISE", "OUTPUT-STREAM-P", "PACKAGE",
    "PACKAGE-ERROR", "PACKAGE-ERROR-PACKAGE", "PACKAGE-NAME", "PACKAGE-NICKNAMES",
    "PACKAGE-SHADOWING-SYMBOLS", "PACKAGE-USE-LIST", "PACKAGE-USED-BY-LIST", "PACKAGEP",
    "PAIRLIS", "PARSE-ERROR", "PARSE-INTEGER", "PARSE-NAMESTRING", "PATHNAME", "PATHNAME-DEVICE",
    "PATHNAME-DIRECTORY", "PATHNAME-HOST", "PATHNAME-MATCH-P", "PATHNAME-NAME", "PATHNAME-TYPE",
    "PATHNAME-VERSION", "PATHNAMEP", "PEEK-CHAR", "PHASE", "PI", "PLUSP", "POP", "POSITION",
    "POSITION-IF", "POSITION-IF-NOT", "PPRINT", "PPRINT-DISPATCH",
    "PPRINT-EXIT-IF-LIST-EXHAUSTED", "PPRINT-FILL", "PPRINT-INDENT", "PPRINT-LINEAR",
    "PPRINT-LOGICAL-BLOCK", "PPRINT-NEWLINE", "PPRINT-POP", "PPRINT-TAB", "PPRINT-TABULAR",
    "PRIN1", "PRIN1-TO-STRING", "PRINC", "PRINC-TO-STRING", "PRINT", "PRINT-NOT-READABLE",
    "PRINT-NOT-READABLE-OBJECT", "PRINT-OBJECT", "PRINT-UNREADABLE-OBJECT", "PROBE-FILE",
    "PROCLAIM", "PROG", "PROG*", "PROG1", "PROG2", "PROGN", "PROGRAM-ERROR", "PROGV", "PROVIDE",
    "PSETF", "PSETQ", "PUSH", "PUSHNEW", "QUOTE", "RANDOM", "RANDOM-STATE", "RANDOM-STATE-P",
    "RASSOC", "RASSOC-IF", "RASSOC-IF-NOT", "RATIO", "RATIONAL", "RATIONALIZE", "RATIONALP",
    "READ", "READ-BYTE", "READ-CHAR", "READ-CHAR-NO-HANG", "READ-DELIMITED-LIST",
    "READ-FROM-STRING", "READ-LINE", "READ-PRESERVING-WHITESPACE", "READ-SEQUENCE",
    "READER-ERROR", "READTABLE", "READTABLE-CASE", "READTABLEP", "REAL", "REALP", "REALPART",
    "REDUCE", "REINITIALIZE-INSTANCE", "REM", "REMF", "REMHASH", "REMOVE", "REMOVE-DUPLICATES",
    "REMOVE-IF", "REMOVE-IF-NOT", "REMOVE-METHOD", "REMPROP", "RENAME-FILE", "RENAME-PACKAGE",
    "REPLACE", "REQUIRE", "REST", "RESTART", "RESTART-BIND", "RESTART-CASE", "RESTART-NAME",
    "RETURN", "RETURN-FROM", "REVAPPEND", "REVERSE", "ROOM", "ROTATEF", "ROUND",
    "ROW-MAJOR-AREF", "RPLACA", "RPLACD", "SAFETY", "SATISFIES", "SBIT", "SCALE-FLOAT", "SCHAR",
    "SEARCH", "SECOND", "SEQUENCE", "SERIOUS-CONDITION", "SET", "SET-DIFFERENCE",
    "SET-DISPATCH-MACRO-CHARACTER", "SET-EXCLUSIVE-OR", "SET-MACRO-CHARACTER",
    "SET-PPRINT-DISPATCH", "SET-SYNTAX-FROM-CHAR", "SETF", "SETQ", "SEVENTH", "SHADOW",
    "SHADOWING-IMPORT", "SHARED-INITIALIZE", "SHIFTF", "SHORT-FLOAT", "SHORT-FLOAT-EPSILON",
    "SHORT-FLOAT-NEGATIVE-EPSILON", "SHORT-SITE-NAME", "SIGNAL", "SIGNED-BYTE", "SIGNUM",
    "SIMPLE-ARRAY", "SIMPLE-BASE-STRING", "SIMPLE-BIT-VECTOR", "SIMPLE-BIT-VECTOR-P",
    "SIMPLE-CONDITION", "SIMPLE-CONDITION-FORMAT-ARGUMENTS", "SIMPLE-CONDITION-FORMAT-CONTROL",
    "SIMPLE-ERROR", "SIMPLE-STRING", "SIMPLE-STRING-P", "SIMPLE-TYPE-ERROR", "SIMPLE-VECTOR",
    "SIMPLE-VECTOR-P", "SIMPLE-WARNING", "SIN", "SINGLE-FLOAT", "SINGLE-FLOAT-EPSILON",
    "SINGLE-FLOAT-NEGATIVE-EPSILON", "SINH", "SIXTH", "SLEEP", "SLOT-BOUNDP", "SLOT-EXISTS-P",
    "SLOT-MAKUNBOUND", "SLOT-MISSING", "SLOT-UNBOUND", "SLOT-VALUE", "SOFTWARE-TYPE",
    "SOFTWARE-VERSION", "SOME", "SORT", "SPACE", "SPECIAL", "SPECIAL-OPERATOR-P", "SPEED",
    "SQRT", "STABLE-SORT", "STANDARD", "STANDARD-CHAR", "STANDARD-CHAR-P", "STANDARD-CLASS",
    "STANDARD-GENERIC-FUNCTION", "STANDARD-METHOD", "STANDARD-OBJECT", "STEP",
    "STORAGE-CONDITION", "STORE-VALUE", "STREAM", "STREAM-ELEMENT-TYPE", "STREAM-ERROR",
    "STREAM-ERROR-STREAM", "STREAM-EXTERNAL-FORMAT", "STREAMP", "STRING", "STRING-CAPITALIZE",
    "STRING-DOWNCASE", "STRING-EQUAL", "STRING-GREATERP", "STRING-LEFT-TRIM", "STRING-LESSP",
    "STRING-NOT-EQUAL", "STRING-NOT-GREATERP", "STRING-NOT-LESSP", "STRING-RIGHT-TRIM",
    "STRING-STREAM", "STRING-TRIM", "STRING-UPCASE", "STRING/=", "STRING<", "STRING<=",
    "STRING=", "STRING>", "STRING>=", "STRINGP", "STRUCTURE", "STRUCTURE-CLASS",
    "STRUCTURE-OBJECT", "STYLE-WARNING", "SUBLIS", "SUBSEQ", "SUBSETP", "SUBST", "SUBST-IF",
    "SUBST-IF-NOT", "SUBSTITUTE", "SUBSTITUTE-IF", "SUBSTITUTE-IF-NOT", "SUBTYPEP", "SVREF",
    "SXHASH", "SYMBOL", "SYMBOL-FUNCTION", "SYMBOL-MACROLET", "SYMBOL-NAME", "SYMBOL-PACKAGE",
    "SYMBOL-PLIST", "SYMBOL-VALUE", "SYMBOLP", "SYNONYM-STREAM", "SYNONYM-STREAM-SYMBOL", "T",
    "TAGBODY", "TAILP", "TAN", "TANH", "TENTH", "TERPRI", "THE", "THIRD", "THROW", "TIME",
    "TRACE", "TRANSLATE-LOGICAL-PATHNAME", "TRANSLATE-PATHNAME", "TREE-EQUAL", "TRUENAME",
    "TRUNCATE", "TWO-WAY-STREAM", "TWO-WAY-STREAM-INPUT-STREAM", "TWO-WAY-STREAM-OUTPUT-STREAM",
    "TYPE", "TYPE-ERROR", "TYPE-ERROR-DATUM", "TYPE-ERROR-EXPECTED-TYPE", "TYPE-OF", "TYPECASE",
    "TYPEP", "UNBOUND-SLOT", "UNBOUND-SLOT-INSTANCE", "UNBOUND-VARIABLE", "UNDEFINED-FUNCTION",
    "UNEXPORT", "UNINTERN", "UNION", "UNLESS", "UNREAD-CHAR", "UNSIGNED-BYTE", "UNTRACE",
    "UNUSE-PACKAGE", "UNWIND-PROTECT", "UPDATE-INSTANCE-FOR-DIFFERENT-CLASS",
    "UPDATE-INSTANCE-FOR-REDEFINED-CLASS", "UPGRADED-ARRAY-ELEMENT-TYPE",
    "UPGRADED-COMPLEX-PART-TYPE", "UPPER-CASE-P", "USE-PACKAGE", "USE-VALUE",
    "USER-HOMEDIR-PATHNAME", "VALUES", "VALUES-LIST", "VARIABLE", "VECTOR", "VECTOR-POP",
    "VECTOR-PUSH", "VECTOR-PUSH-EXTEND", "VECTORP", "WARN", "WARNING", "WHEN", "WILD-PATHNAME-P",
    "WITH-ACCESSORS", "WITH-COMPILATION-UNIT", "WITH-CONDITION-RESTARTS",
    "WITH-HASH-TABLE-ITERATOR", "WITH-INPUT-FROM-STRING", "WITH-OPEN-FILE", "WITH-OPEN-STREAM",
    "WITH-OUTPUT-TO-STRING", "WITH-PACKAGE-ITERATOR", "WITH-SIMPLE-RESTART", "WITH-SLOTS",
    "WITH-STANDARD-IO-SYNTAX", "WRITE", "WRITE-BYTE", "WRITE-CHAR", "WRITE-LINE",
    "WRITE-SEQUENCE", "WRITE-STRING", "WRITE-TO-STRING", "Y-OR-N-P", "YES-OR-NO-P", "ZEROP"
  ]

  val specialOperatorNames : string list = [
    "BLOCK", "CATCH", "EVAL-WHEN", "FLET", "FUNCTION", "GO", "IF", "LABELS",
    "LET", "LET*", "LOAD-TIME-VALUE", "LOCALLY", "MACROLET", "MULTIPLE-VALUE-CALL",
    "MULTIPLE-VALUE-PROG1", "PROGN", "PROGV", "QUOTE", "RETURN-FROM", "SETQ",
    "SYMBOL-MACROLET", "TAGBODY", "THE", "THROW", "UNWIND-PROTECT"
  ]

  val strictResolver : resolver = fn _ => AbortConflict

  fun pkgRep (Pkg r) = r
  fun packageId (Pkg r) : int = #id r
  fun packageEqual (Pkg a, Pkg b) : bool = #id a = #id b
  fun packageName (Pkg r) : string option = !(#name r)
  fun packageNicknames (Pkg r) : string list = !(#nicknames r)
  fun packageUseList (Pkg r) : package list = !(#useList r)
  fun packageUsedByList (Pkg r) : package list = !(#usedByList r)
  fun packageShadowingSymbols (Pkg r) : ClSym.sym list = !(#shadowing r)
  fun packageDocumentation (Pkg r) : string option = !(#doc r)
  fun isDeleted (Pkg r) : bool = not (Option.isSome (!(#name r)))

  fun ensureAlive (p as Pkg r : package, what : string) : unit =
    if isDeleted p then
      raise PackageError {pkgName = NONE, message = what ^ " on deleted package"}
    else ()

  fun setPackageDocumentation (p as Pkg r : package, docOpt : string option) : unit =
    (ensureAlive (p, "setPackageDocumentation"); #doc r := docOpt)

  fun dedupStrings (xs : string list) : string list =
    let
      fun loop ([], _, acc) = List.rev acc
        | loop (x :: rest, seen, acc) =
            if StringSet.member (seen, x) then loop (rest, seen, acc)
            else loop (rest, StringSet.add (seen, x), x :: acc)
    in
      loop (xs, StringSet.empty, [])
    end

  fun dedupSyms (xs : ClSym.sym list) : ClSym.sym list =
    let
      fun loop ([], _, acc) = List.rev acc
        | loop (x :: rest, seen, acc) =
            let
              val sid = ClSym.id x
            in
              if IntSet.member (seen, sid) then loop (rest, seen, acc)
              else loop (rest, IntSet.add (seen, sid), x :: acc)
            end
    in
      loop (xs, IntSet.empty, [])
    end

  fun dedupPkgs (xs : package list) : package list =
    let
      fun loop ([], _, acc) = List.rev acc
        | loop (x :: rest, seen, acc) =
            let
              val pid = packageId x
            in
              if IntSet.member (seen, pid) then loop (rest, seen, acc)
              else loop (rest, IntSet.add (seen, pid), x :: acc)
            end
    in
      loop (xs, IntSet.empty, [])
    end

  fun makeRawPkg (pid : int, name : string, nicknames : string list) : package =
    Pkg {
      id = pid,
      name = ref (SOME name),
      nicknames = ref nicknames,
      doc = ref NONE,
      internal = ref StringMap.empty,
      external = ref StringMap.empty,
      shadowing = ref [],
      useList = ref [],
      usedByList = ref [],
      pln = ref StringMap.empty
    }

  fun newRegistryWith {plnEnabled = plnOn} : registry =
    let
      val clPkg = makeRawPkg (ClSym.clPkgId, "COMMON-LISP", ["CL"])
      val clUserPkg = makeRawPkg (ClSym.clUserPkgId, "COMMON-LISP-USER", ["CL-USER"])
      val keywordPkg = makeRawPkg (ClSym.keywordPkgId, "KEYWORD", [])

      val specSet = StringSet.fromList specialOperatorNames
      fun addClSym (sname, m) =
        let
          val sym =
            if sname = "NIL" then ClSym.nilSym
            else if sname = "T" then ClSym.tSym
            else
              let
                val s = ClSym.makeInterned (sname, ClSym.clPkgId)
                val () = if StringSet.member (specSet, sname) then ClSym.setSpecialOp (s, true) else ()
              in
                s
              end
        in
          StringMap.insert (m, sname, sym)
        end
      val clExt = List.foldl addClSym StringMap.empty allClSymbolNames
      val () = #external (pkgRep clPkg) := clExt

      val () = #useList (pkgRep clUserPkg) := [clPkg]
      val () = #usedByList (pkgRep clPkg) := [clUserPkg]

      val byName0 = StringMap.empty
      val byName1 = StringMap.insert (byName0, "COMMON-LISP", clPkg)
      val byName2 = StringMap.insert (byName1, "CL", clPkg)
      val byName3 = StringMap.insert (byName2, "COMMON-LISP-USER", clUserPkg)
      val byName4 = StringMap.insert (byName3, "CL-USER", clUserPkg)
      val byName5 = StringMap.insert (byName4, "KEYWORD", keywordPkg)
    in
      {
        nextId = ref 3,
        gentempCounter = ref (IntInf.fromInt 1),
        plnEnabled = ref plnOn,
        byName = ref byName5,
        allPkgs = ref [clPkg, clUserPkg, keywordPkg],
        clPkg = clPkg,
        clUserPkg = clUserPkg,
        keywordPkg = keywordPkg
      }
    end

  fun newRegistry () : registry = newRegistryWith {plnEnabled = false}

  fun plnEnabled (reg : registry) : bool = !(#plnEnabled reg)
  fun setPlnEnabled (reg : registry, flag : bool) : unit = #plnEnabled reg := flag
  fun clPackage (reg : registry) : package = #clPkg reg
  fun clUserPackage (reg : registry) : package = #clUserPkg reg
  fun keywordPackage (reg : registry) : package = #keywordPkg reg

  fun findPackage (reg : registry, name : string) : package option =
    StringMap.find (!(#byName reg), name)

  fun findPackageIn (reg : registry, curPkg : package, name : string) : package option =
    let
      val () = ensureAlive (curPkg, "findPackageIn")
    in
      if !(#plnEnabled reg) then
        case StringMap.find (!(#pln (pkgRep curPkg)), name) of
          SOME target => SOME target
        | NONE => findPackage (reg, name)
      else
        findPackage (reg, name)
    end

  fun listAllPackages (reg : registry) : package list = !(#allPkgs reg)

  fun findPresent (Pkg r, sname : string) : (ClSym.sym * status) option =
    case StringMap.find (!(#external r), sname) of
      SOME s => SOME (s, External)
    | NONE =>
        case StringMap.find (!(#internal r), sname) of
          SOME s => SOME (s, Internal)
        | NONE => NONE

  fun findSymbol (sname : string, p as Pkg r : package) : (ClSym.sym * status) option =
    let
      val () = ensureAlive (p, "findSymbol")
    in
      case findPresent (p, sname) of
        SOME res => SOME res
      | NONE =>
          let
            fun scanUses [] = NONE
              | scanUses (Pkg u :: rest) =
                  case StringMap.find (!(#external u), sname) of
                    SOME s => SOME (s, Inherited)
                  | NONE => scanUses rest
          in
            scanUses (!(#useList r))
          end
    end

  fun isShadowedName (Pkg r, sname : string) : bool =
    List.exists (fn s => ClSym.name s = sname) (!(#shadowing r))

  fun addShadowing (Pkg r, sym : ClSym.sym) : unit =
    if List.exists (fn s => ClSym.equal (s, sym)) (!(#shadowing r)) then ()
    else #shadowing r := sym :: !(#shadowing r)

  fun removeShadowing (Pkg r, sym : ClSym.sym) : unit =
    #shadowing r := List.filter (fn s => not (ClSym.equal (s, sym))) (!(#shadowing r))

  fun intern (reg : registry, sname : string, p as Pkg r : package) : ClSym.sym * status option =
    let
      val () = ensureAlive (p, "intern")
    in
      case findSymbol (sname, p) of
        SOME (s, st) => (s, SOME st)
      | NONE =>
          let
            val sym = ClSym.makeInterned (sname, #id r)
            val () =
              if #id r = ClSym.keywordPkgId then
                #external r := StringMap.insert (!(#external r), sname, sym)
              else
                #internal r := StringMap.insert (!(#internal r), sname, sym)
          in
            (sym, NONE)
          end
    end

  fun findAllSymbols (reg : registry, sname : string) : ClSym.sym list =
    let
      fun step (p, (seen, acc)) =
        case findPresent (p, sname) of
          SOME (sym, _) =>
            let
              val sid = ClSym.id sym
            in
              if IntSet.member (seen, sid) then (seen, acc)
              else (IntSet.add (seen, sid), sym :: acc)
            end
        | NONE => (seen, acc)
      val (_, revAcc) = List.foldl step (IntSet.empty, []) (!(#allPkgs reg))
    in
      List.rev revAcc
    end

  fun shadowingImportOne (p as Pkg r : package, sym : ClSym.sym) : unit =
    let
      val () = ensureAlive (p, "shadowingImport")
      val sname = ClSym.name sym
      val () =
        case findPresent (p, sname) of
          SOME (other, _) =>
            if ClSym.equal (other, sym) then ()
            else (
              #external r := StringMap.remove (!(#external r), sname);
              #internal r := StringMap.remove (!(#internal r), sname);
              removeShadowing (p, other);
              if ClSym.homePkgId other = SOME (#id r) then
                ClSym.setHomePkgId (other, NONE)
              else ()
            )
        | NONE => ()
      val () =
        if Option.isSome (findPresent (p, sname)) then ()
        else (
          if #id r = ClSym.keywordPkgId then
            #external r := StringMap.insert (!(#external r), sname, sym)
          else
            #internal r := StringMap.insert (!(#internal r), sname, sym);
          if not (Option.isSome (ClSym.homePkgId sym)) then
            ClSym.setHomePkgId (sym, SOME (#id r))
          else ()
        )
    in
      addShadowing (p, sym)
    end

  fun shadowingImport (_ : registry, syms : ClSym.sym list, p : package) : unit =
    (ensureAlive (p, "shadowingImport");
     List.app (fn s => shadowingImportOne (p, s)) syms)

  fun shadow (_ : registry, names : string list, p as Pkg r : package) : unit =
    let
      val () = ensureAlive (p, "shadow")
      fun shadowOne sname =
        case findPresent (p, sname) of
          SOME (existing, _) => addShadowing (p, existing)
        | NONE =>
            let
              val sym = ClSym.makeInterned (sname, #id r)
              val () =
                if #id r = ClSym.keywordPkgId then
                  #external r := StringMap.insert (!(#external r), sname, sym)
                else
                  #internal r := StringMap.insert (!(#internal r), sname, sym)
            in
              addShadowing (p, sym)
            end
    in
      List.app shadowOne names
    end

  fun inheritedDistinctForName (Pkg r, sname : string) : ClSym.sym list =
    let
      fun collect ([], _, acc) = List.rev acc
        | collect (Pkg u :: rest, seen, acc) =
            case StringMap.find (!(#external u), sname) of
              SOME sym =>
                let
                  val sid = ClSym.id sym
                in
                  if IntSet.member (seen, sid) then collect (rest, seen, acc)
                  else collect (rest, IntSet.add (seen, sid), sym :: acc)
                end
            | NONE => collect (rest, seen, acc)
    in
      collect (!(#useList r), IntSet.empty, [])
    end

  fun removePresentRaw (p as Pkg r : package, sym : ClSym.sym) : unit =
    let
      val sname = ClSym.name sym
    in
      #external r := StringMap.remove (!(#external r), sname);
      #internal r := StringMap.remove (!(#internal r), sname);
      removeShadowing (p, sym);
      if ClSym.homePkgId sym = SOME (#id r) then
        ClSym.setHomePkgId (sym, NONE)
      else ()
    end

  fun uninternWith (reg : registry, res : resolver, sym : ClSym.sym, p as Pkg r : package) : bool =
    let
      val () = ensureAlive (p, "unintern")
      val sname = ClSym.name sym
    in
      case findPresent (p, sname) of
        NONE => false
      | SOME (present, _) =>
          if not (ClSym.equal (present, sym)) then false
          else if (ClSym.isNil sym orelse ClSym.isT sym) andalso #id r = ClSym.clPkgId then
            raise PackageError {
              pkgName = !(#name r),
              message = "cannot unintern canonical symbol " ^ sname ^ " from COMMON-LISP"
            }
          else
            let
              val wasShadowing = List.exists (fn s => ClSym.equal (s, sym)) (!(#shadowing r))
              val inhCands = if wasShadowing then inheritedDistinctForName (p, sname) else []
            in
              if List.length inhCands >= 2 then
                let
                  val conf : conflict = {
                    kind = UninternConflict,
                    targetPkg = p,
                    symName = sname,
                    existing = SOME sym,
                    incoming = inhCands,
                    message = "uninterning shadowing symbol " ^ sname ^
                              " reveals name conflict among used packages"
                  }
                  val validChoice = fn chosen =>
                    List.exists (fn c => ClSym.equal (c, chosen)) inhCands
                in
                  case res conf of
                    ShadowSymbol chosen =>
                      if validChoice chosen then (
                        removePresentRaw (p, sym);
                        shadowingImportOne (p, chosen);
                        true
                      ) else
                        raise PackageError {
                          pkgName = !(#name r),
                          message = "invalid shadowing symbol chosen for unintern conflict on " ^ sname
                        }
                  | UseIncoming chosen =>
                      if validChoice chosen then (
                        removePresentRaw (p, sym);
                        shadowingImportOne (p, chosen);
                        true
                      ) else
                        raise PackageError {
                          pkgName = !(#name r),
                          message = "invalid incoming symbol chosen for unintern conflict on " ^ sname
                        }
                  | _ =>
                      raise PackageError {
                        pkgName = !(#name r),
                        message = #message conf
                      }
                end
              else (
                removePresentRaw (p, sym);
                true
              )
            end
    end

  fun unintern (reg : registry, sym : ClSym.sym, p : package) : bool =
    uninternWith (reg, strictResolver, sym, p)

  fun importWith (_ : registry, res : resolver, syms : ClSym.sym list, p as Pkg r : package) : unit =
    let
      val () = ensureAlive (p, "import")
      val uniqueSyms = dedupSyms syms

      datatype import_act =
          ActKeep
        | ActInsert of ClSym.sym * ClSym.sym option * bool
        (* (newSym, oldPresentToRemoveOpt, addShadowFlag) *)

      fun plan ([], _, acc) = List.rev acc
        | plan (sym :: rest, plannedByName, acc) =
            let
              val sname = ClSym.name sym
              val existingOpt =
                case StringMap.find (plannedByName, sname) of
                  SOME prev => SOME (prev, Internal, false)
                | NONE =>
                    case findSymbol (sname, p) of
                      NONE => NONE
                    | SOME (ex, st) =>
                        SOME (ex, st, st <> Inherited)
            in
              case existingOpt of
                NONE =>
                  plan (rest, StringMap.insert (plannedByName, sname, sym),
                        ActInsert (sym, NONE, false) :: acc)
              | SOME (ex, st, wasPresent) =>
                  if ClSym.equal (ex, sym) then
                    if wasPresent then
                      plan (rest, plannedByName, ActKeep :: acc)
                    else
                      plan (rest, StringMap.insert (plannedByName, sname, sym),
                            ActInsert (sym, NONE, false) :: acc)
                  else
                    let
                      val conf : conflict = {
                        kind = ImportConflict,
                        targetPkg = p,
                        symName = sname,
                        existing = SOME ex,
                        incoming = [sym],
                        message = "import of " ^ sname ^ " conflicts with existing symbol"
                      }
                      val wasShad =
                        wasPresent andalso
                        List.exists (fn s => ClSym.equal (s, ex)) (!(#shadowing r))
                      fun acceptNew () =
                        let
                          val oldOpt = if wasPresent then SOME ex else NONE
                          val needShad = wasShad orelse st = Inherited
                        in
                          plan (rest, StringMap.insert (plannedByName, sname, sym),
                                ActInsert (sym, oldOpt, needShad) :: acc)
                        end
                    in
                      case res conf of
                        KeepExisting => plan (rest, plannedByName, ActKeep :: acc)
                      | UninternExisting => acceptNew ()
                      | UseIncoming chosen =>
                          if ClSym.equal (chosen, sym) then acceptNew ()
                          else raise PackageError {
                            pkgName = !(#name r),
                            message = "invalid incoming symbol for import conflict on " ^ sname
                          }
                      | ShadowSymbol chosen =>
                          if ClSym.equal (chosen, sym) then acceptNew ()
                          else if ClSym.equal (chosen, ex) then
                            plan (rest, plannedByName, ActKeep :: acc)
                          else raise PackageError {
                            pkgName = !(#name r),
                            message = "invalid shadow symbol for import conflict on " ^ sname
                          }
                      | _ =>
                          raise PackageError {
                            pkgName = !(#name r),
                            message = #message conf
                          }
                    end
            end

      val actions = plan (uniqueSyms, StringMap.empty, [])

      fun applyAct ActKeep = ()
        | applyAct (ActInsert (sym, oldOpt, needShad)) =
            let
              val sname = ClSym.name sym
              val () =
                case oldOpt of
                  SOME old =>
                    (case findPresent (p, sname) of
                       SOME (cur, _) =>
                         if ClSym.equal (cur, old) then removePresentRaw (p, old) else ()
                     | NONE => ())
                | NONE => ()
              val () =
                if #id r = ClSym.keywordPkgId then
                  #external r := StringMap.insert (!(#external r), sname, sym)
                else
                  #internal r := StringMap.insert (!(#internal r), sname, sym)
              val () =
                if not (Option.isSome (ClSym.homePkgId sym)) then
                  ClSym.setHomePkgId (sym, SOME (#id r))
                else ()
            in
              if needShad then addShadowing (p, sym) else ()
            end
    in
      List.app applyAct actions
    end

  fun import (reg : registry, syms : ClSym.sym list, p : package) : unit =
    importWith (reg, strictResolver, syms, p)

  fun exportWith (reg : registry, res : resolver, syms : ClSym.sym list, p as Pkg r : package) : unit =
    let
      val () = ensureAlive (p, "export")
      val uniqueSyms = dedupSyms syms

      (* Phase 1: Verify accessibility of every symbol in p (or resolve ExportInaccessible). *)
      fun checkAccess ([], needImp) = List.rev needImp
        | checkAccess (sym :: rest, needImp) =
            let
              val sname = ClSym.name sym
            in
              case findSymbol (sname, p) of
                SOME (found, _) =>
                  if ClSym.equal (found, sym) then checkAccess (rest, needImp)
                  else
                    let
                      val conf : conflict = {
                        kind = ExportInaccessible,
                        targetPkg = p,
                        symName = sname,
                        existing = SOME found,
                        incoming = [sym],
                        message = "symbol " ^ sname ^ " is not accessible in package"
                      }
                    in
                      case res conf of
                        ContinueAction => checkAccess (rest, sym :: needImp)
                      | UseIncoming s =>
                          if ClSym.equal (s, sym) then checkAccess (rest, sym :: needImp)
                          else raise PackageError {pkgName = !(#name r), message = #message conf}
                      | _ => raise PackageError {pkgName = !(#name r), message = #message conf}
                    end
              | NONE =>
                  let
                    val conf : conflict = {
                      kind = ExportInaccessible,
                      targetPkg = p,
                      symName = sname,
                      existing = NONE,
                      incoming = [sym],
                      message = "symbol " ^ sname ^ " is not accessible in package"
                    }
                  in
                    case res conf of
                      ContinueAction => checkAccess (rest, sym :: needImp)
                    | UseIncoming s =>
                        if ClSym.equal (s, sym) then checkAccess (rest, sym :: needImp)
                        else raise PackageError {pkgName = !(#name r), message = #message conf}
                    | _ => raise PackageError {pkgName = !(#name r), message = #message conf}
                  end
            end

      val toImportFirst = checkAccess (uniqueSyms, [])

      (* Phase 2: Detect conflicts in all packages using p. *)
      datatype export_user_act =
          UShadowExisting of package * ClSym.sym * bool (* true = already present *)
        | UUninternAndMaybeShadow of package * ClSym.sym * ClSym.sym (* (u, old, newSym) *)
        | UShadowNew of package * ClSym.sym

      fun isAlreadyExternal s =
        case StringMap.find (!(#external r), ClSym.name s) of
          SOME ex => ClSym.equal (ex, s)
        | NONE => false

      val newlyExported = List.filter (fn s => not (isAlreadyExternal s)) uniqueSyms

      fun checkUsersForSym (sym, acc) =
        let
          val sname = ClSym.name sym
          fun checkUser (u, accU) =
            if isShadowedName (u, sname) then accU
            else
              case findSymbol (sname, u) of
                NONE => accU
              | SOME (other, st) =>
                  if ClSym.equal (other, sym) then accU
                  else
                    let
                      val conf : conflict = {
                        kind = ExportConflict,
                        targetPkg = u,
                        symName = sname,
                        existing = SOME other,
                        incoming = [sym],
                        message = "exporting " ^ sname ^ " conflicts in using package"
                      }
                      val otherPresent = st <> Inherited
                    in
                      case res conf of
                        KeepExisting =>
                          UShadowExisting (u, other, otherPresent) :: accU
                      | ShadowSymbol chosen =>
                          if ClSym.equal (chosen, other) then
                            UShadowExisting (u, other, otherPresent) :: accU
                          else if ClSym.equal (chosen, sym) then
                            UShadowNew (u, sym) :: accU
                          else
                            raise PackageError {
                              pkgName = !(#name (pkgRep u)),
                              message = "invalid shadow symbol for export conflict on " ^ sname
                            }
                      | UseIncoming chosen =>
                          if ClSym.equal (chosen, sym) then
                            if otherPresent then
                              UUninternAndMaybeShadow (u, other, sym) :: accU
                            else
                              UShadowNew (u, sym) :: accU
                          else
                            raise PackageError {
                              pkgName = !(#name (pkgRep u)),
                              message = "invalid incoming symbol for export conflict on " ^ sname
                            }
                      | UninternExisting =>
                          if otherPresent then
                            UUninternAndMaybeShadow (u, other, sym) :: accU
                          else
                            raise PackageError {
                              pkgName = !(#name (pkgRep u)),
                              message = "cannot unintern inherited symbol " ^ sname
                            }
                      | _ =>
                          raise PackageError {
                            pkgName = !(#name (pkgRep u)),
                            message = #message conf
                          }
                    end
        in
          List.foldl checkUser acc (!(#usedByList r))
        end

      val userActs = List.rev (List.foldl checkUsersForSym [] newlyExported)

      (* Phase 3: Apply imports (if ExportInaccessible continued), user resolutions, and export. *)
      val () = if List.null toImportFirst then () else importWith (reg, res, toImportFirst, p)

      fun applyUserAct (UShadowExisting (u, other, true)) = addShadowing (u, other)
        | applyUserAct (UShadowExisting (u, other, false)) = shadowingImportOne (u, other)
        | applyUserAct (UShadowNew (u, sym)) = shadowingImportOne (u, sym)
        | applyUserAct (UUninternAndMaybeShadow (u, other, sym)) =
            let
              val sname = ClSym.name sym
              val () = removePresentRaw (u, other)
              val inh = inheritedDistinctForName (u, sname)
              val hasConflictAfterUnintern =
                List.exists (fn s => not (ClSym.equal (s, sym))) inh
            in
              if hasConflictAfterUnintern then shadowingImportOne (u, sym) else ()
            end

      val () = List.app applyUserAct userActs

      fun markExternal sym =
        let
          val sname = ClSym.name sym
        in
          #internal r := StringMap.remove (!(#internal r), sname);
          #external r := StringMap.insert (!(#external r), sname, sym)
        end
    in
      List.app markExternal uniqueSyms
    end

  fun export (reg : registry, syms : ClSym.sym list, p : package) : unit =
    exportWith (reg, strictResolver, syms, p)

  fun unexport (syms : ClSym.sym list, p as Pkg r : package) : unit =
    let
      val () = ensureAlive (p, "unexport")
      val () =
        if #id r = ClSym.keywordPkgId then
          raise PackageError {
            pkgName = !(#name r),
            message = "cannot unexport symbols from KEYWORD package"
          }
        else ()
      fun checkOne sym =
        let
          val sname = ClSym.name sym
        in
          case findSymbol (sname, p) of
            SOME (found, _) =>
              if ClSym.equal (found, sym) then ()
              else raise PackageError {
                pkgName = !(#name r),
                message = "symbol " ^ sname ^ " is not accessible in package"
              }
          | NONE =>
              raise PackageError {
                pkgName = !(#name r),
                message = "symbol " ^ sname ^ " is not accessible in package"
              }
        end
      val uniqueSyms = dedupSyms syms
      val () = List.app checkOne uniqueSyms
      fun demote sym =
        let
          val sname = ClSym.name sym
        in
          case StringMap.find (!(#external r), sname) of
            SOME ex =>
              if ClSym.equal (ex, sym) then (
                #external r := StringMap.remove (!(#external r), sname);
                #internal r := StringMap.insert (!(#internal r), sname, sym)
              ) else ()
          | NONE => ()
        end
    in
      List.app demote uniqueSyms
    end

  fun usePackageWith (_ : registry, res : resolver, uses : package list, target as Pkg r : package) : unit =
    let
      val () = ensureAlive (target, "usePackage")
      val () = List.app (fn u => ensureAlive (u, "usePackage")) uses
      val alreadyUsedIds =
        List.foldl (fn (u, s) => IntSet.add (s, packageId u))
          (IntSet.singleton (#id r)) (!(#useList r))
      val newUses =
        List.filter (fn u => not (IntSet.member (alreadyUsedIds, packageId u))) (dedupPkgs uses)

      (* Map symName -> ClSym.sym list (deduplicated by symbol id) across all newUses *)
      fun addExtSyms (Pkg u, nameMap) =
        StringMap.foldli
          (fn (sname, sym, m) =>
            case StringMap.find (m, sname) of
              NONE => StringMap.insert (m, sname, [sym])
            | SOME prev =>
                if List.exists (fn s => ClSym.equal (s, sym)) prev then m
                else StringMap.insert (m, sname, sym :: prev))
          nameMap (!(#external u))

      val extByName = List.foldl addExtSyms StringMap.empty newUses

      datatype use_act =
          UseShadowExistingPresent of ClSym.sym
        | UseShadowImport of ClSym.sym
        | UseUnintern of ClSym.sym

      fun checkName (sname, incomingSymsRev, acts) =
        if isShadowedName (target, sname) then acts
        else
          let
            val incomingSyms = List.rev incomingSymsRev
            val existingOpt = findSymbol (sname, target)
            val allSyms =
              case existingOpt of
                NONE => incomingSyms
              | SOME (ex, _) =>
                  if List.exists (fn s => ClSym.equal (s, ex)) incomingSyms then incomingSyms
                  else ex :: incomingSyms
          in
            if List.length allSyms <= 1 then acts
            else
              let
                val exSymOpt = Option.map #1 existingOpt
                val exPresent =
                  case existingOpt of
                    SOME (_, Inherited) => false
                  | SOME _ => true
                  | NONE => false
                val conf : conflict = {
                  kind = UsePackageConflict,
                  targetPkg = target,
                  symName = sname,
                  existing = exSymOpt,
                  incoming = incomingSyms,
                  message = "use-package name conflict on " ^ sname
                }
                val validCand = fn chosen =>
                  List.exists (fn s => ClSym.equal (s, chosen)) allSyms
              in
                case res conf of
                  ShadowSymbol chosen =>
                    if not (validCand chosen) then
                      raise PackageError {
                        pkgName = !(#name r),
                        message = "invalid shadow symbol chosen for use-package conflict on " ^ sname
                      }
                    else if exPresent andalso ClSym.equal (valOf exSymOpt, chosen) then
                      UseShadowExistingPresent chosen :: acts
                    else
                      UseShadowImport chosen :: acts
                | KeepExisting =>
                    (case existingOpt of
                       NONE =>
                         raise PackageError {
                           pkgName = !(#name r),
                           message = "no existing symbol to keep for conflict on " ^ sname
                         }
                     | SOME (ex, _) =>
                         if exPresent then UseShadowExistingPresent ex :: acts
                         else UseShadowImport ex :: acts)
                | UseIncoming chosen =>
                    if List.exists (fn s => ClSym.equal (s, chosen)) incomingSyms then
                      UseShadowImport chosen :: acts
                    else
                      raise PackageError {
                        pkgName = !(#name r),
                        message = "invalid incoming symbol chosen for use-package conflict on " ^ sname
                      }
                | UninternExisting =>
                    if exPresent andalso List.length incomingSyms = 1 then
                      UseUnintern (valOf exSymOpt) :: acts
                    else
                      raise PackageError {
                        pkgName = !(#name r),
                        message = "cannot resolve conflict on " ^ sname ^ " by uninterning"
                      }
                | _ =>
                    raise PackageError {
                      pkgName = !(#name r),
                      message = #message conf
                    }
              end
          end

      val acts = List.rev (StringMap.foldli checkName [] extByName)

      fun applyAct (UseShadowExistingPresent s) = addShadowing (target, s)
        | applyAct (UseShadowImport s) = shadowingImportOne (target, s)
        | applyAct (UseUnintern s) = removePresentRaw (target, s)

      val () = List.app applyAct acts
      val () = #useList r := (!(#useList r)) @ newUses
      val () =
        List.app
          (fn Pkg u =>
            if List.exists (fn x => packageEqual (x, target)) (!(#usedByList u)) then ()
            else #usedByList u := target :: !(#usedByList u))
          newUses
    in
      ()
    end

  fun usePackage (reg : registry, uses : package list, target : package) : unit =
    usePackageWith (reg, strictResolver, uses, target)

  fun unusePackage (uses : package list, target as Pkg r : package) : unit =
    let
      val () = ensureAlive (target, "unusePackage")
      val removeIds =
        List.foldl (fn (u, s) => (ensureAlive (u, "unusePackage"); IntSet.add (s, packageId u)))
          IntSet.empty uses
      val () =
        #useList r := List.filter (fn u => not (IntSet.member (removeIds, packageId u))) (!(#useList r))
      val () =
        List.app
          (fn Pkg u =>
            #usedByList u := List.filter (fn x => not (packageEqual (x, target))) (!(#usedByList u)))
          uses
    in
      ()
    end

  fun makePackage (reg : registry, {name, nicknames, use}) : package =
    let
      val () = List.app (fn u => ensureAlive (u, "makePackage")) use
      val cleanNicks = List.filter (fn n => n <> name) (dedupStrings nicknames)
      val allNames = name :: cleanNicks
      val () =
        List.app
          (fn n =>
            case findPackage (reg, n) of
              SOME _ =>
                raise PackageError {
                  pkgName = SOME n,
                  message = "package name or nickname already exists: " ^ n
                }
            | NONE => ())
          allNames
      val pid = !(#nextId reg)
      val () = #nextId reg := pid + 1
      val pkg = makeRawPkg (pid, name, cleanNicks)
      val prevByName = !(#byName reg)
      val prevAll = !(#allPkgs reg)
      val nextByName =
        List.foldl (fn (n, m) => StringMap.insert (m, n, pkg)) prevByName allNames
      val () = #byName reg := nextByName
      val () = #allPkgs reg := prevAll @ [pkg]
      val () =
        if List.null use then ()
        else
          usePackage (reg, use, pkg)
          handle ex => (
            #byName reg := prevByName;
            #allPkgs reg := prevAll;
            #name (pkgRep pkg) := NONE;
            raise ex
          )
    in
      pkg
    end

  fun renamePackage (reg : registry, p as Pkg r : package, newName : string, newNicknames : string list) : package =
    let
      val () = ensureAlive (p, "renamePackage")
      val cleanNicks = List.filter (fn n => n <> newName) (dedupStrings newNicknames)
      val newNames = newName :: cleanNicks
      val () =
        List.app
          (fn n =>
            case findPackage (reg, n) of
              SOME other =>
                if packageEqual (other, p) then ()
                else raise PackageError {
                  pkgName = SOME n,
                  message = "package name or nickname already in use: " ^ n
                }
            | NONE => ())
          newNames
      val oldNames =
        case !(#name r) of
          SOME oldN => oldN :: !(#nicknames r)
        | NONE => !(#nicknames r)
      val m0 = List.foldl (fn (n, m) => StringMap.remove (m, n)) (!(#byName reg)) oldNames
      val m1 = List.foldl (fn (n, m) => StringMap.insert (m, n, p)) m0 newNames
      val () = #byName reg := m1
      val () = #name r := SOME newName
      val () = #nicknames r := cleanNicks
    in
      p
    end

  fun deletePackageWith (reg : registry, res : resolver, p as Pkg r : package) : bool =
    if isDeleted p then false
    else if #id r = ClSym.clPkgId orelse #id r = ClSym.keywordPkgId then
      raise PackageError {
        pkgName = !(#name r),
        message = "cannot delete standard package " ^ valOf (!(#name r))
      }
    else
      let
        val usedBy = !(#usedByList r)
        val () =
          if List.null usedBy then ()
          else
            let
              val conf : conflict = {
                kind = DeleteUsedConflict,
                targetPkg = p,
                symName = "",
                existing = NONE,
                incoming = [],
                message = "package " ^ valOf (!(#name r)) ^ " is used by other packages"
              }
            in
              case res conf of
                ContinueAction => ()
              | _ =>
                  raise PackageError {
                    pkgName = !(#name r),
                    message = #message conf
                  }
            end
        val () = List.app (fn u => unusePackage ([p], u)) usedBy
        val () = unusePackage (!(#useList r), p)
        val clearHome = fn sym =>
          if ClSym.homePkgId sym = SOME (#id r) then ClSym.setHomePkgId (sym, NONE)
          else ()
        val () = StringMap.app clearHome (!(#external r))
        val () = StringMap.app clearHome (!(#internal r))
        val oldNames = valOf (!(#name r)) :: !(#nicknames r)
        val () =
          #byName reg := List.foldl (fn (n, m) => StringMap.remove (m, n)) (!(#byName reg)) oldNames
        val () = #allPkgs reg := List.filter (fn q => not (packageEqual (q, p))) (!(#allPkgs reg))
        val () = #name r := NONE
        val () = #nicknames r := []
        val () = #doc r := NONE
        val () = #external r := StringMap.empty
        val () = #internal r := StringMap.empty
        val () = #shadowing r := []
        val () = #useList r := []
        val () = #usedByList r := []
        val () = #pln r := StringMap.empty
      in
        true
      end

  fun deletePackage (reg : registry, p : package) : bool =
    deletePackageWith (reg, strictResolver, p)

  fun gentemp (reg : registry, prefix : string, p : package) : ClSym.sym =
    let
      val () = ensureAlive (p, "gentemp")
      fun loop () =
        let
          val n = !(#gentempCounter reg)
          val () = #gentempCounter reg := IntInf.+ (n, IntInf.fromInt 1)
          val candidate = prefix ^ IntInf.toString n
        in
          case findSymbol (candidate, p) of
            SOME _ => loop ()
          | NONE => #1 (intern (reg, candidate, p))
        end
    in
      loop ()
    end

  fun presentSymbols (p as Pkg r : package) : (ClSym.sym * status) list =
    let
      val () = ensureAlive (p, "presentSymbols")
      val exts = List.map (fn s => (s, External)) (StringMap.listItems (!(#external r)))
      val ints = List.map (fn s => (s, Internal)) (StringMap.listItems (!(#internal r)))
    in
      exts @ ints
    end

  fun externalSymbols (p as Pkg r : package) : ClSym.sym list =
    (ensureAlive (p, "externalSymbols"); StringMap.listItems (!(#external r)))

  fun inheritedSymbols (p as Pkg r : package) : ClSym.sym list =
    let
      val () = ensureAlive (p, "inheritedSymbols")
      fun collectPkg (Pkg u, (seen, acc)) =
        StringMap.foldli
          (fn (sname, sym, (sn, ac)) =>
            if Option.isSome (findPresent (p, sname)) then (sn, ac)
            else
              let
                val sid = ClSym.id sym
              in
                if IntSet.member (sn, sid) then (sn, ac)
                else (IntSet.add (sn, sid), sym :: ac)
              end)
          (seen, acc) (!(#external u))
      val (_, revAcc) = List.foldl collectPkg (IntSet.empty, []) (!(#useList r))
    in
      List.rev revAcc
    end

  fun packageIterator (pkgs : package list, types : symbol_type list)
      : unit -> (ClSym.sym * status * package) option =
    let
      val () =
        if List.null types then
          raise PackageError {pkgName = NONE, message = "packageIterator requires at least one symbol type"}
        else ()
      val () = List.app (fn p => ensureAlive (p, "packageIterator")) pkgs
      val wantExt = List.exists (fn t => t = IterExternal) types
      val wantInt = List.exists (fn t => t = IterInternal) types
      val wantInh = List.exists (fn t => t = IterInherited) types

      fun entriesForPkg p =
        let
          val extPart =
            if wantExt then List.map (fn s => (s, External, p)) (externalSymbols p)
            else []
          val intPart =
            if wantInt then
              List.map (fn s => (s, Internal, p)) (StringMap.listItems (!(#internal (pkgRep p))))
            else []
          val inhPart =
            if wantInh then List.map (fn s => (s, Inherited, p)) (inheritedSymbols p)
            else []
        in
          extPart @ intPart @ inhPart
        end

      val allEntries = List.concat (List.map entriesForPkg pkgs)
      val cursor = ref allEntries
    in
      fn () =>
        case !cursor of
          [] => NONE
        | x :: rest => (cursor := rest; SOME x)
    end

  fun defpackageWith (reg : registry, res : resolver, spec : defpackage_spec) : package =
    let
      val pkgName = #name spec
      val () =
        if not (List.null (#localNicknames spec)) andalso not (plnEnabled reg) then
          raise PackageError {
            pkgName = SOME pkgName,
            message = "defpackage :local-nicknames requires --ext=pln"
          }
        else ()

      val existingOpt = findPackage (reg, pkgName)
      val (pkg, createdFresh) =
        case existingOpt of
          SOME existing =>
            let
              val _ = renamePackage (reg, existing, pkgName, #nicknames spec)
              val () =
                case #documentation spec of
                  SOME _ => setPackageDocumentation (existing, #documentation spec)
                | NONE => ()
            in
              (existing, false)
            end
        | NONE =>
            let
              val created = makePackage (reg, {
                name = pkgName,
                nicknames = #nicknames spec,
                use = []
              })
              val () =
                case #documentation spec of
                  SOME _ => setPackageDocumentation (created, #documentation spec)
                | NONE => ()
            in
              (created, true)
            end

      fun lookupPkg reqName =
        case findPackage (reg, reqName) of
          SOME p => p
        | NONE =>
            raise PackageError {
              pkgName = SOME reqName,
              message = "defpackage " ^ pkgName ^ ": package not found: " ^ reqName
            }

      fun lookupSymFrom (fromPkgName, symName) =
        let
          val fromPkg = lookupPkg fromPkgName
        in
          case findSymbol (symName, fromPkg) of
            SOME (s, _) => s
          | NONE =>
              raise PackageError {
                pkgName = SOME fromPkgName,
                message = "defpackage " ^ pkgName ^ ": symbol " ^ symName ^
                          " not found in " ^ fromPkgName
              }
        end

      fun lookupFromClauses clauses =
        List.concat
          (List.map
            (fn (pname, snames) => List.map (fn sname => lookupSymFrom (pname, sname)) snames)
            clauses)

      fun applyClauses () =
        let
          (* 1. :shadow *)
          val () =
            if List.null (#shadows spec) then ()
            else shadow (reg, #shadows spec, pkg)
          (* 2. :shadowing-import-from *)
          val shImps = lookupFromClauses (#shadowingImportFrom spec)
          val () =
            if List.null shImps then ()
            else shadowingImport (reg, shImps, pkg)
          (* 3. :use *)
          val useNames =
            case #use spec of
              NONE => ["COMMON-LISP"]
            | SOME xs => xs
          val usePkgs = List.map lookupPkg useNames
          val () =
            if List.null usePkgs then ()
            else usePackageWith (reg, res, usePkgs, pkg)
          (* 4. :import-from *)
          val imps = lookupFromClauses (#importFrom spec)
          val () =
            if List.null imps then ()
            else importWith (reg, res, imps, pkg)
          (* 5. :intern *)
          val () = List.app (fn sname => ignore (intern (reg, sname, pkg))) (#interns spec)
          (* 6. :export *)
          val exportSyms =
            List.map (fn sname => #1 (intern (reg, sname, pkg))) (#exports spec)
          val () =
            if List.null exportSyms then ()
            else exportWith (reg, res, exportSyms, pkg)
          (* 7. :local-nicknames *)
          val () =
            List.app
              (fn (lnick, targetName) =>
                let
                  val targetPkg = lookupPkg targetName
                  val () = ensureAlive (pkg, "defpackage")
                  val () =
                    if lnick = "CL" orelse lnick = "COMMON-LISP" orelse lnick = "KEYWORD" then
                      raise PackageError {
                        pkgName = SOME pkgName,
                        message = "cannot use reserved name as package-local nickname: " ^ lnick
                      }
                    else ()
                in
                  #pln (pkgRep pkg) := StringMap.insert (!(#pln (pkgRep pkg)), lnick, targetPkg)
                end)
              (#localNicknames spec)
        in
          pkg
        end
    in
      applyClauses ()
      handle ex => (
        if createdFresh then ignore (deletePackageWith (reg, fn _ => ContinueAction, pkg))
        else ();
        raise ex
      )
    end

  fun defpackage (reg : registry, spec : defpackage_spec) : package =
    defpackageWith (reg, strictResolver, spec)

  fun packageLocalNicknames (reg : registry, p as Pkg r : package) : (string * package) list =
    let
      val () = ensureAlive (p, "packageLocalNicknames")
    in
      if not (plnEnabled reg) then []
      else StringMap.listItemsi (!(#pln r))
    end

  fun packageLocallyNicknamedByList (reg : registry, targetPkg : package) : package list =
    let
      val () = ensureAlive (targetPkg, "packageLocallyNicknamedByList")
    in
      if not (plnEnabled reg) then []
      else
        List.filter
          (fn Pkg r =>
            StringMap.foldli
              (fn (_, t, acc) => acc orelse packageEqual (t, targetPkg))
              false (!(#pln r)))
          (!(#allPkgs reg))
    end

  fun addPackageLocalNickname (reg : registry, localNick : string, targetPkg : package, inPkg as Pkg r : package) : unit =
    let
      val () = ensureAlive (targetPkg, "addPackageLocalNickname")
      val () = ensureAlive (inPkg, "addPackageLocalNickname")
      val () =
        if not (plnEnabled reg) then
          raise PackageError {
            pkgName = !(#name r),
            message = "package-local nicknames require --ext=pln"
          }
        else if localNick = "CL" orelse localNick = "COMMON-LISP" orelse localNick = "KEYWORD" then
          raise PackageError {
            pkgName = !(#name r),
            message = "cannot use reserved name as package-local nickname: " ^ localNick
          }
        else ()
    in
      #pln r := StringMap.insert (!(#pln r), localNick, targetPkg)
    end

  fun removePackageLocalNickname (reg : registry, localNick : string, inPkg as Pkg r : package) : bool =
    let
      val () = ensureAlive (inPkg, "removePackageLocalNickname")
      val () =
        if not (plnEnabled reg) then
          raise PackageError {
            pkgName = !(#name r),
            message = "package-local nicknames require --ext=pln"
          }
        else ()
    in
      case StringMap.find (!(#pln r), localNick) of
        NONE => false
      | SOME _ => (#pln r := StringMap.remove (!(#pln r), localNick); true)
    end
end
