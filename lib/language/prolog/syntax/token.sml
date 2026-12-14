(* Implements: PL_TOKEN *)
structure PlToken :> PL_TOKEN =
struct
  datatype token =
      TokAtom of string * bool
    | TokVar of string
    | TokInt of IntInf.int
    | TokFloat of real
    | TokRat of IntInf.int * IntInf.int
    | TokDoubleQuoted of string
    | TokString of string
    | TokBackQuoted of string
    | TokOpenCT
    | TokOpen
    | TokClose
    | TokOpenList
    | TokCloseList
    | TokOpenCurlyCT
    | TokOpenCurly
    | TokCloseCurly
    | TokComma
    | TokBar
    | TokEnd
    | TokEof

  type located = {token : token, span : PlSource.span}

  fun realSame (a, b) =
    if Real.isNan a andalso Real.isNan b then true
    else Real.== (a, b) andalso Real.signBit a = Real.signBit b

  fun equal (a, b) =
    case (a, b) of
      (TokAtom (s1, q1), TokAtom (s2, q2)) => s1 = s2 andalso q1 = q2
    | (TokVar x, TokVar y) => x = y
    | (TokInt x, TokInt y) => x = y
    | (TokFloat x, TokFloat y) => realSame (x, y)
    | (TokRat (p1, q1), TokRat (p2, q2)) => p1 = p2 andalso q1 = q2
    | (TokDoubleQuoted x, TokDoubleQuoted y) => x = y
    | (TokString x, TokString y) => x = y
    | (TokBackQuoted x, TokBackQuoted y) => x = y
    | (TokOpenCT, TokOpenCT) => true
    | (TokOpen, TokOpen) => true
    | (TokClose, TokClose) => true
    | (TokOpenList, TokOpenList) => true
    | (TokCloseList, TokCloseList) => true
    | (TokOpenCurlyCT, TokOpenCurlyCT) => true
    | (TokOpenCurly, TokOpenCurly) => true
    | (TokCloseCurly, TokCloseCurly) => true
    | (TokComma, TokComma) => true
    | (TokBar, TokBar) => true
    | (TokEnd, TokEnd) => true
    | (TokEof, TokEof) => true
    | _ => false

  fun showIntInf z =
    if IntInf.< (z, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ z)
    else IntInf.toString z

  fun show tok =
    case tok of
      TokAtom (s, false) => "Atom(" ^ s ^ ")"
    | TokAtom (s, true) => "QuotedAtom('" ^ s ^ "')"
    | TokVar s => "Var(" ^ s ^ ")"
    | TokInt z => "Int(" ^ showIntInf z ^ ")"
    | TokFloat r => "Float(" ^ Real.toString r ^ ")"
    | TokRat (p, q) => "Rat(" ^ showIntInf p ^ "r" ^ showIntInf q ^ ")"
    | TokDoubleQuoted s => "DoubleQuoted(\"" ^ s ^ "\")"
    | TokString s => "String(\"" ^ s ^ "\")"
    | TokBackQuoted s => "BackQuoted(`" ^ s ^ "`)"
    | TokOpenCT => "OpenCT"
    | TokOpen => "Open"
    | TokClose => "Close"
    | TokOpenList => "OpenList"
    | TokCloseList => "CloseList"
    | TokOpenCurlyCT => "OpenCurlyCT"
    | TokOpenCurly => "OpenCurly"
    | TokCloseCurly => "CloseCurly"
    | TokComma => "Comma"
    | TokBar => "Bar"
    | TokEnd => "End"
    | TokEof => "Eof"

  fun describe tok =
    case tok of
      TokAtom (s, false) => "atom `" ^ s ^ "`"
    | TokAtom (s, true) => "quoted atom `'" ^ s ^ "'`"
    | TokVar s => "variable `" ^ s ^ "`"
    | TokInt z => "integer `" ^ showIntInf z ^ "`"
    | TokFloat r => "float `" ^ Real.toString r ^ "`"
    | TokRat (p, q) => "rational `" ^ showIntInf p ^ "r" ^ showIntInf q ^ "`"
    | TokDoubleQuoted _ => "double-quoted literal"
    | TokString _ => "string literal"
    | TokBackQuoted _ => "back-quoted literal"
    | TokOpenCT => "`(`"
    | TokOpen => "`(`"
    | TokClose => "`)`"
    | TokOpenList => "`[`"
    | TokCloseList => "`]`"
    | TokOpenCurlyCT => "`{`"
    | TokOpenCurly => "`{`"
    | TokCloseCurly => "`}`"
    | TokComma => "`,`"
    | TokBar => "`|`"
    | TokEnd => "full stop `.`"
    | TokEof => "end of input"
end
