(* Implements: HS_TOKEN *)
structure HsToken :> HS_TOKEN =
struct
  datatype token =
      VARID of string | CONID of string
    | QVARID of string * string | QCONID of string * string
    | VARSYM of string | CONSYM of string
    | QVARSYM of string * string | QCONSYM of string * string
    | INTEGER of IntInf.int * string | FLOAT of string
    | CHAR of int * string | STRING of int list * string
    | LPAREN | RPAREN | COMMA | SEMI | LBRACKET | RBRACKET | BACKQUOTE | LBRACE | RBRACE
    | DOTDOT | COLON | DCOLON | EQUALS | BACKSLASH | BAR | LARROW | RARROW | AT | TILDE | DARROW
    | CASE | CLASS | DATA | DEFAULT | DERIVING | ELSE | IF | IMPORT | IN | INFIX
    | INFIXL | INFIXR | INSTANCE | LET | MODULE | NEWTYPE | OF | THEN | TYPE | WHERE | UNDERSCORE
    | DO of string option
    | FOREIGN | BANG
    | PREFIXMINUS
    | VLBRACE | VSEMI | VRBRACE
    | EOF

  datatype trivia = Whitespace | LineComment | BlockComment | Pragma | OverlappingPragma | OverlappablePragma
                  | OverlapsPragma | IncoherentPragma | ByteOrderMark

  type trivium = {kind : trivia, start : int, stop : int}

  type item = {token : token, start : int, stop : int, line : int, column : int, first : bool,
               trivia : trivium list}

  fun reservedId s =
    if size s < 2 then (if s = "_" then SOME UNDERSCORE else NONE)
    else
      case String.sub (s, 0) of
        #"c" => (case s of "case" => SOME CASE | "class" => SOME CLASS | _ => NONE)
      | #"d" =>
          (case s of
             "data" => SOME DATA | "default" => SOME DEFAULT | "deriving" => SOME DERIVING | "do" => SOME (DO NONE)
           | _ => NONE)
      | #"e" => if s = "else" then SOME ELSE else NONE
      | #"i" =>
          (case s of
             "if" => SOME IF | "import" => SOME IMPORT | "in" => SOME IN | "infix" => SOME INFIX
           | "infixl" => SOME INFIXL | "infixr" => SOME INFIXR | "instance" => SOME INSTANCE
           | _ => NONE)
      | #"l" => if s = "let" then SOME LET else NONE
      | #"m" => if s = "module" then SOME MODULE else NONE
      | #"n" => if s = "newtype" then SOME NEWTYPE else NONE
      | #"o" => if s = "of" then SOME OF else NONE
      | #"t" => (case s of "then" => SOME THEN | "type" => SOME TYPE | _ => NONE)
      | #"w" => if s = "where" then SOME WHERE else NONE
      | _ => NONE

  fun reservedOp s =
    case s of
      ".." => SOME DOTDOT | ":" => SOME COLON | "::" => SOME DCOLON
    | "=" => SOME EQUALS | "\\" => SOME BACKSLASH | "|" => SOME BAR
    | "<-" => SOME LARROW | "->" => SOME RARROW | "@" => SOME AT
    | "~" => SOME TILDE | "=>" => SOME DARROW
    | _ => NONE

  fun qual (m, s) = m ^ "." ^ s

  fun show t =
    case t of
      VARID s => s | CONID s => s
    | QVARID q => qual q | QCONID q => qual q
    | VARSYM s => s | CONSYM s => s
    | QVARSYM q => qual q | QCONSYM q => qual q
    | INTEGER (_, s) => s | FLOAT s => s
    | CHAR (_, s) => s | STRING (_, s) => s
    | LPAREN => "(" | RPAREN => ")" | COMMA => "," | SEMI => ";"
    | LBRACKET => "[" | RBRACKET => "]" | BACKQUOTE => "`"
    | LBRACE => "{" | RBRACE => "}"
    | DOTDOT => ".." | COLON => ":" | DCOLON => "::" | EQUALS => "="
    | BACKSLASH => "\\" | BAR => "|" | LARROW => "<-" | RARROW => "->"
    | AT => "@" | TILDE => "~" | DARROW => "=>"
    | CASE => "case" | CLASS => "class" | DATA => "data"
    | DEFAULT => "default" | DERIVING => "deriving" | DO NONE => "do" | DO (SOME m) => qual (m, "do")
    | ELSE => "else" | IF => "if" | IMPORT => "import" | IN => "in"
    | INFIX => "infix" | INFIXL => "infixl" | INFIXR => "infixr"
    | INSTANCE => "instance" | LET => "let" | MODULE => "module"
    | NEWTYPE => "newtype" | OF => "of" | THEN => "then" | TYPE => "type"
    | WHERE => "where" | UNDERSCORE => "_" | FOREIGN => "foreign" | BANG => "!" | PREFIXMINUS => "-"
    | VLBRACE => "{v" | VSEMI => "v;" | VRBRACE => "v}"
    | EOF => "<eof>"

  (* a long literal is cut, so that a message stays a line *)
  fun cut s = if size s > 40 then String.substring (s, 0, 37) ^ "..." else s

  (* a multiline string (MultilineStrings) by its first line *)
  fun firstLine s =
    case CharVector.findi (fn (_, c) => c = #"\n" orelse c = #"\r" orelse c = #"\012") s of
      SOME (k, _) => String.substring (s, 0, k) ^ "..."
    | NONE => s

  fun describe t =
    case t of
      VLBRACE => "the start of a layout block"
    | VSEMI => "a new line at the indentation of its layout block"
    | VRBRACE => "the end of a layout block"
    | EOF => "the end of the input"
    | STRING (_, s) => "the string " ^ cut (if String.isPrefix "\"\"\"" s then firstLine s else s)
    | INTEGER (_, s) => "the number " ^ cut s
    | FLOAT s => "the number " ^ cut s
    | CHAR (_, s) => "the character " ^ s
    | _ => "`" ^ show t ^ "`"

  fun plain t =
    case t of
      VLBRACE => LBRACE
    | VSEMI => SEMI
    | VRBRACE => RBRACE
    | _ => t

  fun floating s =
    let
      val negative = size s > 0 andalso String.sub (s, 0) = #"-"
      val body = String.translate (fn #"_" => "" | c => String.str c) (if negative then String.extract (s, 1, NONE) else s)
      val binary = size body > 1 andalso (String.sub (body, 1) = #"x" orelse String.sub (body, 1) = #"X")
      val digits = if binary then String.extract (body, 2, NONE) else body
      fun isExp c = if binary then c = #"p" orelse c = #"P" else c = #"e" orelse c = #"E"
      fun cut (str, p) =
        case CharVector.findi (fn (_, c) => p c) str of
          SOME (k, _) => (String.substring (str, 0, k), String.extract (str, k + 1, NONE))
        | NONE => (str, "")
      val (mant, ex) = cut (digits, isExp)
      val (whole, frac) = cut (mant, fn c => c = #".")
      fun digit c = if Char.isDigit c then Char.ord c - 48 else Char.ord (Char.toLower c) - 87
      fun num (base, str) =
        CharVector.foldl (fn (c, acc) => IntInf.+ (IntInf.* (acc, IntInf.fromInt base), IntInf.fromInt (digit c)))
                         (IntInf.fromInt 0) str
      val e =
        if ex = "" then IntInf.fromInt 0
        else
          case String.sub (ex, 0) of
            #"-" => IntInf.~ (num (10, String.extract (ex, 1, NONE)))
          | #"+" => num (10, String.extract (ex, 1, NONE))
          | _ => num (10, ex)
      val shift = IntInf.fromInt (size frac * (if binary then 4 else 1))
    in
      {negative = negative, mantissa = num (if binary then 16 else 10, whole ^ frac), exponent = IntInf.- (e, shift),
       binary = binary}
    end
end
