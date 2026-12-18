(* Token-level Common Lisp syntax highlighter for the rlisp REPL
   (docs/plans/language/lisp.md, D13 and M29).

   Tokenizes interactive input with `ReplScan` and maps `,commands`, ANSI
   special operators and standard macros, `:keywords`, `T`/`NIL`, REPL
   history variables (`*`, `+`, `/`, `-`), numbers, strings, pathnames,
   characters, `;` and nested `#|...|#` comments, rainbow/matching
   parentheses, and incomplete/unterminated escapes onto Rune's shared
   `Color` palette via `ReplFront.styleOf`. *)
structure ReplHighlight =
struct
  structure Sc = ReplScan

  val specialAndMacroList : string list = [
    (* 25 ANSI special operators *)
    "BLOCK", "CATCH", "EVAL-WHEN", "FLET", "FUNCTION", "GO", "IF",
    "LABELS", "LET", "LET*", "LOAD-TIME-VALUE", "LOCALLY", "MACROLET",
    "MULTIPLE-VALUE-CALL", "MULTIPLE-VALUE-PROG1", "PROGN", "PROGV",
    "QUOTE", "RETURN-FROM", "SETQ", "SYMBOL-MACROLET", "TAGBODY", "THE",
    "THROW", "UNWIND-PROTECT",
    (* Standard definers, binding, control, condition, and iteration macros *)
    "LAMBDA", "DEFUN", "DEFMACRO", "DEFVAR", "DEFPARAMETER", "DEFCONSTANT",
    "DEFSTRUCT", "DEFCLASS", "DEFGENERIC", "DEFMETHOD", "DEFINE-CONDITION",
    "DEFPACKAGE", "IN-PACKAGE", "DEFTYPE", "DEFSETF", "DEFINE-SETF-EXPANDER",
    "DEFINE-MODIFY-MACRO", "DEFINE-METHOD-COMBINATION", "DEFINE-SYMBOL-MACRO",
    "DEFINE-COMPILER-MACRO", "DECLAIM", "PROCLAIM", "DECLARE",
    "COND", "CASE", "ECASE", "CCASE", "TYPECASE", "ETYPECASE", "CTYPECASE",
    "WHEN", "UNLESS", "AND", "OR", "PROG", "PROG*", "PROG1", "PROG2",
    "DO", "DO*", "DOLIST", "DOTIMES", "LOOP", "RETURN",
    "DESTRUCTURING-BIND", "MULTIPLE-VALUE-BIND", "MULTIPLE-VALUE-LIST",
    "MULTIPLE-VALUE-SETQ", "NTH-VALUE", "VALUES",
    "HANDLER-BIND", "HANDLER-CASE", "IGNORE-ERRORS", "RESTART-BIND",
    "RESTART-CASE", "WITH-SIMPLE-RESTART", "WITH-CONDITION-RESTARTS",
    "WITH-OPEN-FILE", "WITH-OPEN-STREAM", "WITH-OUTPUT-TO-STRING",
    "WITH-INPUT-FROM-STRING", "WITH-SLOTS", "WITH-ACCESSORS",
    "WITH-STANDARD-IO-SYNTAX", "WITH-COMPILATION-UNIT",
    "WITH-PACKAGE-ITERATOR", "WITH-HASH-TABLE-ITERATOR",
    "SETF", "PSETF", "PSETQ", "SHIFTF", "ROTATEF", "INCF", "DECF",
    "PUSH", "PUSHNEW", "POP", "REMF", "ASSERT", "CHECK-TYPE",
    "TRACE", "UNTRACE", "STEP", "TIME", "FORMATTER"
  ]

  val operatorList : string list = [
    "+", "-", "*", "/", "=", "/=", "<", ">", "<=", ">=",
    "1+", "1-", "EQ", "EQL", "EQUAL", "EQUALP", "NOT", "NULL",
    "CONS", "CAR", "CDR", "LIST", "APPEND", "APPLY", "FUNCALL"
  ]

  val replVarList : string list = [
    "*", "**", "***", "+", "++", "+++", "/", "//", "///", "-"
  ]

  fun upperStr (s : string) : string =
    String.map Char.toUpper s

  fun bareSymbolUpper (raw : string) : string =
    let
      val u = upperStr raw
      val n = String.size u
      fun findLastColon i =
        if i < 0 then NONE
        else if String.sub (u, i) = #":" then SOME i
        else findLastColon (i - 1)
    in
      case findLastColon (n - 1) of
        SOME idx => String.extract (u, idx + 1, NONE)
      | NONE => u
    end

  fun isKeywordForm (raw : string) : bool =
    let val u = bareSymbolUpper raw in
      List.exists (fn k => k = u) specialAndMacroList
    end

  fun isOperator (raw : string) : bool =
    let val u = bareSymbolUpper raw in
      List.exists (fn k => k = u) operatorList
    end

  fun isReplVar (raw : string) : bool =
    let val u = upperStr raw in
      List.exists (fn k => k = u) replVarList
    end

  fun isBoolSym (raw : string) : bool =
    let val u = bareSymbolUpper raw in
      u = "T" orelse u = "NIL"
    end

  fun pushSpan (a : int, b : int, role : string, acc : (int * int * Style.style) list)
               : (int * int * Style.style) list =
    if b <= a then acc
    else
      let val st = ReplFront.styleOf role in
        if st = Style.plain then acc
        else (a, b, st) :: acc
      end

  fun delimRole (depth : int) : string =
    if depth < 0 then "repl.bracket.bad"
    else
      case depth mod 4 of
        0 => "syn.punct"
      | 1 => "syn.type"
      | 2 => "syn.constructor"
      | _ => "syn.module"

  fun highlightCl (text : string, base : int, acc0 : (int * int * Style.style) list)
                  : (int * int * Style.style) list =
    let
      val (toks, errOpt) = Sc.scanTokensFrom (text, base)
      val totalLen = String.size text

      fun roleOf (tok : Sc.token) : string =
        case #kind tok of
          Sc.TokLParen => delimRole (#depth tok)
        | Sc.TokVecOpen => delimRole (#depth tok)
        | Sc.TokArrayOpen => delimRole (#depth tok)
        | Sc.TokRParen => delimRole (#depth tok)
        | Sc.TokDot => "syn.punct"
        | Sc.TokComment => "syn.comment"
        | Sc.TokString => "syn.string"
        | Sc.TokPathname => "syn.string"
        | Sc.TokChar => "syn.string"
        | Sc.TokNumber => "syn.number"
        | Sc.TokBitVec => "syn.number"
        | Sc.TokQuote => "syn.operator"
        | Sc.TokBackquote => "syn.operator"
        | Sc.TokUnquote => "syn.operator"
        | Sc.TokUnquoteSplicing => "syn.operator"
        | Sc.TokUnquoteNsplicing => "syn.operator"
        | Sc.TokDispatch => "syn.operator"
        | Sc.TokLabelDef => "syn.tyvar"
        | Sc.TokLabelRef => "syn.tyvar"
        | Sc.TokKeyword => "syn.type"
        | Sc.TokSymbol nm =>
            if isBoolSym nm then "syn.constructor"
            else if isKeywordForm nm then "syn.keyword"
            else if isReplVar nm then "repl.name"
            else if isOperator nm then "syn.operator"
            else "syn.ident"

      val acc1 =
        List.foldl (fn (tok, acc) => pushSpan (#start tok, #stop tok, roleOf tok, acc)) acc0 toks

      val acc2 =
        case errOpt of
          NONE => acc1
        | SOME (off, msg) =>
            if String.isSubstring "comment" msg orelse String.isSubstring "string" msg
               orelse String.isSubstring "pathname" msg
            then acc1
            else pushSpan (off, totalLen, "syn.error", acc1)
    in
      List.rev acc2
    end

  fun highlightCommand (text : string) : (int * int * Style.style) list =
    let
      val n = String.size text
      fun skipWs i = if i < n andalso Char.isSpace (String.sub (text, i)) then skipWs (i + 1) else i
      fun skipNonWs i = if i < n andalso not (Char.isSpace (String.sub (text, i))) then skipNonWs (i + 1) else i
      val cmdStart = skipWs 0
      val cmdStop = skipNonWs cmdStart
      val cmd = String.substring (text, cmdStart, cmdStop - cmdStart)
      val acc0 = pushSpan (cmdStart, cmdStop, "syn.keyword", [])
      fun scanArgs (i, acc) =
        let val s = skipWs i in
          if s >= n then List.rev acc
          else
            let
              val e = skipNonWs s
              val w = String.substring (text, s, e - s)
              val role =
                if String.isPrefix ":" w then "syn.type"
                else if String.isPrefix "\"" w then "syn.string"
                else if CharVector.all Char.isDigit w then "syn.number"
                else "syn.ident"
            in
              scanArgs (e, pushSpan (s, e, role, acc))
            end
        end
    in
      if Sc.commandTakesForm cmd then
        let val argStart = skipWs cmdStop in
          if argStart >= n then List.rev acc0
          else highlightCl (text, argStart, acc0)
        end
      else
        scanArgs (cmdStop, acc0)
    end

  fun highlight (_ : ReplSession.session) (text : string) : (int * int * Style.style) list =
    if String.size text = 0 then []
    else if Sc.isCommand text then highlightCommand text
    else highlightCl (text, 0, [])
end
