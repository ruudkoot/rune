(* Complete FlatZinc 2.0 lexer, parser, CP-SAT flattener, and solution checker.

   Implements: FLATZINC *)
structure FlatZinc :> FLATZINC =
struct
  structure E = CpSatError
  structure L = CpSatLimits
  structure M = CpModel
  structure S = CpSolver

  val zero : IntInf.int = IntInf.fromInt 0
  val one : IntInf.int = IntInf.fromInt 1
  val defaultIntLo : IntInf.int = IntInf.fromInt ~1000000000
  val defaultIntHi : IntInf.int = IntInf.fromInt 1000000000
  val maxNestingDepth : int = 64

  (* ---- AST Types ---- *)

  datatype fz_domain =
      DomBool
    | DomAllInt
    | DomIntRange of IntInf.int * IntInf.int
    | DomIntSet of IntInf.int list
    | DomFloat
    | DomFloatRange of real * real
    | DomSetOf of fz_domain

  datatype expr =
      EBool of bool
    | EInt of IntInf.int
    | EFloat of real
    | EString of string
    | ESetRange of IntInf.int * IntInf.int
    | ESetLit of IntInf.int list
    | EIdent of string
    | EArrayAccess of string * IntInf.int
    | EArrayLit of expr list

  datatype ann =
      AnnAtom of string
    | AnnCall of string * ann list
    | AnnExpr of expr
    | AnnArray of ann list

  type pred_decl = {
    name : string,
    params : (string * string) list
  }

  type par_decl = {
    name : string,
    ty : string,
    indexRange : (IntInf.int * IntInf.int) option,
    value : expr
  }

  type var_decl = {
    name : string,
    domain : fz_domain,
    isArray : bool,
    indexRange : (IntInf.int * IntInf.int) option,
    annotations : ann list,
    rhs : expr option
  }

  type constraint_decl = {
    name : string,
    args : expr list,
    annotations : ann list
  }

  datatype solve_goal =
      Satisfy
    | Minimize of expr
    | Maximize of expr

  type solve_decl = {
    goal : solve_goal,
    annotations : ann list
  }

  type model = {
    predicates : pred_decl list,
    parameters : par_decl list,
    variables : var_decl list,
    constraints : constraint_decl list,
    solve : solve_decl
  }

  datatype sol_val =
      SolBool of bool
    | SolInt of IntInf.int
    | SolIntSet of IntInf.int list

  type set_var_rep = {
    elems : IntInf.int vector,
    lits : M.lit vector
  }

  datatype flat_binding =
      FVar of int * bool
    | FConst of IntInf.int * bool
    | FSet of set_var_rep

  type flattened = {
    model : M.t,
    bindings : (string * flat_binding) list
  }

  type solution = {
    status : S.status,
    values : (string * sol_val) list,
    objectiveValue : real option,
    cpResponse : S.response
  }

  (* ---- Internal OrdMap / OrdSet Helpers ---- *)

  structure InfOrd =
  struct
    type ord_key = IntInf.int
    val compare = IntInf.compare
  end
  structure InfMap = OrdMapFn (InfOrd)
  structure InfSet = OrdSetFn (InfOrd)

  structure VarValOrd =
  struct
    type ord_key = int * IntInf.int
    fun compare ((v1, x1), (v2, x2)) =
      case Int.compare (v1, v2) of
        EQUAL => IntInf.compare (x1, x2)
      | ord => ord
  end
  structure VarValMap = OrdMapFn (VarValOrd)

  structure PairIntOrd =
  struct
    type ord_key = int * int
    fun compare ((a1, b1), (a2, b2)) =
      case Int.compare (a1, a2) of
        EQUAL => Int.compare (b1, b2)
      | ord => ord
  end
  structure PairIntMap = OrdMapFn (PairIntOrd)

  fun fmtInt (n : IntInf.int) : string =
    if IntInf.< (n, zero) then "-" ^ IntInf.toString (IntInf.~ n)
    else IntInf.toString n

  fun sortUniqueInf (xs : IntInf.int list) : IntInf.int list =
    ListSort.sortUnique IntInf.compare xs

  fun expandRange (lim : L.t, lo : IntInf.int, hi : IntInf.int) : IntInf.int list =
    if IntInf.> (lo, hi) then []
    else
      let
        val span = IntInf.+ (IntInf.- (hi, lo), one)
        val cap = IntInf.fromInt (Int.max (1024, #maxBoolLiterals lim))
      in
        if IntInf.> (span, cap) then
          E.fail (E.LimitExceeded,
            "FlatZinc integer range " ^ fmtInt lo ^ ".." ^ fmtInt hi ^ " exceeds maxBoolLiterals")
        else
          let
            fun go (cur, acc) =
              if IntInf.> (cur, hi) then List.rev acc
              else go (IntInf.+ (cur, one), cur :: acc)
          in go (lo, []) end
      end

  fun domainToFd (dom : fz_domain) : FdDomain.t =
    case dom of
      DomBool => FdDomain.interval (FdDomain.Finite zero, FdDomain.Finite one)
    | DomAllInt => FdDomain.interval (FdDomain.Finite defaultIntLo, FdDomain.Finite defaultIntHi)
    | DomIntRange (lo, hi) => FdDomain.interval (FdDomain.Finite lo, FdDomain.Finite hi)
    | DomIntSet vs => FdDomain.fromList vs
    | DomFloat => E.fail (E.InvalidDomain, "FlatZinc float variables are not supported by CP-SAT")
    | DomFloatRange _ => E.fail (E.InvalidDomain, "FlatZinc float variables are not supported by CP-SAT")
    | DomSetOf _ => E.fail (E.InvalidDomain, "expected scalar domain, got set domain")

  fun setDomainUniverse (lim : L.t, dom : fz_domain) : IntInf.int list =
    case dom of
      DomBool => [zero, one]
    | DomIntRange (lo, hi) => expandRange (lim, lo, hi)
    | DomIntSet vs => sortUniqueInf vs
    | DomAllInt => E.fail (E.InvalidDomain, "FlatZinc unbounded 'var set of int' is not supported")
    | _ => E.fail (E.InvalidDomain, "FlatZinc unsupported set element domain")

  (* ======================================================================
     1. FlatZinc 2.0 Lexer
     ====================================================================== *)

  datatype token =
      TIdent of string
    | TInt of IntInf.int
    | TFloat of real
    | TString of string
    | TDotDot
    | TColonColon
    | TColon
    | TSemi
    | TComma
    | TEq
    | TLParen
    | TRParen
    | TLBrack
    | TRBrack
    | TLBrace
    | TRBrace
    | TEof

  fun tokToString t =
    case t of
      TIdent s => "identifier '" ^ s ^ "'"
    | TInt n => "integer " ^ fmtInt n
    | TFloat r => "float " ^ Real.toString r
    | TString s => "string \"" ^ s ^ "\""
    | TDotDot => "'..'"
    | TColonColon => "'::'"
    | TColon => "':'"
    | TSemi => "';'"
    | TComma => "','"
    | TEq => "'='"
    | TLParen => "'('"
    | TRParen => "')'"
    | TLBrack => "'['"
    | TRBrack => "']'"
    | TLBrace => "'{'"
    | TRBrace => "'}'"
    | TEof => "end of input"

  fun isIdentStart (c : char) : bool =
    Char.isAlpha c orelse c = #"_"

  fun isIdentCont (c : char) : bool =
    Char.isAlphaNum c orelse c = #"_"

  fun isHexDigit (c : char) : bool =
    Char.isDigit c orelse (c >= #"a" andalso c <= #"f") orelse (c >= #"A" andalso c <= #"F")

  fun hexVal (c : char) : IntInf.int =
    if Char.isDigit c then IntInf.fromInt (Char.ord c - Char.ord #"0")
    else if c >= #"a" andalso c <= #"f" then IntInf.fromInt (10 + Char.ord c - Char.ord #"a")
    else IntInf.fromInt (10 + Char.ord c - Char.ord #"A")

  fun lex (lim : L.t) (src : string) : (token * int) vector =
    let
      val len = String.size src
      val () =
        if IntInf.> (IntInf.fromInt len, #maxBytes lim) then
          E.fail (E.LimitExceeded, "FlatZinc source size exceeds maxBytes")
        else ()
      val maxTokens = Int.max (4096, (#maxVars lim + #maxConstraints lim) * 32)

      fun chAt i = String.sub (src, i)

      fun skipLine (i, line) =
        if i >= len then (i, line)
        else if chAt i = #"\n" then (i + 1, line + 1)
        else skipLine (i + 1, line)

      fun skipWs (i, line) =
        if i >= len then (i, line)
        else
          let val c = chAt i
          in
            if c = #"\n" then skipWs (i + 1, line + 1)
            else if Char.isSpace c then skipWs (i + 1, line)
            else if c = #"%" then skipWs (skipLine (i + 1, line))
            else (i, line)
          end

      fun lexString (i, line, buf) =
        if i >= len then
          E.fail (E.CodecError, "FlatZinc line " ^ Int.toString line ^ ": unterminated string literal")
        else
          let val c = chAt i
          in
            if c = #"\"" then (CharBuf.toString buf, i + 1, line)
            else if c = #"\\" then
              if i + 1 >= len then
                E.fail (E.CodecError, "FlatZinc line " ^ Int.toString line ^ ": truncated escape in string")
              else
                let
                  val e = chAt (i + 1)
                  val out =
                    case e of
                      #"n" => #"\n"
                    | #"t" => #"\t"
                    | #"r" => #"\r"
                    | #"\"" => #"\""
                    | #"\\" => #"\\"
                    | _ => e
                in
                  CharBuf.pushChar (buf, out);
                  lexString (i + 2, line, buf)
                end
            else if c = #"\n" then
              E.fail (E.CodecError, "FlatZinc line " ^ Int.toString line ^ ": newline inside string literal")
            else
              (CharBuf.pushChar (buf, c); lexString (i + 1, line, buf))
          end

      fun lexNumber (startI, line) : token * int =
        let
          val (neg, i0) =
            if chAt startI = #"-" then (true, startI + 1)
            else if chAt startI = #"+" then (false, startI + 1)
            else (false, startI)
          val () =
            if i0 >= len orelse not (Char.isDigit (chAt i0)) then
              E.fail (E.CodecError, "FlatZinc line " ^ Int.toString line ^ ": expected digit after sign")
            else ()
        in
          if chAt i0 = #"0" andalso i0 + 1 < len andalso (chAt (i0 + 1) = #"x" orelse chAt (i0 + 1) = #"X") then
            let
              fun scanHex (j, acc, cnt) =
                if j < len andalso isHexDigit (chAt j) then
                  scanHex (j + 1, IntInf.+ (IntInf.* (acc, IntInf.fromInt 16), hexVal (chAt j)), cnt + 1)
                else (j, acc, cnt)
              val (jEnd, mag, cnt) = scanHex (i0 + 2, zero, 0)
            in
              if cnt = 0 then
                E.fail (E.CodecError, "FlatZinc line " ^ Int.toString line ^ ": empty hex integer literal")
              else (TInt (if neg then IntInf.~ mag else mag), jEnd)
            end
          else if chAt i0 = #"0" andalso i0 + 1 < len andalso (chAt (i0 + 1) = #"o" orelse chAt (i0 + 1) = #"O") then
            let
              fun scanOct (j, acc, cnt) =
                if j < len andalso chAt j >= #"0" andalso chAt j <= #"7" then
                  scanOct (j + 1,
                    IntInf.+ (IntInf.* (acc, IntInf.fromInt 8),
                              IntInf.fromInt (Char.ord (chAt j) - Char.ord #"0")),
                    cnt + 1)
                else (j, acc, cnt)
              val (jEnd, mag, cnt) = scanOct (i0 + 2, zero, 0)
            in
              if cnt = 0 then
                E.fail (E.CodecError, "FlatZinc line " ^ Int.toString line ^ ": empty octal integer literal")
              else (TInt (if neg then IntInf.~ mag else mag), jEnd)
            end
          else
            let
              fun scanDigits (j, acc) =
                if j < len andalso Char.isDigit (chAt j) then
                  scanDigits (j + 1,
                    IntInf.+ (IntInf.* (acc, IntInf.fromInt 10),
                              IntInf.fromInt (Char.ord (chAt j) - Char.ord #"0")))
                else (j, acc)
              val (j1, intMag) = scanDigits (i0, zero)
              val isFrac =
                j1 < len andalso chAt j1 = #"." andalso not (j1 + 1 < len andalso chAt (j1 + 1) = #".")
              val isExp =
                j1 < len andalso (chAt j1 = #"e" orelse chAt j1 = #"E")
            in
              if not isFrac andalso not isExp then
                (TInt (if neg then IntInf.~ intMag else intMag), j1)
              else
                let
                  val j2 =
                    if isFrac then
                      let
                        fun skipD j = if j < len andalso Char.isDigit (chAt j) then skipD (j + 1) else j
                      in skipD (j1 + 1) end
                    else j1
                  val j3 =
                    if j2 < len andalso (chAt j2 = #"e" orelse chAt j2 = #"E") then
                      let
                        val jSign =
                          if j2 + 1 < len andalso (chAt (j2 + 1) = #"+" orelse chAt (j2 + 1) = #"-") then
                            j2 + 2
                          else j2 + 1
                        fun skipD j = if j < len andalso Char.isDigit (chAt j) then skipD (j + 1) else j
                      in skipD jSign end
                    else j2
                  val raw = String.substring (src, startI, j3 - startI)
                  val smlStr = String.map (fn #"-" => #"~" | c => c) raw
                in
                  case Real.fromString smlStr of
                    SOME r =>
                      if Real.isFinite r then (TFloat r, j3)
                      else E.fail (E.CodecError, "FlatZinc line " ^ Int.toString line ^ ": non-finite float '" ^ raw ^ "'")
                  | NONE =>
                      E.fail (E.CodecError, "FlatZinc line " ^ Int.toString line ^ ": malformed float '" ^ raw ^ "'")
                end
            end
        end

      fun scanAll (i, line, cnt, acc) =
        let
          val (i1, line1) = skipWs (i, line)
        in
          if i1 >= len then
            Vector.fromList (List.rev ((TEof, line1) :: acc))
          else if cnt >= maxTokens then
            E.fail (E.LimitExceeded, "FlatZinc token count exceeds resource limits")
          else
            let val c = chAt i1
            in
              if isIdentStart c then
                let
                  fun scanId j = if j < len andalso isIdentCont (chAt j) then scanId (j + 1) else j
                  val jEnd = scanId (i1 + 1)
                  val id = String.substring (src, i1, jEnd - i1)
                in
                  scanAll (jEnd, line1, cnt + 1, (TIdent id, line1) :: acc)
                end
              else if Char.isDigit c orelse c = #"-" orelse c = #"+" then
                let val (tok, jEnd) = lexNumber (i1, line1)
                in scanAll (jEnd, line1, cnt + 1, (tok, line1) :: acc) end
              else if c = #"\"" then
                let val (s, jEnd, line2) = lexString (i1 + 1, line1, CharBuf.new 16)
                in scanAll (jEnd, line2, cnt + 1, (TString s, line1) :: acc) end
              else if c = #"." andalso i1 + 1 < len andalso chAt (i1 + 1) = #"." then
                scanAll (i1 + 2, line1, cnt + 1, (TDotDot, line1) :: acc)
              else if c = #":" andalso i1 + 1 < len andalso chAt (i1 + 1) = #":" then
                scanAll (i1 + 2, line1, cnt + 1, (TColonColon, line1) :: acc)
              else if c = #":" then scanAll (i1 + 1, line1, cnt + 1, (TColon, line1) :: acc)
              else if c = #";" then scanAll (i1 + 1, line1, cnt + 1, (TSemi, line1) :: acc)
              else if c = #"," then scanAll (i1 + 1, line1, cnt + 1, (TComma, line1) :: acc)
              else if c = #"=" then scanAll (i1 + 1, line1, cnt + 1, (TEq, line1) :: acc)
              else if c = #"(" then scanAll (i1 + 1, line1, cnt + 1, (TLParen, line1) :: acc)
              else if c = #")" then scanAll (i1 + 1, line1, cnt + 1, (TRParen, line1) :: acc)
              else if c = #"[" then scanAll (i1 + 1, line1, cnt + 1, (TLBrack, line1) :: acc)
              else if c = #"]" then scanAll (i1 + 1, line1, cnt + 1, (TRBrack, line1) :: acc)
              else if c = #"{" then scanAll (i1 + 1, line1, cnt + 1, (TLBrace, line1) :: acc)
              else if c = #"}" then scanAll (i1 + 1, line1, cnt + 1, (TRBrace, line1) :: acc)
              else
                E.fail (E.CodecError,
                  "FlatZinc line " ^ Int.toString line1 ^ ": unexpected character '" ^ Char.toString c ^ "'")
            end
        end
    in
      scanAll (0, 1, 0, [])
    end

  (* ======================================================================
     2. FlatZinc 2.0 Recursive-Descent Parser
     ====================================================================== *)

  fun parse (lim : L.t) (src : string) : model =
    let
      val () = L.validate lim
      val toks = lex lim src
      val nToks = Vector.length toks
      val posR = ref 0

      fun cur () : token * int =
        if !posR < nToks then Vector.sub (toks, !posR)
        else Vector.sub (toks, nToks - 1)

      fun peekTok () : token = #1 (cur ())
      fun curLine () : int = #2 (cur ())

      fun peekAt (k : int) : token =
        let val p = !posR + k
        in if p < nToks then #1 (Vector.sub (toks, p)) else TEof end

      fun advance () : token =
        let val (t, _) = cur ()
        in if !posR + 1 < nToks then posR := !posR + 1 else (); t end

      fun syntaxErr (msg : string) : 'a =
        E.fail (E.CodecError,
          "FlatZinc line " ^ Int.toString (curLine ()) ^ ": " ^ msg ^ " (near " ^ tokToString (peekTok ()) ^ ")")

      fun expectTok (want : token) : unit =
        let val got = peekTok ()
        in
          case (want, got) of
            (TDotDot, TDotDot) => ignore (advance ())
          | (TColonColon, TColonColon) => ignore (advance ())
          | (TColon, TColon) => ignore (advance ())
          | (TSemi, TSemi) => ignore (advance ())
          | (TComma, TComma) => ignore (advance ())
          | (TEq, TEq) => ignore (advance ())
          | (TLParen, TLParen) => ignore (advance ())
          | (TRParen, TRParen) => ignore (advance ())
          | (TLBrack, TLBrack) => ignore (advance ())
          | (TRBrack, TRBrack) => ignore (advance ())
          | (TLBrace, TLBrace) => ignore (advance ())
          | (TRBrace, TRBrace) => ignore (advance ())
          | _ => syntaxErr ("expected " ^ tokToString want)
        end

      fun expectKw (kw : string) : unit =
        case peekTok () of
          TIdent s => if s = kw then ignore (advance ()) else syntaxErr ("expected keyword '" ^ kw ^ "'")
        | _ => syntaxErr ("expected keyword '" ^ kw ^ "'")

      fun expectIdent () : string =
        case peekTok () of
          TIdent s => (ignore (advance ()); s)
        | _ => syntaxErr "expected identifier"

      fun expectInt () : IntInf.int =
        case peekTok () of
          TInt n => (ignore (advance ()); n)
        | _ => syntaxErr "expected integer literal"

      fun parseIntSetElems () : IntInf.int list =
        let
          val () = expectTok TLBrace
          fun loop acc =
            case peekTok () of
              TRBrace => (ignore (advance ()); List.rev acc)
            | _ =>
                let val n = expectInt ()
                in
                  case peekTok () of
                    TComma => (ignore (advance ()); loop (n :: acc))
                  | TRBrace => (ignore (advance ()); List.rev (n :: acc))
                  | _ => syntaxErr "expected ',' or '}' in integer set literal"
                end
        in
          loop []
        end

      fun parseBasicDomain () : fz_domain =
        case peekTok () of
          TIdent "bool" => (ignore (advance ()); DomBool)
        | TIdent "int" => (ignore (advance ()); DomAllInt)
        | TIdent "float" => (ignore (advance ()); DomFloat)
        | TIdent "set" =>
            (ignore (advance ());
             expectKw "of";
             DomSetOf (parseBasicDomain ()))
        | TInt lo =>
            (ignore (advance ());
             expectTok TDotDot;
             let val hi = expectInt () in DomIntRange (lo, hi) end)
        | TFloat lo =>
            (ignore (advance ());
             expectTok TDotDot;
             case peekTok () of
               TFloat hi => (ignore (advance ()); DomFloatRange (lo, hi))
             | TInt hi => (ignore (advance ()); DomFloatRange (lo, Rational.toReal (Rational.fromIntInf hi)))
             | _ => syntaxErr "expected float upper bound")
        | TLBrace => DomIntSet (parseIntSetElems ())
        | _ => syntaxErr "expected FlatZinc type or domain"

      fun parseIndexRange () : (IntInf.int * IntInf.int) option =
        (expectTok TLBrack;
         let
           val res =
             case peekTok () of
               TIdent "int" => (ignore (advance ()); NONE)
             | TInt lo =>
                 (ignore (advance ());
                  expectTok TDotDot;
                  SOME (lo, expectInt ()))
             | _ => syntaxErr "expected array index range"
           val () = expectTok TRBrack
         in res end)

      fun parseExpr (depth : int) : expr =
        if depth > maxNestingDepth then
          E.fail (E.LimitExceeded, "FlatZinc expression nesting depth exceeded")
        else
          case peekTok () of
            TIdent "true" => (ignore (advance ()); EBool true)
          | TIdent "false" => (ignore (advance ()); EBool false)
          | TString s => (ignore (advance ()); EString s)
          | TFloat r => (ignore (advance ()); EFloat r)
          | TInt n =>
              (ignore (advance ());
               case peekTok () of
                 TDotDot =>
                   (ignore (advance ());
                    ESetRange (n, expectInt ()))
               | _ => EInt n)
          | TLBrace => ESetLit (parseIntSetElems ())
          | TLBrack =>
              let
                val () = ignore (advance ())
                fun loop acc =
                  case peekTok () of
                    TRBrack => (ignore (advance ()); EArrayLit (List.rev acc))
                  | _ =>
                      let val e = parseExpr (depth + 1)
                      in
                        case peekTok () of
                          TComma => (ignore (advance ()); loop (e :: acc))
                        | TRBrack => (ignore (advance ()); EArrayLit (List.rev (e :: acc)))
                        | _ => syntaxErr "expected ',' or ']' in array literal"
                      end
              in loop [] end
          | TIdent id =>
              (ignore (advance ());
               case peekTok () of
                 TLBrack =>
                   (ignore (advance ());
                    let
                      val idx = expectInt ()
                      val () = expectTok TRBrack
                    in EArrayAccess (id, idx) end)
               | _ => EIdent id)
          | _ => syntaxErr "expected FlatZinc expression"

      fun parseAnnArg (depth : int) : ann =
        if depth > maxNestingDepth then
          E.fail (E.LimitExceeded, "FlatZinc annotation nesting depth exceeded")
        else
          case peekTok () of
            TLBrack =>
              let
                val () = ignore (advance ())
                fun loop acc =
                  case peekTok () of
                    TRBrack => (ignore (advance ()); AnnArray (List.rev acc))
                  | _ =>
                      let val a = parseAnnArg (depth + 1)
                      in
                        case peekTok () of
                          TComma => (ignore (advance ()); loop (a :: acc))
                        | TRBrack => (ignore (advance ()); AnnArray (List.rev (a :: acc)))
                        | _ => syntaxErr "expected ',' or ']' in annotation array"
                      end
              in loop [] end
          | TIdent id =>
              (case peekAt 1 of
                 TLParen => parseAnnCall (depth + 1)
               | TLBrack => AnnExpr (parseExpr (depth + 1))
               | _ =>
                   if id = "true" orelse id = "false" then AnnExpr (parseExpr (depth + 1))
                   else (ignore (advance ()); AnnAtom id))
          | _ => AnnExpr (parseExpr (depth + 1))

      and parseAnnCall (depth : int) : ann =
        if depth > maxNestingDepth then
          E.fail (E.LimitExceeded, "FlatZinc annotation nesting depth exceeded")
        else
          let
            val id = expectIdent ()
          in
            case peekTok () of
              TLParen =>
                let
                  val () = ignore (advance ())
                  fun loop acc =
                    case peekTok () of
                      TRParen => (ignore (advance ()); AnnCall (id, List.rev acc))
                    | _ =>
                        let val a = parseAnnArg (depth + 1)
                        in
                          case peekTok () of
                            TComma => (ignore (advance ()); loop (a :: acc))
                          | TRParen => (ignore (advance ()); AnnCall (id, List.rev (a :: acc)))
                          | _ => syntaxErr "expected ',' or ')' in annotation arguments"
                        end
                in loop [] end
            | _ => AnnAtom id
          end

      fun parseAnnotations () : ann list =
        let
          fun loop acc =
            case peekTok () of
              TColonColon => (ignore (advance ()); loop (parseAnnCall 0 :: acc))
            | _ => List.rev acc
        in loop [] end

      (* Parse a type text string inside a `predicate` or `annotation` header. *)
      fun parseHeaderTypeText () : string =
        let
          val buf = CharBuf.new 24
          fun loop depth =
            case peekTok () of
              TColon => if depth = 0 then CharBuf.toString buf else (ignore (advance ()); CharBuf.pushString (buf, ":"); loop depth)
            | TEof => syntaxErr "unexpected EOF in predicate parameter type"
            | TSemi => syntaxErr "unexpected ';' in predicate parameter type"
            | t =>
                let
                  val () = ignore (advance ())
                  val s =
                    case t of
                      TIdent x => x ^ " "
                    | TInt n => fmtInt n
                    | TFloat r => Real.toString r
                    | TDotDot => ".."
                    | TLBrack => "["
                    | TRBrack => "] "
                    | TLBrace => "{"
                    | TRBrace => "} "
                    | TComma => ","
                    | _ => ""
                  val d' =
                    case t of
                      TLBrack => depth + 1
                    | TRBrack => Int.max (0, depth - 1)
                    | _ => depth
                in
                  CharBuf.pushString (buf, s);
                  loop d'
                end
        in loop 0 end

      fun parsePredicate () : pred_decl =
        let
          val () = expectKw "predicate"
          val name = expectIdent ()
          val () = expectTok TLParen
          fun parseParams acc =
            case peekTok () of
              TRParen => (ignore (advance ()); List.rev acc)
            | _ =>
                let
                  val tyStr = parseHeaderTypeText ()
                  val () = expectTok TColon
                  val pName = expectIdent ()
                in
                  case peekTok () of
                    TComma => (ignore (advance ()); parseParams ((tyStr, pName) :: acc))
                  | TRParen => (ignore (advance ()); List.rev ((tyStr, pName) :: acc))
                  | _ => syntaxErr "expected ',' or ')' in predicate declaration"
                end
          val params = parseParams []
          val () = expectTok TSemi
        in
          {name = name, params = params}
        end

      fun skipAnnotationDecl () : unit =
        let
          fun loop () =
            case advance () of
              TSemi => ()
            | TEof => syntaxErr "unterminated annotation declaration"
            | _ => loop ()
        in loop () end

      fun domainToTypeTag (d : fz_domain) : string =
        case d of
          DomBool => "bool"
        | DomAllInt => "int"
        | DomIntRange _ => "int"
        | DomIntSet _ => "int"
        | DomFloat => "float"
        | DomFloatRange _ => "float"
        | DomSetOf _ => "set of int"

      val predsR = ref ([] : pred_decl list)
      val parsR = ref ([] : par_decl list)
      val varsR = ref ([] : var_decl list)
      val consR = ref ([] : constraint_decl list)
      val solveR = ref (NONE : solve_decl option)
      val nVarsR = ref 0
      val nConsR = ref 0

      fun parseConstraint () : unit =
        let
          val () = expectKw "constraint"
          val name = expectIdent ()
          val () = expectTok TLParen
          fun parseArgs acc =
            case peekTok () of
              TRParen => (ignore (advance ()); List.rev acc)
            | _ =>
                let val e = parseExpr 0
                in
                  case peekTok () of
                    TComma => (ignore (advance ()); parseArgs (e :: acc))
                  | TRParen => (ignore (advance ()); List.rev (e :: acc))
                  | _ => syntaxErr "expected ',' or ')' in constraint arguments"
                end
          val args = parseArgs []
          val anns = parseAnnotations ()
          val () = expectTok TSemi
          val () = nConsR := !nConsR + 1
          val () =
            if !nConsR > #maxConstraints lim then
              E.fail (E.LimitExceeded, "FlatZinc constraint count exceeds maxConstraints")
            else ()
        in
          consR := {name = name, args = args, annotations = anns} :: !consR
        end

      fun parseSolve () : unit =
        let
          val () = expectKw "solve"
          val anns = parseAnnotations ()
          val goal =
            case peekTok () of
              TIdent "satisfy" => (ignore (advance ()); Satisfy)
            | TIdent "minimize" => (ignore (advance ()); Minimize (parseExpr 0))
            | TIdent "maximize" => (ignore (advance ()); Maximize (parseExpr 0))
            | _ => syntaxErr "expected 'satisfy', 'minimize', or 'maximize'"
          val () = expectTok TSemi
        in
          case !solveR of
            SOME _ => syntaxErr "duplicate 'solve' item"
          | NONE => solveR := SOME {goal = goal, annotations = anns}
        end

      fun parseScalarVar () : unit =
        let
          val () = expectKw "var"
          val dom = parseBasicDomain ()
          val () = expectTok TColon
          val name = expectIdent ()
          val anns = parseAnnotations ()
          val rhs =
            case peekTok () of
              TEq => (ignore (advance ()); SOME (parseExpr 0))
            | _ => NONE
          val () = expectTok TSemi
          val () = nVarsR := !nVarsR + 1
          val () =
            if !nVarsR > #maxVars lim then
              E.fail (E.LimitExceeded, "FlatZinc variable count exceeds maxVars")
            else ()
        in
          varsR := {name = name, domain = dom, isArray = false,
                    indexRange = NONE, annotations = anns, rhs = rhs} :: !varsR
        end

      fun parseScalarPar () : unit =
        let
          val dom = parseBasicDomain ()
          val () = expectTok TColon
          val name = expectIdent ()
          val () = expectTok TEq
          val value = parseExpr 0
          val () = expectTok TSemi
        in
          parsR := {name = name, ty = domainToTypeTag dom, indexRange = NONE, value = value} :: !parsR
        end

      fun parseArrayDecl () : unit =
        let
          val () = expectKw "array"
          val idxRange = parseIndexRange ()
          val () = expectKw "of"
        in
          case peekTok () of
            TIdent "var" =>
              let
                val () = ignore (advance ())
                val dom = parseBasicDomain ()
                val () = expectTok TColon
                val name = expectIdent ()
                val anns = parseAnnotations ()
                val rhs =
                  case peekTok () of
                    TEq => (ignore (advance ()); SOME (parseExpr 0))
                  | _ => NONE
                val () = expectTok TSemi
                val () = nVarsR := !nVarsR + 1
                val () =
                  if !nVarsR > #maxVars lim then
                    E.fail (E.LimitExceeded, "FlatZinc variable declaration count exceeds maxVars")
                  else ()
              in
                varsR := {name = name, domain = dom, isArray = true,
                          indexRange = idxRange, annotations = anns, rhs = rhs} :: !varsR
              end
          | _ =>
              let
                val dom = parseBasicDomain ()
                val () = expectTok TColon
                val name = expectIdent ()
                val () = expectTok TEq
                val value = parseExpr 0
                val () = expectTok TSemi
              in
                parsR := {name = name, ty = domainToTypeTag dom,
                          indexRange = idxRange, value = value} :: !parsR
              end
        end

      fun parseItems () =
        case peekTok () of
          TEof => ()
        | TIdent "predicate" => (predsR := parsePredicate () :: !predsR; parseItems ())
        | TIdent "annotation" => (skipAnnotationDecl (); parseItems ())
        | TIdent "constraint" => (parseConstraint (); parseItems ())
        | TIdent "solve" => (parseSolve (); parseItems ())
        | TIdent "var" => (parseScalarVar (); parseItems ())
        | TIdent "array" => (parseArrayDecl (); parseItems ())
        | TIdent "bool" => (parseScalarPar (); parseItems ())
        | TIdent "int" => (parseScalarPar (); parseItems ())
        | TIdent "float" => (parseScalarPar (); parseItems ())
        | TIdent "set" => (parseScalarPar (); parseItems ())
        | _ => syntaxErr "unexpected top-level item"

      val () = parseItems ()
      val solveItem =
        case !solveR of
          SOME s => s
        | NONE => E.fail (E.CodecError, "FlatZinc model is missing a 'solve' item")
    in
      {predicates = List.rev (!predsR),
       parameters = List.rev (!parsR),
       variables = List.rev (!varsR),
       constraints = List.rev (!consR),
       solve = solveItem}
    end

  (* ======================================================================
     3. FlatZinc 2.0 + OR-Tools mznlib Flattener to CpModel.t
     ====================================================================== *)

  datatype resolved =
      RConst of IntInf.int
    | RVar of int
    | RSetConst of IntInf.int list
    | RSetVar of set_var_rep
    | RArray of resolved vector

  fun flatten (lim : L.t) (mdl : model) : flattened =
    let
      val () = L.validate lim
      val cpR = ref (M.withLimits (lim, M.withName ("flatzinc", M.empty ())))
      val constCacheR = ref (InfMap.empty : int InfMap.map)
      val eqLitCacheR = ref (VarValMap.empty : M.lit VarValMap.map)
      val fullEncCacheR = ref (IntMap.empty : (IntInf.int * M.lit) list IntMap.map)
      val varEqVarCacheR = ref (PairIntMap.empty : M.lit PairIntMap.map)
      val varLtVarCacheR = ref (PairIntMap.empty : M.lit PairIntMap.map)
      val boolLitsCreatedR = ref 0

      fun addCpVar (name : string, dom : FdDomain.t) : int =
        let val (v, m') = M.addVar {name = name, domain = dom} (!cpR)
        in cpR := m'; v end

      fun newBoolVar (name : string) : int =
        (boolLitsCreatedR := !boolLitsCreatedR + 1;
         if !boolLitsCreatedR > #maxBoolLiterals lim then
           E.fail (E.LimitExceeded, "FlatZinc auxiliary Boolean variables exceed maxBoolLiterals")
         else
           let val (v, m') = M.addBoolVar name (!cpR)
           in cpR := m'; v end)

      fun constVar (c : IntInf.int) : int =
        case InfMap.find (!constCacheR, c) of
          SOME v => v
        | NONE =>
            let
              val (v, m') = M.addConstant c (!cpR)
            in
              cpR := m';
              constCacheR := InfMap.insert (!constCacheR, c, v);
              v
            end

      fun addCon (spec : M.constraint_spec) : int =
        let val (cid, m') = M.addConstraint spec (!cpR)
        in cpR := m'; cid end

      fun addPlainCon (k : M.constraint_kind) : unit =
        ignore (addCon {name = "", enforcementLiterals = Vector.fromList [], kind = k})

      fun addEnfCon (enfs : M.lit list, k : M.constraint_kind) : unit =
        ignore (addCon {name = "", enforcementLiterals = Vector.fromList enfs, kind = k})

      fun addUnsat () : unit =
        addPlainCon (M.BoolOr (Vector.fromList []))

      fun addImplication (enfs : M.lit list, target : M.lit) : unit =
        addPlainCon (M.BoolOr (Vector.fromList (target :: List.map M.notLit enfs)))

      fun addLinearDom (enfs : M.lit list, terms : (IntInf.int * int) list, dom : FdDomain.t) : unit =
        let
          val merged =
            List.foldl (fn ((c, v), acc) =>
              if c = zero then acc
              else
                let
                  val prev = Option.getOpt (IntMap.find (acc, v), zero)
                  val nxt = IntInf.+ (prev, c)
                in if nxt = zero then IntMap.remove (acc, v) else IntMap.insert (acc, v, nxt) end)
              IntMap.empty terms
          val pairs = IntMap.toList merged
        in
          case pairs of
            [] =>
              if FdDomain.member (dom, zero) then ()
              else if List.null enfs then addUnsat ()
              else addPlainCon (M.BoolOr (Vector.fromList (List.map M.notLit enfs)))
          | _ =>
              addEnfCon (enfs, M.Linear {
                vars = Vector.fromList (List.map #1 pairs),
                coeffs = Vector.fromList (List.map #2 pairs),
                domain = dom
              })
        end

      fun addFullReifLinear (lit : M.lit, terms : (IntInf.int * int) list, dom : FdDomain.t) : unit =
        (addLinearDom ([lit], terms, dom);
         addLinearDom ([M.notLit lit], terms, FdDomain.complement dom))

      fun getOrCreateEqLit (v : int, value : IntInf.int) : M.lit =
        let val dom = M.varDomain (!cpR, v)
        in
          if not (FdDomain.member (dom, value)) then constVar zero
          else
            case FdDomain.isSingleton dom of
              SOME k => if k = value then constVar one else constVar zero
            | NONE =>
                case VarValMap.find (!eqLitCacheR, (v, value)) of
                  SOME l => l
                | NONE =>
                    let
                      val l = newBoolVar ""
                      val () = eqLitCacheR := VarValMap.insert (!eqLitCacheR, (v, value), l)
                      val () = addFullReifLinear (l, [(one, v)], FdDomain.singleton value)
                    in l end
        end

      fun getFullEncoding (v : int) : (IntInf.int * M.lit) list =
        case IntMap.find (!fullEncCacheR, v) of
          SOME enc => enc
        | NONE =>
            let
              val dom = M.varDomain (!cpR, v)
              val szOpt = FdDomain.size dom
              val cap = IntInf.fromInt (Int.max (1024, #maxBoolLiterals lim))
              val () =
                case szOpt of
                  NONE => E.fail (E.LimitExceeded, "FlatZinc full encoding requires bounded domain")
                | SOME sz =>
                    if IntInf.> (sz, cap) then
                      E.fail (E.LimitExceeded, "FlatZinc variable domain too large for full encoding")
                    else ()
              val vals = Option.getOpt (FdDomain.toList dom, [])
              val enc = List.map (fn x => (x, getOrCreateEqLit (v, x))) vals
              val () =
                if List.length enc >= 2 then
                  addPlainCon (M.ExactlyOne (Vector.fromList (List.map #2 enc)))
                else ()
              val () = fullEncCacheR := IntMap.insert (!fullEncCacheR, v, enc)
            in enc end

      fun getOrCreateVarEqVar (v1 : int, v2 : int) : M.lit =
        if v1 = v2 then constVar one
        else
          let val key = if v1 < v2 then (v1, v2) else (v2, v1)
          in
            case PairIntMap.find (!varEqVarCacheR, key) of
              SOME l => l
            | NONE =>
                let
                  val l = newBoolVar ""
                  val () = varEqVarCacheR := PairIntMap.insert (!varEqVarCacheR, key, l)
                  val () = addFullReifLinear (l, [(one, v1), (IntInf.~ one, v2)], FdDomain.singleton zero)
                in l end
          end

      fun getOrCreateVarLtVar (v1 : int, v2 : int) : M.lit =
        if v1 = v2 then constVar zero
        else
          case PairIntMap.find (!varLtVarCacheR, (v1, v2)) of
            SOME l => l
          | NONE =>
              let
                val l = newBoolVar ""
                val () = varLtVarCacheR := PairIntMap.insert (!varLtVarCacheR, (v1, v2), l)
                val () =
                  addFullReifLinear (l, [(one, v1), (IntInf.~ one, v2)],
                    FdDomain.interval (FdDomain.NegInf, FdDomain.Finite (IntInf.~ one)))
              in l end

      fun getOrCreateVarLeVar (v1 : int, v2 : int) : M.lit =
        if v1 = v2 then constVar one
        else M.notLit (getOrCreateVarLtVar (v2, v1))

      (* Parameter and variable environments *)
      val parMapR = ref (StringMap.empty : expr StringMap.map)
      val parArrMapR = ref (StringMap.empty : (IntInf.int * expr vector) StringMap.map)
      val varBindMapR = ref (StringMap.empty : flat_binding StringMap.map)
      val varArrMapR = ref (StringMap.empty : (IntInf.int * expr vector) StringMap.map)
      val bindingsRevR = ref ([] : (string * flat_binding) list)

      fun registerBinding (name : string, b : flat_binding) : unit =
        (varBindMapR := StringMap.insert (!varBindMapR, name, b);
         bindingsRevR := (name, b) :: !bindingsRevR)

      (* Load parameters first *)
      val () = List.app (fn p =>
        case #indexRange p of
          SOME (lo, _) =>
            (case #value p of
               EArrayLit es =>
                 parArrMapR := StringMap.insert (!parArrMapR, #name p, (lo, Vector.fromList es))
             | _ =>
                 parMapR := StringMap.insert (!parMapR, #name p, #value p))
        | NONE =>
            parMapR := StringMap.insert (!parMapR, #name p, #value p)) (#parameters mdl)

      fun resolveExpr (e : expr) : resolved =
        case e of
          EBool b => RConst (if b then one else zero)
        | EInt n => RConst n
        | EFloat _ => E.fail (E.InvalidModel, "FlatZinc float expressions are not supported by CP-SAT")
        | EString _ => E.fail (E.InvalidModel, "FlatZinc string expressions are not supported in constraints")
        | ESetRange (lo, hi) => RSetConst (expandRange (lim, lo, hi))
        | ESetLit vs => RSetConst (sortUniqueInf vs)
        | EArrayLit es => RArray (Vector.fromList (List.map resolveExpr es))
        | EIdent id =>
            (case StringMap.find (!varBindMapR, id) of
               SOME (FVar (v, _)) => RVar v
             | SOME (FConst (c, _)) => RConst c
             | SOME (FSet sv) => RSetVar sv
             | NONE =>
                 (case StringMap.find (!varArrMapR, id) of
                    SOME (_, es) => RArray (Vector.map resolveExpr es)
                  | NONE =>
                      (case StringMap.find (!parMapR, id) of
                         SOME pe => resolveExpr pe
                       | NONE =>
                           (case StringMap.find (!parArrMapR, id) of
                              SOME (_, es) => RArray (Vector.map resolveExpr es)
                            | NONE => E.fail (E.InvalidModel, "FlatZinc unknown identifier '" ^ id ^ "'")))))
        | EArrayAccess (id, idx) =>
            let
              fun lookupArr (lo, es) =
                let
                  val offInf = IntInf.- (idx, lo)
                  val off =
                    IntInf.toInt offInf
                    handle Overflow => E.fail (E.InvalidModel, "FlatZinc array index overflow for " ^ id)
                in
                  if off < 0 orelse off >= Vector.length es then
                    E.fail (E.InvalidModel,
                      "FlatZinc array index " ^ fmtInt idx ^ " out of bounds for '" ^ id ^ "'")
                  else resolveExpr (Vector.sub (es, off))
                end
            in
              case StringMap.find (!varArrMapR, id) of
                SOME pair => lookupArr pair
              | NONE =>
                  (case StringMap.find (!parArrMapR, id) of
                     SOME pair => lookupArr pair
                   | NONE => E.fail (E.InvalidModel, "FlatZinc unknown array '" ^ id ^ "'"))
            end

      fun asVar (r : resolved) : int =
        case r of
          RVar v => v
        | RConst c => constVar c
        | _ => E.fail (E.InvalidConstraint, "FlatZinc expected scalar int/bool variable or constant")

      fun asVarOrConst (r : resolved) : int option * IntInf.int =
        case r of
          RVar v =>
            (case FdDomain.isSingleton (M.varDomain (!cpR, v)) of
               SOME k => (NONE, k)
             | NONE => (SOME v, zero))
        | RConst c => (NONE, c)
        | _ => E.fail (E.InvalidConstraint, "FlatZinc expected scalar int/bool expression")

      fun asLinExpr (r : resolved) : M.linear_expr =
        case asVarOrConst r of
          (NONE, c) => M.constExpr c
        | (SOME v, _) => M.varExpr v

      fun asIntVal (r : resolved) : IntInf.int =
        case asVarOrConst r of
          (NONE, c) => c
        | (SOME _, _) => E.fail (E.InvalidConstraint, "FlatZinc expected constant integer argument")

      fun asArray (r : resolved) : resolved vector =
        case r of
          RArray v => v
        | _ => E.fail (E.InvalidConstraint, "FlatZinc expected array argument")

      fun asIntList (r : resolved) : IntInf.int list =
        case r of
          RArray v => Vector.foldr (fn (x, acc) => asIntVal x :: acc) [] v
        | RSetConst xs => xs
        | RConst c => [c]
        | _ => E.fail (E.InvalidConstraint, "FlatZinc expected integer array or set argument")

      fun asSetElems (r : resolved) : IntInf.int list =
        case r of
          RSetConst xs => xs
        | RConst c => [c]
        | RArray v => sortUniqueInf (Vector.foldr (fn (x, acc) => asIntVal x :: acc) [] v)
        | _ => E.fail (E.InvalidConstraint, "FlatZinc expected constant integer set")

      fun asSetVar (r : resolved) : set_var_rep =
        case r of
          RSetVar sv => sv
        | RSetConst xs =>
            let val tLit = constVar one
            in {elems = Vector.fromList xs, lits = Vector.tabulate (List.length xs, fn _ => tLit)} end
        | _ => E.fail (E.InvalidConstraint, "FlatZinc expected set variable or constant set")

      (* Create a scalar variable according to a domain and optional RHS. *)
      fun createScalarVar (name : string, dom : fz_domain, rhsOpt : expr option) : flat_binding =
        case dom of
          DomSetOf elemDom =>
            let
              val univ = setDomainUniverse (lim, elemDom)
              val univSet = InfSet.fromList univ
            in
              case rhsOpt of
                NONE =>
                  let
                    val lits = List.map (fn _ => newBoolVar "") univ
                    val sv = {elems = Vector.fromList univ, lits = Vector.fromList lits}
                  in FSet sv end
              | SOME rhsE =>
                  (case resolveExpr rhsE of
                     RSetConst xs =>
                       let
                         val ok = List.all (fn x => InfSet.member (univSet, x)) xs
                         val () = if not ok then addUnsat () else ()
                         val tLit = constVar one
                       in
                         FSet {elems = Vector.fromList xs,
                               lits = Vector.tabulate (List.length xs, fn _ => tLit)}
                       end
                   | RSetVar sv =>
                       let
                         val k = Vector.length (#elems sv)
                         fun filterLoop (i, esAcc, lsAcc) =
                           if i >= k then (Vector.fromList (List.rev esAcc), Vector.fromList (List.rev lsAcc))
                           else
                             let
                               val u = Vector.sub (#elems sv, i)
                               val l = Vector.sub (#lits sv, i)
                             in
                               if InfSet.member (univSet, u) then
                                 filterLoop (i + 1, u :: esAcc, l :: lsAcc)
                               else
                                 (addImplication ([], M.notLit l);
                                  filterLoop (i + 1, esAcc, lsAcc))
                             end
                         val (es', ls') = filterLoop (0, [], [])
                       in FSet {elems = es', lits = ls'} end
                   | _ => E.fail (E.InvalidModel, "FlatZinc invalid RHS for set variable '" ^ name ^ "'"))
            end
        | _ =>
            let
              val isBool = (case dom of DomBool => true | _ => false)
              val fd = domainToFd dom
            in
              case rhsOpt of
                NONE =>
                  if FdDomain.isEmpty fd then
                    (addUnsat (); FConst (zero, isBool))
                  else
                    FVar (addCpVar (name, fd), isBool)
              | SOME rhsE =>
                  (case resolveExpr rhsE of
                     RConst c =>
                       (if not (FdDomain.member (fd, c)) then addUnsat () else ();
                        FConst (c, isBool))
                   | RVar v =>
                       let
                         val curDom = M.varDomain (!cpR, v)
                         val inter = FdDomain.inter (curDom, fd)
                       in
                         if FdDomain.isEmpty inter then
                           (addUnsat (); FVar (v, isBool))
                         else
                           (cpR := M.setVarDomain (v, inter) (!cpR);
                            FVar (v, isBool))
                       end
                   | _ => E.fail (E.InvalidModel, "FlatZinc invalid RHS for variable '" ^ name ^ "'"))
            end

      (* Declare all variables *)
      val () = List.app (fn vd =>
        if not (#isArray vd) then
          let val b = createScalarVar (#name vd, #domain vd, #rhs vd)
          in registerBinding (#name vd, b) end
        else
          let
            val (lo, hiOpt) =
              case #indexRange vd of
                SOME (lo, hi) => (lo, SOME hi)
              | NONE => (one, NONE)
          in
            case #rhs vd of
              SOME (EArrayLit es) =>
                varArrMapR := StringMap.insert (!varArrMapR, #name vd, (lo, Vector.fromList es))
            | SOME (EIdent other) =>
                (case StringMap.find (!varArrMapR, other) of
                   SOME (_, es) =>
                     varArrMapR := StringMap.insert (!varArrMapR, #name vd, (lo, es))
                 | NONE =>
                     (case StringMap.find (!parArrMapR, other) of
                        SOME (_, es) =>
                          varArrMapR := StringMap.insert (!varArrMapR, #name vd, (lo, es))
                      | NONE => E.fail (E.InvalidModel, "FlatZinc unknown array RHS '" ^ other ^ "'")))
            | SOME _ => E.fail (E.InvalidModel, "FlatZinc unsupported array RHS for '" ^ #name vd ^ "'")
            | NONE =>
                let
                  val hi =
                    case hiOpt of
                      SOME h => h
                    | NONE => E.fail (E.InvalidModel, "FlatZinc array '" ^ #name vd ^ "' lacks explicit index range")
                  val indices = expandRange (lim, lo, hi)
                  val elems =
                    List.map (fn idx =>
                      let
                        val elemName = #name vd ^ "[" ^ fmtInt idx ^ "]"
                        val b = createScalarVar (elemName, #domain vd, NONE)
                        val () = registerBinding (elemName, b)
                      in EIdent elemName end) indices
                in
                  varArrMapR := StringMap.insert (!varArrMapR, #name vd, (lo, Vector.fromList elems))
                end
          end) (#variables mdl)

      (* ---- Set & Global Flattening Helpers ---- *)

      fun putSetsInCommonDomain (svs : set_var_rep list) : IntInf.int vector * M.lit vector list =
        let
          val allVals =
            sortUniqueInf (List.concat (List.map (fn sv => Vector.foldr (op ::) [] (#elems sv)) svs))
          val valVec = Vector.fromList allVals
          val nU = Vector.length valVec
          val idxMap =
            let
              fun build (i, m) =
                if i >= nU then m
                else build (i + 1, InfMap.insert (m, Vector.sub (valVec, i), i))
            in build (0, InfMap.empty) end
          val falseLit = constVar zero
          fun mapOne (sv : set_var_rep) : M.lit vector =
            let
              val arr = Array.array (nU, falseLit)
              val k = Vector.length (#elems sv)
              fun fill i =
                if i >= k then ()
                else
                  let
                    val u = Vector.sub (#elems sv, i)
                    val l = Vector.sub (#lits sv, i)
                    val pos = InfMap.lookup (idxMap, u)
                  in Array.update (arr, pos, l); fill (i + 1) end
              val () = fill 0
            in Array.vector arr end
        in
          (valVec, List.map mapOne svs)
        end

      fun addLitVectorsNotEqual (xs : M.lit vector, ys : M.lit vector) : unit =
        let
          val k = Vector.length xs
          val diffs =
            List.tabulate (k, fn i =>
              M.notLit (getOrCreateVarEqVar (Vector.sub (xs, i), Vector.sub (ys, i))))
        in
          addPlainCon (M.BoolOr (Vector.fromList diffs))
        end

      fun addVarAndVar (a : M.lit, b : M.lit, r : M.lit) : unit =
        (addImplication ([r], a);
         addImplication ([r], b);
         addImplication ([a, b], r))

      fun addVarOrVar (a : M.lit, b : M.lit, r : M.lit) : unit =
        (addImplication ([a], r);
         addImplication ([b], r);
         addImplication ([M.notLit a, M.notLit b], M.notLit r))

      fun addVarXorVar (a : M.lit, b : M.lit, r : M.lit) : unit =
        (addLinearDom ([r], [(one, a), (one, b)], FdDomain.singleton one);
         addLinearDom ([M.notLit r], [(one, a), (IntInf.~ one, b)], FdDomain.singleton zero))

      fun addLexOrdering (xs : M.linear_expr vector,
                          ys : M.linear_expr vector,
                          enfs : M.lit list,
                          allowEq : bool) : unit =
        let
          val nx = Vector.length xs
          val ny = Vector.length ys
          val k = Int.min (nx, ny)
          fun exprDiffTerms (ex : M.linear_expr, ey : M.linear_expr)
              : (IntInf.int * int) list * IntInf.int =
            let
              val diff = M.addExpr (ex, M.negExpr ey)
              val n = Vector.length (#vars diff)
              val ts = List.tabulate (n, fn i => (Vector.sub (#coeffs diff, i), Vector.sub (#vars diff, i)))
            in (ts, #offset diff) end
          fun step (i, eqPrev : M.lit) =
            if i >= k then
              let
                val tailOk = if nx < ny then true else if nx > ny then false else allowEq
              in
                if tailOk then ()
                else addPlainCon (M.BoolOr (Vector.fromList (M.notLit eqPrev :: List.map M.notLit enfs)))
              end
            else
              let
                val (ts, off) = exprDiffTerms (Vector.sub (xs, i), Vector.sub (ys, i))
                val negOff = IntInf.~ off
                val activeEnfs = eqPrev :: enfs
                (* eqPrev /\ enfs => xs[i] <= ys[i] (i.e. sum ts <= -off) *)
                val () =
                  addLinearDom (activeEnfs, ts, FdDomain.interval (FdDomain.NegInf, FdDomain.Finite negOff))
                val isLast = (i + 1 = k)
              in
                if isLast andalso nx = ny andalso allowEq then ()
                else if isLast andalso nx = ny andalso not allowEq then
                  addLinearDom (activeEnfs, ts,
                    FdDomain.interval (FdDomain.NegInf, FdDomain.Finite (IntInf.- (negOff, one))))
                else
                  let
                    val eqNext = newBoolVar ""
                    (* eqNext => eqPrev *)
                    val () = addImplication ([eqNext], eqPrev)
                    (* eqNext => xs[i] = ys[i] *)
                    val () = addLinearDom ([eqNext], ts, FdDomain.singleton negOff)
                    (* eqPrev /\ xs[i] >= ys[i] => eqNext (since xs[i] <= ys[i] holds under activeEnfs) *)
                    val () =
                      addLinearDom (M.notLit eqNext :: activeEnfs, ts,
                        FdDomain.interval (FdDomain.NegInf, FdDomain.Finite (IntInf.- (negOff, one))))
                  in
                    step (i + 1, eqNext)
                  end
              end
        in
          if k = 0 then
            let val ok = if nx < ny then true else if nx > ny then false else allowEq
            in if ok then () else addPlainCon (M.BoolOr (Vector.fromList (List.map M.notLit enfs))) end
          else step (0, constVar one)
        end

      fun makeInterval (stR : resolved, szR : resolved, optLitOpt : M.lit option) : M.interval_id =
        let
          val stE = asLinExpr stR
          val szE = asLinExpr szR
          val endE = M.addExpr (stE, szE)
          val enfs = case optLitOpt of NONE => [] | SOME l => [l]
        in
          addCon {
            name = "",
            enforcementLiterals = Vector.fromList enfs,
            kind = M.Interval {start = stE, endExpr = endE, size = szE}
          }
        end

      fun nonZeroLit (szR : resolved) : M.lit =
        case asVarOrConst szR of
          (NONE, c) => if IntInf.> (c, zero) then constVar one else constVar zero
        | (SOME v, _) =>
            let val dom = M.varDomain (!cpR, v)
            in
              case (FdDomain.min dom, FdDomain.max dom) of
                (FdDomain.Finite lo, FdDomain.Finite hi) =>
                  if IntInf.> (lo, zero) then constVar one
                  else if IntInf.<= (hi, zero) then constVar zero
                  else
                    let
                      val l = newBoolVar ""
                      val () =
                        addFullReifLinear (l, [(one, v)],
                          FdDomain.interval (FdDomain.Finite one, FdDomain.PosInf))
                    in l end
              | _ =>
                  let
                    val l = newBoolVar ""
                    val () =
                      addFullReifLinear (l, [(one, v)],
                        FdDomain.interval (FdDomain.Finite one, FdDomain.PosInf))
                  in l end
            end

      fun addLinearRel (mode : string, (* "plain" | "reif" | "imp" *)
                        rel : string,  (* "eq" | "ne" | "le" | "lt" | "ge" | "gt" *)
                        terms : (IntInf.int * int) list,
                        rhs : IntInf.int,
                        litOpt : M.lit option) : unit =
        let
          val dom =
            case rel of
              "eq" => FdDomain.singleton rhs
            | "ne" => FdDomain.complement (FdDomain.singleton rhs)
            | "le" => FdDomain.interval (FdDomain.NegInf, FdDomain.Finite rhs)
            | "lt" => FdDomain.interval (FdDomain.NegInf, FdDomain.Finite (IntInf.- (rhs, one)))
            | "ge" => FdDomain.interval (FdDomain.Finite rhs, FdDomain.PosInf)
            | "gt" => FdDomain.interval (FdDomain.Finite (IntInf.+ (rhs, one)), FdDomain.PosInf)
            | _ => E.fail (E.InvalidConstraint, "FlatZinc unknown relation '" ^ rel ^ "'")
        in
          case (mode, litOpt) of
            ("plain", _) => addLinearDom ([], terms, dom)
          | ("imp", SOME l) => addLinearDom ([l], terms, dom)
          | ("reif", SOME l) => addFullReifLinear (l, terms, dom)
          | _ => E.fail (E.InvalidConstraint, "FlatZinc missing reification literal")
        end

      fun flattenLinearArgs (csArg : resolved, vsArg : resolved, rhsArg : resolved)
          : (IntInf.int * int) list * IntInf.int =
        let
          val cs = asIntList csArg
          val vs = Vector.foldr (op ::) [] (asArray vsArg)
          val () =
            if List.length cs <> List.length vs then
              E.fail (E.InvalidConstraint, "FlatZinc linear constraint coeffs/vars length mismatch")
            else ()
          fun build ([], [], tsAcc, rhsAcc) = (tsAcc, rhsAcc)
            | build (c :: cs', vr :: vs', tsAcc, rhsAcc) =
                (case asVarOrConst vr of
                   (NONE, k) => build (cs', vs', tsAcc, IntInf.- (rhsAcc, IntInf.* (c, k)))
                 | (SOME v, _) => build (cs', vs', (c, v) :: tsAcc, rhsAcc))
            | build _ = E.fail (E.InvalidConstraint, "FlatZinc linear constraint mismatch")
        in
          case asVarOrConst rhsArg of
            (NONE, rhsC) => build (cs, vs, [], rhsC)
          | (SOME rhsV, _) => build (cs, vs, [(IntInf.~ one, rhsV)], zero)
        end

      fun flattenBinRel (mode : string, rel : string, aR : resolved, bR : resolved, litOpt : M.lit option) : unit =
        let
          val (ts, rhs) =
            case (asVarOrConst aR, asVarOrConst bR) of
              ((NONE, ca), (NONE, cb)) => ([], IntInf.- (cb, ca))
            | ((SOME va, _), (NONE, cb)) => ([(one, va)], cb)
            | ((NONE, ca), (SOME vb, _)) => ([(IntInf.~ one, vb)], IntInf.~ ca)
            | ((SOME va, _), (SOME vb, _)) => ([(one, va), (IntInf.~ one, vb)], zero)
        in
          addLinearRel (mode, rel, ts, rhs, litOpt)
        end

      fun intPowExact (base : IntInf.int, exp : IntInf.int) : IntInf.int =
        let
          fun go (b, e, acc) =
            if e = zero then acc
            else if IntInf.mod (e, IntInf.fromInt 2) = one then
              go (IntInf.* (b, b), IntInf.div (e, IntInf.fromInt 2), IntInf.* (acc, b))
            else
              go (IntInf.* (b, b), IntInf.div (e, IntInf.fromInt 2), acc)
        in go (base, exp, one) end

      (* ---- Main Constraint Dispatcher ---- *)
      fun flattenConstraint (cd : constraint_decl) : unit =
        let
          val nm = #name cd
          val args = Vector.fromList (List.map resolveExpr (#args cd))
          val nArgs = Vector.length args
          fun arg i =
            if i < nArgs then Vector.sub (args, i)
            else E.fail (E.InvalidConstraint, "FlatZinc constraint '" ^ nm ^ "' missing argument #" ^ Int.toString i)
        in
          (* 0. Always-false *)
          if nm = "false_constraint" then addUnsat ()

          (* 1. Binary Boolean & Integer Relations (plain, _reif, _imp) *)
          else if nm = "int_eq" orelse nm = "bool_eq" orelse nm = "bool2int" then
            flattenBinRel ("plain", "eq", arg 0, arg 1, NONE)
          else if nm = "int_ne" orelse nm = "bool_ne" then
            flattenBinRel ("plain", "ne", arg 0, arg 1, NONE)
          else if nm = "bool_not" then
            let val (ts, rhs) =
                  case (asVarOrConst (arg 0), asVarOrConst (arg 1)) of
                    ((NONE, ca), (NONE, cb)) => ([], IntInf.- (one, IntInf.+ (ca, cb)))
                  | ((SOME va, _), (NONE, cb)) => ([(one, va)], IntInf.- (one, cb))
                  | ((NONE, ca), (SOME vb, _)) => ([(one, vb)], IntInf.- (one, ca))
                  | ((SOME va, _), (SOME vb, _)) => ([(one, va), (one, vb)], one)
            in addLinearDom ([], ts, FdDomain.singleton rhs) end
          else if nm = "int_le" orelse nm = "bool_le" orelse nm = "bool_left_imp" then
            flattenBinRel ("plain", "le", arg 0, arg 1, NONE)
          else if nm = "int_lt" orelse nm = "bool_lt" then
            flattenBinRel ("plain", "lt", arg 0, arg 1, NONE)
          else if nm = "int_ge" orelse nm = "bool_ge" orelse nm = "bool_right_imp" then
            flattenBinRel ("plain", "ge", arg 0, arg 1, NONE)
          else if nm = "int_gt" orelse nm = "bool_gt" then
            flattenBinRel ("plain", "gt", arg 0, arg 1, NONE)
          else if nm = "int_eq_reif" orelse nm = "bool_eq_reif" then
            flattenBinRel ("reif", "eq", arg 0, arg 1, SOME (asVar (arg 2)))
          else if nm = "int_ne_reif" orelse nm = "bool_ne_reif" then
            flattenBinRel ("reif", "ne", arg 0, arg 1, SOME (asVar (arg 2)))
          else if nm = "int_le_reif" orelse nm = "bool_le_reif" then
            flattenBinRel ("reif", "le", arg 0, arg 1, SOME (asVar (arg 2)))
          else if nm = "int_lt_reif" orelse nm = "bool_lt_reif" then
            flattenBinRel ("reif", "lt", arg 0, arg 1, SOME (asVar (arg 2)))
          else if nm = "int_ge_reif" orelse nm = "bool_ge_reif" then
            flattenBinRel ("reif", "ge", arg 0, arg 1, SOME (asVar (arg 2)))
          else if nm = "int_gt_reif" orelse nm = "bool_gt_reif" then
            flattenBinRel ("reif", "gt", arg 0, arg 1, SOME (asVar (arg 2)))
          else if nm = "int_eq_imp" orelse nm = "bool_eq_imp" then
            flattenBinRel ("imp", "eq", arg 0, arg 1, SOME (asVar (arg 2)))
          else if nm = "int_ne_imp" orelse nm = "bool_ne_imp" then
            flattenBinRel ("imp", "ne", arg 0, arg 1, SOME (asVar (arg 2)))
          else if nm = "int_le_imp" orelse nm = "bool_le_imp" then
            flattenBinRel ("imp", "le", arg 0, arg 1, SOME (asVar (arg 2)))
          else if nm = "int_lt_imp" orelse nm = "bool_lt_imp" then
            flattenBinRel ("imp", "lt", arg 0, arg 1, SOME (asVar (arg 2)))
          else if nm = "int_ge_imp" orelse nm = "bool_ge_imp" then
            flattenBinRel ("imp", "ge", arg 0, arg 1, SOME (asVar (arg 2)))
          else if nm = "int_gt_imp" orelse nm = "bool_gt_imp" then
            flattenBinRel ("imp", "gt", arg 0, arg 1, SOME (asVar (arg 2)))

          (* 2. Boolean Connectives & Clauses *)
          else if nm = "bool_and" then
            addVarAndVar (asVar (arg 0), asVar (arg 1), asVar (arg 2))
          else if nm = "bool_or" then
            addVarOrVar (asVar (arg 0), asVar (arg 1), asVar (arg 2))
          else if nm = "bool_xor" then
            addVarXorVar (asVar (arg 0), asVar (arg 1), asVar (arg 2))
          else if nm = "array_bool_and" then
            let
              val xs = Vector.map asVar (asArray (arg 0))
              val r = asVar (arg 1)
            in
              if Vector.length xs = 0 then addImplication ([], r)
              else
                (Vector.app (fn x => addImplication ([r], x)) xs;
                 addPlainCon (M.BoolOr (Vector.fromList (r :: Vector.foldr (fn (x, acc) => M.notLit x :: acc) [] xs))))
            end
          else if nm = "array_bool_or" then
            let
              val xs = Vector.map asVar (asArray (arg 0))
              val r = asVar (arg 1)
            in
              if Vector.length xs = 0 then addImplication ([], M.notLit r)
              else
                (Vector.app (fn x => addImplication ([x], r)) xs;
                 addPlainCon (M.BoolOr (Vector.fromList (M.notLit r :: Vector.foldr (op ::) [] xs))))
            end
          else if nm = "array_bool_xor" then
            addPlainCon (M.BoolXor (Vector.map asVar (asArray (arg 0))))
          else if nm = "bool_clause" then
            let
              val pos = Vector.foldr (fn (x, acc) => asVar x :: acc) [] (asArray (arg 0))
              val neg = Vector.foldr (fn (x, acc) => M.notLit (asVar x) :: acc) [] (asArray (arg 1))
            in
              addPlainCon (M.BoolOr (Vector.fromList (pos @ neg)))
            end
          else if nm = "bool_clause_reif" then
            let
              val pos = Vector.foldr (fn (x, acc) => asVar x :: acc) [] (asArray (arg 0))
              val neg = Vector.foldr (fn (x, acc) => M.notLit (asVar x) :: acc) [] (asArray (arg 1))
              val lits = pos @ neg
              val r = asVar (arg 2)
            in
              if List.null lits then addImplication ([], M.notLit r)
              else
                (List.app (fn l => addImplication ([l], r)) lits;
                 addPlainCon (M.BoolOr (Vector.fromList (M.notLit r :: lits))))
            end

          (* 3. Linear Constraints (plain, _reif, _imp) *)
          else if nm = "int_lin_eq" orelse nm = "bool_lin_eq" then
            let val (ts, rhs) = flattenLinearArgs (arg 0, arg 1, arg 2)
            in addLinearRel ("plain", "eq", ts, rhs, NONE) end
          else if nm = "int_lin_ne" then
            let val (ts, rhs) = flattenLinearArgs (arg 0, arg 1, arg 2)
            in addLinearRel ("plain", "ne", ts, rhs, NONE) end
          else if nm = "int_lin_le" orelse nm = "bool_lin_le" then
            let val (ts, rhs) = flattenLinearArgs (arg 0, arg 1, arg 2)
            in addLinearRel ("plain", "le", ts, rhs, NONE) end
          else if nm = "int_lin_lt" then
            let val (ts, rhs) = flattenLinearArgs (arg 0, arg 1, arg 2)
            in addLinearRel ("plain", "lt", ts, rhs, NONE) end
          else if nm = "int_lin_ge" then
            let val (ts, rhs) = flattenLinearArgs (arg 0, arg 1, arg 2)
            in addLinearRel ("plain", "ge", ts, rhs, NONE) end
          else if nm = "int_lin_gt" then
            let val (ts, rhs) = flattenLinearArgs (arg 0, arg 1, arg 2)
            in addLinearRel ("plain", "gt", ts, rhs, NONE) end
          else if nm = "int_lin_eq_reif" then
            let val (ts, rhs) = flattenLinearArgs (arg 0, arg 1, arg 2)
            in addLinearRel ("reif", "eq", ts, rhs, SOME (asVar (arg 3))) end
          else if nm = "int_lin_ne_reif" then
            let val (ts, rhs) = flattenLinearArgs (arg 0, arg 1, arg 2)
            in addLinearRel ("reif", "ne", ts, rhs, SOME (asVar (arg 3))) end
          else if nm = "int_lin_le_reif" then
            let val (ts, rhs) = flattenLinearArgs (arg 0, arg 1, arg 2)
            in addLinearRel ("reif", "le", ts, rhs, SOME (asVar (arg 3))) end
          else if nm = "int_lin_lt_reif" then
            let val (ts, rhs) = flattenLinearArgs (arg 0, arg 1, arg 2)
            in addLinearRel ("reif", "lt", ts, rhs, SOME (asVar (arg 3))) end
          else if nm = "int_lin_ge_reif" then
            let val (ts, rhs) = flattenLinearArgs (arg 0, arg 1, arg 2)
            in addLinearRel ("reif", "ge", ts, rhs, SOME (asVar (arg 3))) end
          else if nm = "int_lin_gt_reif" then
            let val (ts, rhs) = flattenLinearArgs (arg 0, arg 1, arg 2)
            in addLinearRel ("reif", "gt", ts, rhs, SOME (asVar (arg 3))) end
          else if nm = "int_lin_eq_imp" then
            let val (ts, rhs) = flattenLinearArgs (arg 0, arg 1, arg 2)
            in addLinearRel ("imp", "eq", ts, rhs, SOME (asVar (arg 3))) end
          else if nm = "int_lin_ne_imp" then
            let val (ts, rhs) = flattenLinearArgs (arg 0, arg 1, arg 2)
            in addLinearRel ("imp", "ne", ts, rhs, SOME (asVar (arg 3))) end
          else if nm = "int_lin_le_imp" then
            let val (ts, rhs) = flattenLinearArgs (arg 0, arg 1, arg 2)
            in addLinearRel ("imp", "le", ts, rhs, SOME (asVar (arg 3))) end
          else if nm = "int_lin_lt_imp" then
            let val (ts, rhs) = flattenLinearArgs (arg 0, arg 1, arg 2)
            in addLinearRel ("imp", "lt", ts, rhs, SOME (asVar (arg 3))) end
          else if nm = "int_lin_ge_imp" then
            let val (ts, rhs) = flattenLinearArgs (arg 0, arg 1, arg 2)
            in addLinearRel ("imp", "ge", ts, rhs, SOME (asVar (arg 3))) end
          else if nm = "int_lin_gt_imp" then
            let val (ts, rhs) = flattenLinearArgs (arg 0, arg 1, arg 2)
            in addLinearRel ("imp", "gt", ts, rhs, SOME (asVar (arg 3))) end

          (* 4. Integer Arithmetic *)
          else if nm = "int_plus" then
            addLinearDom ([], [(one, asVar (arg 0)), (one, asVar (arg 1)), (IntInf.~ one, asVar (arg 2))],
              FdDomain.singleton zero)
          else if nm = "int_minus" then
            addLinearDom ([], [(one, asVar (arg 0)), (IntInf.~ one, asVar (arg 1)), (IntInf.~ one, asVar (arg 2))],
              FdDomain.singleton zero)
          else if nm = "int_negate" then
            addLinearDom ([], [(one, asVar (arg 0)), (one, asVar (arg 1))], FdDomain.singleton zero)
          else if nm = "int_abs" then
            let val a = asLinExpr (arg 0)
            in
              addPlainCon (M.LinMax {
                target = asLinExpr (arg 1),
                exprs = Vector.fromList [a, M.negExpr a]
              })
            end
          else if nm = "int_max" then
            addPlainCon (M.LinMax {
              target = asLinExpr (arg 2),
              exprs = Vector.fromList [asLinExpr (arg 0), asLinExpr (arg 1)]
            })
          else if nm = "int_min" then
            addPlainCon (M.LinMax {
              target = M.negExpr (asLinExpr (arg 2)),
              exprs = Vector.fromList [M.negExpr (asLinExpr (arg 0)), M.negExpr (asLinExpr (arg 1))]
            })
          else if nm = "array_int_maximum" orelse nm = "maximum_int" orelse nm = "fzn_maximum_int" then
            let val es = Vector.map asLinExpr (asArray (arg 1))
            in
              if Vector.length es = 0 then addUnsat ()
              else addPlainCon (M.LinMax {target = asLinExpr (arg 0), exprs = es})
            end
          else if nm = "array_int_minimum" orelse nm = "minimum_int" orelse nm = "fzn_minimum_int" then
            let val es = Vector.map (fn x => M.negExpr (asLinExpr x)) (asArray (arg 1))
            in
              if Vector.length es = 0 then addUnsat ()
              else addPlainCon (M.LinMax {target = M.negExpr (asLinExpr (arg 0)), exprs = es})
            end
          else if nm = "int_times" then
            addPlainCon (M.IntProd {
              target = asLinExpr (arg 2),
              exprs = Vector.fromList [asLinExpr (arg 0), asLinExpr (arg 1)]
            })
          else if nm = "int_div" then
            let
              val okDiv =
                case asVarOrConst (arg 1) of
                  (NONE, d) => if d = zero then (addUnsat (); false) else true
                | (SOME dv, _) =>
                    let
                      val dom = M.varDomain (!cpR, dv)
                      val dom' = FdDomain.delElement (dom, zero)
                    in
                      if FdDomain.isEmpty dom' then (addUnsat (); false)
                      else (cpR := M.setVarDomain (dv, dom') (!cpR); true)
                    end
            in
              if okDiv then
                addPlainCon (M.IntDiv {
                  target = asLinExpr (arg 2),
                  exprs = Vector.fromList [asLinExpr (arg 0), asLinExpr (arg 1)]
                })
              else ()
            end
          else if nm = "int_mod" then
            let
              val aE = asLinExpr (arg 0)
              val cE = asLinExpr (arg 2)
              fun useDivDecomposition (bR) =
                let
                  val bE = asLinExpr bR
                  val q = addCpVar ("", FdDomain.interval (FdDomain.Finite defaultIntLo, FdDomain.Finite defaultIntHi))
                  val p = addCpVar ("", FdDomain.interval (FdDomain.Finite defaultIntLo, FdDomain.Finite defaultIntHi))
                in
                  addPlainCon (M.IntDiv {target = M.varExpr q, exprs = Vector.fromList [aE, bE]});
                  addPlainCon (M.IntProd {target = M.varExpr p, exprs = Vector.fromList [bE, M.varExpr q]});
                  addLinearDom ([], [(one, asVar (arg 0)), (IntInf.~ one, p), (IntInf.~ one, asVar (arg 2))],
                    FdDomain.singleton zero)
                end
            in
              case asVarOrConst (arg 1) of
                (NONE, d) =>
                  if d = zero then addUnsat ()
                  else if IntInf.> (d, zero) then
                    addPlainCon (M.IntMod {target = cE, exprs = Vector.fromList [aE, M.constExpr d]})
                  else useDivDecomposition (arg 1)
              | (SOME dv, _) =>
                  let
                    val dom = FdDomain.delElement (M.varDomain (!cpR, dv), zero)
                  in
                    if FdDomain.isEmpty dom then addUnsat ()
                    else
                      (cpR := M.setVarDomain (dv, dom) (!cpR);
                       case FdDomain.min dom of
                         FdDomain.Finite lo =>
                           if IntInf.> (lo, zero) then
                             addPlainCon (M.IntMod {target = cE, exprs = Vector.fromList [aE, M.varExpr dv]})
                           else useDivDecomposition (arg 1)
                       | _ => useDivDecomposition (arg 1))
                  end
            end
          else if nm = "int_pow" then
            (case asVarOrConst (arg 1) of
               (NONE, exp) =>
                 if IntInf.< (exp, zero) then addUnsat ()
                 else if exp = zero then
                   addLinearDom ([], [(one, asVar (arg 2))], FdDomain.singleton one)
                 else if exp = one then
                   flattenBinRel ("plain", "eq", arg 0, arg 2, NONE)
                 else if IntInf.> (exp, IntInf.fromInt 64) then
                   E.fail (E.LimitExceeded, "FlatZinc int_pow exponent exceeds 64")
                 else
                   let
                     val k = IntInf.toInt exp
                     val baseE = asLinExpr (arg 0)
                   in
                     addPlainCon (M.IntProd {
                       target = asLinExpr (arg 2),
                       exprs = Vector.tabulate (k, fn _ => baseE)
                     })
                   end
             | (SOME ev, _) =>
                 let
                   val domE = FdDomain.removeBelow (M.varDomain (!cpR, ev), zero)
                   val () =
                     if FdDomain.isEmpty domE then addUnsat ()
                     else cpR := M.setVarDomain (ev, domE) (!cpR)
                   val exps = Option.getOpt (FdDomain.toList domE, [])
                 in
                   case asVarOrConst (arg 0) of
                     (NONE, bVal) =>
                       let
                         val flatVals =
                           List.concat (List.map (fn eVal => [eVal, intPowExact (bVal, eVal)]) exps)
                       in
                         addPlainCon (M.Table {
                           exprs = Vector.fromList [M.varExpr ev, asLinExpr (arg 2)],
                           values = Vector.fromList flatVals,
                           negated = false
                         })
                       end
                   | (SOME bv, _) =>
                       let
                         val domB = M.varDomain (!cpR, bv)
                         val bases = Option.getOpt (FdDomain.toList domB, [])
                         val () =
                           if List.length bases * List.length exps > #maxBoolLiterals lim then
                             E.fail (E.LimitExceeded, "FlatZinc int_pow table expansion exceeds limits")
                           else ()
                         val flatVals =
                           List.concat (List.map (fn bVal =>
                             List.concat (List.map (fn eVal =>
                               [bVal, eVal, intPowExact (bVal, eVal)]) exps)) bases)
                       in
                         addPlainCon (M.Table {
                           exprs = Vector.fromList [M.varExpr bv, M.varExpr ev, asLinExpr (arg 2)],
                           values = Vector.fromList flatVals,
                           negated = false
                         })
                       end
                 end)

          (* 5. Element Constraints (scalar int/bool & set) *)
          else if nm = "array_int_element" orelse nm = "array_bool_element"
                  orelse nm = "array_var_int_element" orelse nm = "array_var_bool_element"
                  orelse nm = "array_int_element_nonshifted"
                  orelse nm = "fzn_element_int" orelse nm = "fzn_element_bool" then
            let
              val shift = if nm = "array_int_element_nonshifted" then zero else one
              val idxE = M.addExpr (asLinExpr (arg 0), M.constExpr (IntInf.~ shift))
              val elems = Vector.map asLinExpr (asArray (arg 1))
              val tgtE = asLinExpr (arg 2)
            in
              if Vector.length elems = 0 then addUnsat ()
              else addPlainCon (M.Element {index = idxE, target = tgtE, exprs = elems})
            end
          else if nm = "ortools_array_int_element" orelse nm = "ortools_array_bool_element"
                  orelse nm = "ortools_array_var_int_element" orelse nm = "ortools_array_var_bool_element" then
            let
              val idxSet = asSetElems (arg 1)
              val minIdx = case idxSet of [] => one | h :: _ => h
              val idxE = M.addExpr (asLinExpr (arg 0), M.constExpr (IntInf.~ minIdx))
              val elems = Vector.map asLinExpr (asArray (arg 2))
              val tgtE = asLinExpr (arg 3)
            in
              if Vector.length elems = 0 then addUnsat ()
              else addPlainCon (M.Element {index = idxE, target = tgtE, exprs = elems})
            end
          else if nm = "array_set_element" orelse nm = "array_var_set_element"
                  orelse nm = "ortools_array_set_element" orelse nm = "ortools_array_var_set_element" then
            let
              val (idxV, minIdx, arrR, tgtSv) =
                if nm = "ortools_array_set_element" orelse nm = "ortools_array_var_set_element" then
                  let val iset = asSetElems (arg 1)
                  in (asVar (arg 0), (case iset of [] => one | h :: _ => h), asArray (arg 2), asSetVar (arg 3)) end
                else
                  (asVar (arg 0), one, asArray (arg 1), asSetVar (arg 2))
              val nArr = Vector.length arrR
              val setList = tgtSv :: Vector.foldr (fn (x, acc) => asSetVar x :: acc) [] arrR
              val (_, litVecs) = putSetsInCommonDomain setList
              val (tgtLits, arrLitsList) =
                case litVecs of
                  t :: rest => (t, rest)
                | [] => (Vector.fromList [], [])
              val arrLits = Vector.fromList arrLitsList
              val nU = Vector.length tgtLits
              val idxDom =
                FdDomain.inter (M.varDomain (!cpR, idxV),
                  FdDomain.interval (FdDomain.Finite minIdx, FdDomain.Finite (IntInf.+ (minIdx, IntInf.fromInt (nArr - 1)))))
            in
              if FdDomain.isEmpty idxDom then addUnsat ()
              else
                let
                  val () = cpR := M.setVarDomain (idxV, idxDom) (!cpR)
                  val validPos = Option.getOpt (FdDomain.toList idxDom, [])
                  val posLits = List.map (fn p => getOrCreateEqLit (idxV, p)) validPos
                  val () = addPlainCon (M.ExactlyOne (Vector.fromList posLits))
                in
                  List.app (fn (p, pLit) =>
                    let
                      val off = IntInf.toInt (IntInf.- (p, minIdx))
                      val elemLits = Vector.sub (arrLits, off)
                      fun link u =
                        if u >= nU then ()
                        else
                          let
                            val tl = Vector.sub (tgtLits, u)
                            val el = Vector.sub (elemLits, u)
                          in
                            addImplication ([pLit, el], tl);
                            addImplication ([pLit, tl], el);
                            link (u + 1)
                          end
                    in link 0 end) (ListPair.zip (validPos, posLits))
                end
            end

          (* 6. Set Constraints (Constant & Variable Sets via Boolean Vectors) *)
          else if nm = "set_in" orelse nm = "int_in" then
            (case arg 1 of
               RSetConst xs =>
                 let val dom = FdDomain.fromList xs
                 in
                   if FdDomain.isEmpty dom then addUnsat ()
                   else
                     case asVarOrConst (arg 0) of
                       (NONE, c) => if FdDomain.member (dom, c) then () else addUnsat ()
                     | (SOME v, _) => addLinearDom ([], [(one, v)], dom)
                 end
             | RSetVar sv =>
                 let
                   val univDom = FdDomain.fromList (Vector.foldr (op ::) [] (#elems sv))
                   val k = Vector.length (#elems sv)
                 in
                   if k = 0 then addUnsat ()
                   else
                     case asVarOrConst (arg 0) of
                       (NONE, c) =>
                         let
                           fun findPos i =
                             if i >= k then NONE
                             else if Vector.sub (#elems sv, i) = c then SOME (Vector.sub (#lits sv, i))
                             else findPos (i + 1)
                         in
                           case findPos 0 of
                             NONE => addUnsat ()
                           | SOME l => addImplication ([], l)
                         end
                     | (SOME v, _) =>
                         let
                           val () = addLinearDom ([], [(one, v)], univDom)
                           fun forbid i =
                             if i >= k then ()
                             else
                               let
                                 val u = Vector.sub (#elems sv, i)
                                 val l = Vector.sub (#lits sv, i)
                               in
                                 addLinearDom ([M.notLit l], [(one, v)], FdDomain.complement (FdDomain.singleton u));
                                 forbid (i + 1)
                               end
                         in forbid 0 end
                 end
             | _ => E.fail (E.InvalidConstraint, "FlatZinc set_in expected set as 2nd argument"))
          else if nm = "set_in_negated" orelse nm = "int_not_in" orelse nm = "set_not_in" then
            (case arg 1 of
               RSetConst xs =>
                 let val dom = FdDomain.complement (FdDomain.fromList xs)
                 in
                   case asVarOrConst (arg 0) of
                     (NONE, c) => if FdDomain.member (dom, c) then () else addUnsat ()
                   | (SOME v, _) => addLinearDom ([], [(one, v)], dom)
                 end
             | RSetVar sv =>
                 let val k = Vector.length (#elems sv)
                 in
                   case asVarOrConst (arg 0) of
                     (NONE, c) =>
                       let
                         fun scan i =
                           if i >= k then ()
                           else if Vector.sub (#elems sv, i) = c then
                             addImplication ([], M.notLit (Vector.sub (#lits sv, i)))
                           else scan (i + 1)
                       in scan 0 end
                   | (SOME v, _) =>
                       let
                         fun forbid i =
                           if i >= k then ()
                           else
                             let
                               val u = Vector.sub (#elems sv, i)
                               val l = Vector.sub (#lits sv, i)
                             in
                               addLinearDom ([l], [(one, v)], FdDomain.complement (FdDomain.singleton u));
                               forbid (i + 1)
                             end
                       in forbid 0 end
                 end
             | _ => E.fail (E.InvalidConstraint, "FlatZinc set_not_in expected set"))
          else if nm = "set_in_reif" then
            let val r = asVar (arg 2)
            in
              case arg 1 of
                RSetConst xs =>
                  let val dom = FdDomain.fromList xs
                  in
                    case asVarOrConst (arg 0) of
                      (NONE, c) =>
                        addImplication ([], if FdDomain.member (dom, c) then r else M.notLit r)
                    | (SOME v, _) => addFullReifLinear (r, [(one, v)], dom)
                  end
              | RSetVar sv =>
                  let
                    val k = Vector.length (#elems sv)
                    val univDom = FdDomain.fromList (Vector.foldr (op ::) [] (#elems sv))
                  in
                    if k = 0 then addImplication ([], M.notLit r)
                    else
                      case asVarOrConst (arg 0) of
                        (NONE, c) =>
                          let
                            fun findPos i =
                              if i >= k then NONE
                              else if Vector.sub (#elems sv, i) = c then SOME (Vector.sub (#lits sv, i))
                              else findPos (i + 1)
                          in
                            case findPos 0 of
                              NONE => addImplication ([], M.notLit r)
                            | SOME l => addLinearDom ([], [(one, l), (IntInf.~ one, r)], FdDomain.singleton zero)
                          end
                      | (SOME v, _) =>
                          let
                            val () = addLinearDom ([r], [(one, v)], univDom)
                            fun link i =
                              if i >= k then ()
                              else
                                let
                                  val u = Vector.sub (#elems sv, i)
                                  val sl = Vector.sub (#lits sv, i)
                                  val eqL = getOrCreateEqLit (v, u)
                                in
                                  addImplication ([r, M.notLit sl], M.notLit eqL);
                                  addImplication ([M.notLit r, sl], M.notLit eqL);
                                  link (i + 1)
                                end
                          in link 0 end
                  end
              | _ => E.fail (E.InvalidConstraint, "FlatZinc set_in_reif expected set")
            end
          else if nm = "set_card" then
            let
              val sv = asSetVar (arg 0)
              val lTerms = Vector.foldr (fn (l, acc) => (one, l) :: acc) [] (#lits sv)
            in
              case asVarOrConst (arg 1) of
                (NONE, c) => addLinearDom ([], lTerms, FdDomain.singleton c)
              | (SOME cv, _) => addLinearDom ([], (IntInf.~ one, cv) :: lTerms, FdDomain.singleton zero)
            end
          else if nm = "set_eq" orelse nm = "set_subset" orelse nm = "set_superset" then
            let
              val (_, lvList) = putSetsInCommonDomain [asSetVar (arg 0), asSetVar (arg 1)]
              val (xs, ys) =
                case lvList of [a, b] => (a, b) | _ => (Vector.fromList [], Vector.fromList [])
              val k = Vector.length xs
              fun loop i =
                if i >= k then ()
                else
                  let val xl = Vector.sub (xs, i) val yl = Vector.sub (ys, i)
                  in
                    if nm = "set_eq" then addLinearDom ([], [(one, xl), (IntInf.~ one, yl)], FdDomain.singleton zero)
                    else if nm = "set_subset" then addImplication ([xl], yl)
                    else addImplication ([yl], xl);
                    loop (i + 1)
                  end
            in loop 0 end
          else if nm = "set_ne" then
            let
              val (_, lvList) = putSetsInCommonDomain [asSetVar (arg 0), asSetVar (arg 1)]
            in
              case lvList of
                [xs, ys] => addLitVectorsNotEqual (xs, ys)
              | _ => ()
            end
          else if nm = "set_eq_reif" orelse nm = "set_ne_reif"
                  orelse nm = "set_subset_reif" orelse nm = "set_superset_reif" then
            let
              val (_, lvList) = putSetsInCommonDomain [asSetVar (arg 0), asSetVar (arg 1)]
              val (xs, ys) =
                case lvList of [a, b] => (a, b) | _ => (Vector.fromList [], Vector.fromList [])
              val rRaw = asVar (arg 2)
              val r = if nm = "set_ne_reif" then M.notLit rRaw else rRaw
              val k = Vector.length xs
              val bitLits =
                List.tabulate (k, fn i =>
                  let val xl = Vector.sub (xs, i) val yl = Vector.sub (ys, i)
                  in
                    if nm = "set_eq_reif" orelse nm = "set_ne_reif" then getOrCreateVarEqVar (xl, yl)
                    else if nm = "set_subset_reif" then getOrCreateVarLeVar (xl, yl)
                    else getOrCreateVarLeVar (yl, xl)
                  end)
            in
              if List.null bitLits then addImplication ([], r)
              else
                (addEnfCon ([r], M.BoolAnd (Vector.fromList bitLits));
                 addEnfCon ([M.notLit r], M.BoolOr (Vector.fromList (List.map M.notLit bitLits))))
            end
          else if nm = "set_union" orelse nm = "set_intersect" orelse nm = "set_diff" orelse nm = "set_symdiff" then
            let
              val (_, lvList) = putSetsInCommonDomain [asSetVar (arg 0), asSetVar (arg 1), asSetVar (arg 2)]
              val (xs, ys, rs) =
                case lvList of
                  [a, b, c] => (a, b, c)
                | _ => (Vector.fromList [], Vector.fromList [], Vector.fromList [])
              val k = Vector.length xs
              fun loop i =
                if i >= k then ()
                else
                  let
                    val xl = Vector.sub (xs, i)
                    val yl = Vector.sub (ys, i)
                    val rl = Vector.sub (rs, i)
                  in
                    if nm = "set_union" then addVarOrVar (xl, yl, rl)
                    else if nm = "set_intersect" then addVarAndVar (xl, yl, rl)
                    else if nm = "set_symdiff" then addVarXorVar (xl, yl, rl)
                    else (* set_diff: rl <=> xl /\ not yl *)
                      (addImplication ([rl], xl);
                       addImplication ([rl], M.notLit yl);
                       addImplication ([xl, M.notLit yl], rl));
                    loop (i + 1)
                  end
            in loop 0 end
          else if nm = "set_le" orelse nm = "set_lt" orelse nm = "set_le_reif" orelse nm = "set_lt_reif" then
            let
              val (_, lvList) = putSetsInCommonDomain [asSetVar (arg 0), asSetVar (arg 1)]
              val (ox, oy) =
                case lvList of [a, b] => (a, b) | _ => (Vector.fromList [], Vector.fromList [])
              val k = Vector.length ox
              fun interleave (orig : M.lit vector) : M.linear_expr vector =
                let
                  fun build (i, acc) =
                    if i >= k then Vector.fromList (List.rev acc)
                    else
                      let
                        val emptySuf = newBoolVar ""
                        val sufNeg = List.tabulate (k - i, fn d => M.notLit (Vector.sub (orig, i + d)))
                        val () = addEnfCon ([emptySuf], M.BoolAnd (Vector.fromList sufNeg))
                        val () = addEnfCon (sufNeg, M.BoolAnd (Vector.fromList [emptySuf]))
                      in
                        build (i + 1, M.varExpr (Vector.sub (orig, i)) :: M.varExpr emptySuf :: acc)
                      end
                in build (0, []) end
              val ex = interleave ox
              val ey = interleave oy
              val allowEq = (nm = "set_le" orelse nm = "set_le_reif")
              val isReif = (nm = "set_le_reif" orelse nm = "set_lt_reif")
            in
              if not isReif then
                addLexOrdering (ey, ex, [], allowEq)
              else
                let val r = asVar (arg 2)
                in
                  addLexOrdering (ey, ex, [r], allowEq);
                  addLexOrdering (ex, ey, [M.notLit r], not allowEq)
                end
            end
          else if nm = "fzn_disjoint" then
            let
              val (_, lvList) = putSetsInCommonDomain [asSetVar (arg 0), asSetVar (arg 1)]
              val (xs, ys) =
                case lvList of [a, b] => (a, b) | _ => (Vector.fromList [], Vector.fromList [])
              val k = Vector.length xs
              fun loop i =
                if i >= k then ()
                else
                  (addPlainCon (M.BoolOr (Vector.fromList [M.notLit (Vector.sub (xs, i)), M.notLit (Vector.sub (ys, i))]));
                   loop (i + 1))
            in loop 0 end
          else if nm = "fzn_all_disjoint" then
            let
              val svs = Vector.foldr (fn (x, acc) => asSetVar x :: acc) [] (asArray (arg 0))
              val (_, lvList) = putSetsInCommonDomain svs
              val lArr = Vector.fromList lvList
              val mS = Vector.length lArr
              val k = if mS = 0 then 0 else Vector.length (Vector.sub (lArr, 0))
              fun loop u =
                if u >= k then ()
                else
                  let val cands = Vector.tabulate (mS, fn j => Vector.sub (Vector.sub (lArr, j), u))
                  in
                    if mS >= 2 then addPlainCon (M.AtMostOne cands) else ();
                    loop (u + 1)
                  end
            in loop 0 end
          else if nm = "fzn_all_different_set" then
            let
              val svs = Vector.foldr (fn (x, acc) => asSetVar x :: acc) [] (asArray (arg 0))
              val (_, lvList) = putSetsInCommonDomain svs
              val lArr = Vector.fromList lvList
              val mS = Vector.length lArr
              fun outer i =
                if i >= mS then ()
                else
                  let
                    fun inner j =
                      if j >= mS then outer (i + 1)
                      else
                        (addLitVectorsNotEqual (Vector.sub (lArr, i), Vector.sub (lArr, j));
                         inner (j + 1))
                  in inner (i + 1) end
            in outer 0 end
          else if nm = "fzn_all_equal_set" then
            let
              val svs = Vector.foldr (fn (x, acc) => asSetVar x :: acc) [] (asArray (arg 0))
              val (_, lvList) = putSetsInCommonDomain svs
            in
              case lvList of
                [] => ()
              | [_] => ()
              | first :: rest =>
                  let val k = Vector.length first
                  in
                    List.app (fn other =>
                      let
                        fun eqLoop i =
                          if i >= k then ()
                          else
                            (addLinearDom ([], [(one, Vector.sub (first, i)), (IntInf.~ one, Vector.sub (other, i))],
                               FdDomain.singleton zero);
                             eqLoop (i + 1))
                      in eqLoop 0 end) rest
                  end
            end
          else if nm = "fzn_partition_set" then
            let
              val svs = Vector.foldr (fn (x, acc) => asSetVar x :: acc) [] (asArray (arg 0))
              val univ = asSetElems (arg 1)
              val univSet = InfSet.fromList univ
              val (valVec, lvList) = putSetsInCommonDomain svs
              val lArr = Vector.fromList lvList
              val mS = Vector.length lArr
              val k = Vector.length valVec
              val coveredSetR = ref InfSet.empty
              fun loop u =
                if u >= k then ()
                else
                  let
                    val v = Vector.sub (valVec, u)
                    val cands = Vector.tabulate (mS, fn j => Vector.sub (Vector.sub (lArr, j), u))
                  in
                    if InfSet.member (univSet, v) then
                      (coveredSetR := InfSet.add (!coveredSetR, v);
                       addPlainCon (M.ExactlyOne cands))
                    else
                      Vector.app (fn l => addImplication ([], M.notLit l)) cands;
                    loop (u + 1)
                  end
              val () = loop 0
            in
              if InfSet.size (!coveredSetR) <> InfSet.size univSet then addUnsat () else ()
            end

          (* 7. Global Constraints (`ortools_*` and `fzn_*`) *)
          else if nm = "fzn_all_different_int" orelse nm = "ortools_all_different" then
            addPlainCon (M.AllDiff (Vector.map asLinExpr (asArray (arg 0))))
          else if nm = "fzn_all_equal_int" then
            let
              val xs = asArray (arg 0)
              val k = Vector.length xs
              fun loop i =
                if i >= k then ()
                else (flattenBinRel ("plain", "eq", Vector.sub (xs, 0), Vector.sub (xs, i), NONE); loop (i + 1))
            in if k >= 2 then loop 1 else () end
          else if nm = "alldifferent_except_0" then
            let
              val xs = Vector.map asVar (asArray (arg 0))
              val k = Vector.length xs
              fun outer i =
                if i >= k then ()
                else
                  let
                    val vi = Vector.sub (xs, i)
                    val nzI = M.notLit (getOrCreateEqLit (vi, zero))
                    fun inner j =
                      if j >= k then outer (i + 1)
                      else
                        let
                          val vj = Vector.sub (xs, j)
                          val nzJ = M.notLit (getOrCreateEqLit (vj, zero))
                        in
                          addLinearDom ([nzI, nzJ], [(one, vi), (IntInf.~ one, vj)],
                            FdDomain.complement (FdDomain.singleton zero));
                          inner (j + 1)
                        end
                  in inner (i + 1) end
            in outer 0 end
          else if nm = "symmetric_all_different" then
            let
              val xs = Vector.map asLinExpr (asArray (arg 0))
              val shifted = Vector.map (fn e => M.addExpr (e, M.constExpr (IntInf.~ one))) xs
            in
              addPlainCon (M.Inverse {direct = shifted, inverse = shifted})
            end
          else if nm = "ortools_circuit" orelse nm = "ortools_subcircuit"
                  orelse nm = "fzn_circuit" orelse nm = "fzn_subcircuit" then
            let
              val xs = Vector.map asVar (asArray (arg 0))
              val n = Vector.length xs
              val minIdx = if nArgs >= 2 then asIntVal (arg 1) else one
              val isFullCircuit = (nm = "ortools_circuit" orelse nm = "fzn_circuit")
              val maxIdx = IntInf.+ (minIdx, IntInf.fromInt (n - 1))
              val tailsR = ref ([] : int list)
              val headsR = ref ([] : int list)
              val litsR = ref ([] : M.lit list)
              fun buildNode i =
                if i >= n then ()
                else
                  let
                    val v = Vector.sub (xs, i)
                    val idxVal = IntInf.+ (minIdx, IntInf.fromInt i)
                    val d0 = FdDomain.inter (M.varDomain (!cpR, v),
                      FdDomain.interval (FdDomain.Finite minIdx, FdDomain.Finite maxIdx))
                    val d1 =
                      if isFullCircuit andalso n > 1 then FdDomain.delElement (d0, idxVal)
                      else d0
                  in
                    if FdDomain.isEmpty d1 then addUnsat ()
                    else
                      let
                        val () = cpR := M.setVarDomain (v, d1) (!cpR)
                        val enc = getFullEncoding v
                      in
                        List.app (fn (valInf, l) =>
                          let val h = IntInf.toInt (IntInf.- (valInf, minIdx))
                          in
                            tailsR := i :: !tailsR;
                            headsR := h :: !headsR;
                            litsR := l :: !litsR
                          end) enc
                      end;
                    buildNode (i + 1)
                  end
              val () = buildNode 0
            in
              if n > 0 andalso not (List.null (!tailsR)) then
                addPlainCon (M.Circuit {
                  tails = Vector.fromList (List.rev (!tailsR)),
                  heads = Vector.fromList (List.rev (!headsR)),
                  literals = Vector.fromList (List.rev (!litsR))
                })
              else ()
            end
          else if nm = "ortools_inverse" orelse nm = "fzn_inverse" then
            let
              val fArr = Vector.map asLinExpr (asArray (arg 0))
              val invArr = Vector.map asLinExpr (asArray (arg 1))
              val baseF = if nArgs >= 4 then asIntVal (arg 2) else one
              val baseInv = if nArgs >= 4 then asIntVal (arg 3) else one
              val dirShifted = Vector.map (fn e => M.addExpr (e, M.constExpr (IntInf.~ baseInv))) fArr
              val invShifted = Vector.map (fn e => M.addExpr (e, M.constExpr (IntInf.~ baseF))) invArr
            in
              addPlainCon (M.Inverse {direct = dirShifted, inverse = invShifted})
            end
          else if nm = "ortools_table_int" orelse nm = "ortools_table_bool"
                  orelse nm = "fzn_table_int" orelse nm = "fzn_table_bool" then
            let
              val exprs = Vector.map asLinExpr (asArray (arg 0))
              val vals = Vector.fromList (asIntList (arg 1))
            in
              addPlainCon (M.Table {exprs = exprs, values = vals, negated = false})
            end
          else if nm = "ortools_regular" orelse nm = "fzn_regular" then
            let
              val exprs = Vector.map asLinExpr (asArray (arg 0))
              val numStates = IntInf.toInt (asIntVal (arg 1))
              val numSyms = IntInf.toInt (asIntVal (arg 2))
              val transFlat = Vector.fromList (asIntList (arg 3))
              val q0 = asIntVal (arg 4)
              val finals = asSetElems (arg 5)
              val tailsR = ref ([] : IntInf.int list)
              val headsR = ref ([] : IntInf.int list)
              val labelsR = ref ([] : IntInf.int list)
              fun buildS (s, pos) =
                if s > numStates then ()
                else
                  let
                    fun buildSym (sym, p) =
                      if sym > numSyms then buildS (s + 1, p)
                      else
                        let val nxt = Vector.sub (transFlat, p)
                        in
                          if nxt <> zero then
                            (tailsR := IntInf.fromInt s :: !tailsR;
                             labelsR := IntInf.fromInt sym :: !labelsR;
                             headsR := nxt :: !headsR)
                          else ();
                          buildSym (sym + 1, p + 1)
                        end
                  in buildSym (1, pos) end
              val () =
                if Vector.length transFlat <> numStates * numSyms then
                  E.fail (E.InvalidConstraint, "FlatZinc regular transition table size mismatch")
                else buildS (1, 0)
            in
              addPlainCon (M.Automaton {
                startingState = q0,
                finalStates = Vector.fromList finals,
                transitionTail = Vector.fromList (List.rev (!tailsR)),
                transitionHead = Vector.fromList (List.rev (!headsR)),
                transitionLabel = Vector.fromList (List.rev (!labelsR)),
                exprs = exprs
              })
            end
          else if nm = "fzn_disjunctive_strict" then
            let
              val starts = asArray (arg 0)
              val durs = asArray (arg 1)
              val k = Vector.length starts
              val ivs = Vector.tabulate (k, fn i => makeInterval (Vector.sub (starts, i), Vector.sub (durs, i), NONE))
            in
              addPlainCon (M.NoOverlap ivs)
            end
          else if nm = "fzn_disjunctive" then
            let
              val starts = asArray (arg 0)
              val durs = asArray (arg 1)
              val k = Vector.length starts
              val ivs = Vector.tabulate (k, fn i => makeInterval (Vector.sub (starts, i), Vector.sub (durs, i), NONE))
              val dems = Vector.tabulate (k, fn _ => M.constExpr one)
            in
              addPlainCon (M.Cumulative {capacity = M.constExpr one, intervals = ivs, demands = dems})
            end
          else if nm = "ortools_disjunctive_strict_opt" then
            let
              val occs = asArray (arg 0)
              val starts = asArray (arg 1)
              val durs = asArray (arg 2)
              val k = Vector.length starts
              val ivs =
                Vector.tabulate (k, fn i =>
                  makeInterval (Vector.sub (starts, i), Vector.sub (durs, i), SOME (asVar (Vector.sub (occs, i)))))
            in
              addPlainCon (M.NoOverlap ivs)
            end
          else if nm = "fzn_cumulative" orelse nm = "fixed_cumulative"
                  orelse nm = "var_cumulative" orelse nm = "variable_cumulative" then
            let
              val starts = asArray (arg 0)
              val durs = asArray (arg 1)
              val dems = asArray (arg 2)
              val cap = asLinExpr (arg 3)
              val k = Vector.length starts
              val ivs = Vector.tabulate (k, fn i => makeInterval (Vector.sub (starts, i), Vector.sub (durs, i), NONE))
              val demExprs = Vector.map asLinExpr dems
            in
              addPlainCon (M.Cumulative {capacity = cap, intervals = ivs, demands = demExprs})
            end
          else if nm = "ortools_cumulative_opt" then
            let
              val occs = asArray (arg 0)
              val starts = asArray (arg 1)
              val durs = asArray (arg 2)
              val dems = asArray (arg 3)
              val cap = asLinExpr (arg 4)
              val k = Vector.length starts
              val ivs =
                Vector.tabulate (k, fn i =>
                  makeInterval (Vector.sub (starts, i), Vector.sub (durs, i), SOME (asVar (Vector.sub (occs, i)))))
              val demExprs = Vector.map asLinExpr dems
            in
              addPlainCon (M.Cumulative {capacity = cap, intervals = ivs, demands = demExprs})
            end
          else if nm = "fzn_diffn" orelse nm = "fzn_diffn_nonstrict" then
            let
              val isStrict = (nm = "fzn_diffn")
              val xs = asArray (arg 0)
              val ys = asArray (arg 1)
              val dxs = asArray (arg 2)
              val dys = asArray (arg 3)
              val k = Vector.length xs
              val xIvs =
                Vector.tabulate (k, fn i =>
                  let
                    val opt = if isStrict then NONE else SOME (nonZeroLit (Vector.sub (dxs, i)))
                  in makeInterval (Vector.sub (xs, i), Vector.sub (dxs, i), opt) end)
              val yIvs =
                Vector.tabulate (k, fn i =>
                  let
                    val opt = if isStrict then NONE else SOME (nonZeroLit (Vector.sub (dys, i)))
                  in makeInterval (Vector.sub (ys, i), Vector.sub (dys, i), opt) end)
            in
              addPlainCon (M.NoOverlap2D {xIntervals = xIvs, yIntervals = yIvs})
            end
          else if nm = "ortools_lex_less_int" orelse nm = "ortools_lex_less_bool"
                  orelse nm = "fzn_lex_less_int" orelse nm = "fzn_lex_less_bool" then
            addLexOrdering (Vector.map asLinExpr (asArray (arg 0)),
                            Vector.map asLinExpr (asArray (arg 1)), [], false)
          else if nm = "ortools_lex_lesseq_int" orelse nm = "ortools_lex_lesseq_bool"
                  orelse nm = "fzn_lex_lesseq_int" orelse nm = "fzn_lex_lesseq_bool" then
            addLexOrdering (Vector.map asLinExpr (asArray (arg 0)),
                            Vector.map asLinExpr (asArray (arg 1)), [], true)
          else if nm = "ortools_count_eq_cst" orelse nm = "ortools_count_eq"
                  orelse nm = "fzn_count_eq" orelse nm = "count_eq" orelse nm = "count"
                  orelse nm = "count_leq" orelse nm = "count_lt"
                  orelse nm = "count_geq" orelse nm = "count_gt" orelse nm = "count_neq" then
            let
              val xs = asArray (arg 0)
              val yR = arg 1
              val cR = arg 2
              val k = Vector.length xs
              val (fixedCnt, lits) =
                let
                  fun go (i, fc, acc) =
                    if i >= k then (fc, acc)
                    else
                      let val xi = Vector.sub (xs, i)
                      in
                        case (asVarOrConst xi, asVarOrConst yR) of
                          ((NONE, vx), (NONE, vy)) =>
                            go (i + 1, if vx = vy then IntInf.+ (fc, one) else fc, acc)
                        | ((SOME v, _), (NONE, vy)) =>
                            go (i + 1, fc, getOrCreateEqLit (v, vy) :: acc)
                        | ((NONE, vx), (SOME vy, _)) =>
                            go (i + 1, fc, getOrCreateEqLit (vy, vx) :: acc)
                        | ((SOME vx, _), (SOME vy, _)) =>
                            go (i + 1, fc, getOrCreateVarEqVar (vx, vy) :: acc)
                      end
                in go (0, zero, []) end
              val termsBase = List.map (fn l => (one, l)) lits
              val (terms, rhs) =
                case asVarOrConst cR of
                  (NONE, cVal) => (termsBase, IntInf.- (cVal, fixedCnt))
                | (SOME cv, _) => ((IntInf.~ one, cv) :: termsBase, IntInf.~ fixedCnt)
              (* Note: in FlatZinc count_leq(x, y, c) means c <= count(x, y), i.e., count >= c! *)
              val rel =
                if nm = "count_leq" then "ge"
                else if nm = "count_lt" then "gt"
                else if nm = "count_geq" then "le"
                else if nm = "count_gt" then "lt"
                else if nm = "count_neq" then "ne"
                else "eq"
            in
              addLinearRel ("plain", rel, terms, rhs, NONE)
            end
          else if nm = "at_most_int" then
            let
              val nVal = asIntVal (arg 0)
              val xs = asArray (arg 1)
              val vVal = asIntVal (arg 2)
              val lits =
                Vector.foldr (fn (xr, acc) =>
                  case asVarOrConst xr of
                    (NONE, k) => if k = vVal then constVar one :: acc else acc
                  | (SOME v, _) => getOrCreateEqLit (v, vVal) :: acc) [] xs
            in
              addLinearDom ([], List.map (fn l => (one, l)) lits,
                FdDomain.interval (FdDomain.NegInf, FdDomain.Finite nVal))
            end
          else if nm = "among" then
            let
              val nR = arg 0
              val xs = asArray (arg 1)
              val sSet = InfSet.fromList (asSetElems (arg 2))
              val sDom = FdDomain.fromList (InfSet.toList sSet)
              val bTerms =
                Vector.foldr (fn (xr, acc) =>
                  case asVarOrConst xr of
                    (NONE, k) => if InfSet.member (sSet, k) then (one, constVar one) :: acc else acc
                  | (SOME v, _) =>
                      let
                        val b = newBoolVar ""
                        val () = addFullReifLinear (b, [(one, v)], sDom)
                      in (one, b) :: acc end) [] xs
            in
              case asVarOrConst nR of
                (NONE, nv) => addLinearDom ([], bTerms, FdDomain.singleton nv)
              | (SOME nv, _) => addLinearDom ([], (IntInf.~ one, nv) :: bTerms, FdDomain.singleton zero)
            end
          else if nm = "ortools_global_cardinality"
                  orelse nm = "fzn_global_cardinality"
                  orelse nm = "fzn_global_cardinality_closed" then
            let
              val xs = Vector.map asVar (asArray (arg 0))
              val cover = Vector.fromList (asIntList (arg 1))
              val counts = asArray (arg 2)
              val isClosed =
                if nm = "ortools_global_cardinality" then asIntVal (arg 3) <> zero
                else nm = "fzn_global_cardinality_closed"
              val coverSet = InfSet.fromList (Vector.foldr (op ::) [] cover)
              val valToLitsR = ref (InfMap.empty : M.lit list InfMap.map)
              val () = Vector.app (fn xv =>
                let val enc = getFullEncoding xv
                in
                  List.app (fn (v, l) =>
                    if InfSet.member (coverSet, v) then
                      let val prev = Option.getOpt (InfMap.find (!valToLitsR, v), [])
                      in valToLitsR := InfMap.insert (!valToLitsR, v, l :: prev) end
                    else if isClosed then addImplication ([], M.notLit l)
                    else ()) enc
                end) xs
              val k = Vector.length cover
              fun addCard i =
                if i >= k then ()
                else
                  let
                    val v = Vector.sub (cover, i)
                    val lits = Option.getOpt (InfMap.find (!valToLitsR, v), [])
                    val ts = List.map (fn l => (one, l)) lits
                  in
                    (case asVarOrConst (Vector.sub (counts, i)) of
                       (NONE, c) => addLinearDom ([], ts, FdDomain.singleton c)
                     | (SOME cv, _) => addLinearDom ([], (IntInf.~ one, cv) :: ts, FdDomain.singleton zero));
                    addCard (i + 1)
                  end
            in addCard 0 end
          else if nm = "ortools_global_cardinality_low_up"
                  orelse nm = "fzn_global_cardinality_low_up"
                  orelse nm = "fzn_global_cardinality_low_up_closed" then
            let
              val xs = Vector.map asVar (asArray (arg 0))
              val cover = Vector.fromList (asIntList (arg 1))
              val lbs = Vector.fromList (asIntList (arg 2))
              val ubs = Vector.fromList (asIntList (arg 3))
              val isClosed =
                if nm = "ortools_global_cardinality_low_up" then asIntVal (arg 4) <> zero
                else nm = "fzn_global_cardinality_low_up_closed"
              val coverSet = InfSet.fromList (Vector.foldr (op ::) [] cover)
              val valToLitsR = ref (InfMap.empty : M.lit list InfMap.map)
              val () = Vector.app (fn xv =>
                let val enc = getFullEncoding xv
                in
                  List.app (fn (v, l) =>
                    if InfSet.member (coverSet, v) then
                      let val prev = Option.getOpt (InfMap.find (!valToLitsR, v), [])
                      in valToLitsR := InfMap.insert (!valToLitsR, v, l :: prev) end
                    else if isClosed then addImplication ([], M.notLit l)
                    else ()) enc
                end) xs
              val k = Vector.length cover
              fun addCard i =
                if i >= k then ()
                else
                  let
                    val v = Vector.sub (cover, i)
                    val lits = Option.getOpt (InfMap.find (!valToLitsR, v), [])
                    val ts = List.map (fn l => (one, l)) lits
                  in
                    addLinearDom ([], ts,
                      FdDomain.interval (FdDomain.Finite (Vector.sub (lbs, i)),
                                         FdDomain.Finite (Vector.sub (ubs, i))));
                    addCard (i + 1)
                  end
            in addCard 0 end
          else if nm = "ortools_network_flow" orelse nm = "fzn_network_flow"
                  orelse nm = "ortools_network_flow_cost" orelse nm = "fzn_network_flow_cost" then
            let
              val arcs = Vector.fromList (asIntList (arg 0))
              val balance = Vector.fromList (asIntList (arg 1))
              val (baseNode, flowArr, costSpecOpt) =
                if nm = "ortools_network_flow" then
                  (asIntVal (arg 2), asArray (arg 3), NONE)
                else if nm = "fzn_network_flow" then
                  (one, asArray (arg 2), NONE)
                else if nm = "ortools_network_flow_cost" then
                  (asIntVal (arg 2), asArray (arg 3), SOME (Vector.fromList (asIntList (arg 4)), arg 5))
                else
                  (* fzn_network_flow_cost(arc, balance, weight, flow, cost) *)
                  (one, asArray (arg 3), SOME (Vector.fromList (asIntList (arg 2)), arg 4))
              val nNodes = Vector.length balance
              val nArcs = Vector.length arcs div 2
              val nodeTerms = Array.array (nNodes, ([] : (IntInf.int * int) list))
              fun addArc a =
                if a >= nArcs then ()
                else
                  let
                    val t = IntInf.toInt (IntInf.- (Vector.sub (arcs, 2 * a), baseNode))
                    val h = IntInf.toInt (IntInf.- (Vector.sub (arcs, 2 * a + 1), baseNode))
                    val fv = asVar (Vector.sub (flowArr, a))
                  in
                    if t <> h then
                      (Array.update (nodeTerms, t, (one, fv) :: Array.sub (nodeTerms, t));
                       Array.update (nodeTerms, h, (IntInf.~ one, fv) :: Array.sub (nodeTerms, h)))
                    else ();
                    addArc (a + 1)
                  end
              val () = addArc 0
              fun addNodeCon n =
                if n >= nNodes then ()
                else
                  (addLinearDom ([], Array.sub (nodeTerms, n), FdDomain.singleton (Vector.sub (balance, n)));
                   addNodeCon (n + 1))
              val () = addNodeCon 0
            in
              case costSpecOpt of
                NONE => ()
              | SOME (weights, costR) =>
                  let
                    val costTerms =
                      List.tabulate (nArcs, fn a => (Vector.sub (weights, a), asVar (Vector.sub (flowArr, a))))
                  in
                    case asVarOrConst costR of
                      (NONE, cVal) => addLinearDom ([], costTerms, FdDomain.singleton cVal)
                    | (SOME cv, _) => addLinearDom ([], (IntInf.~ one, cv) :: costTerms, FdDomain.singleton zero)
                  end
            end
          else if nm = "ortools_nvalue" orelse nm = "fzn_nvalue" then
            let
              val nR = arg 0
              val xs = Vector.map asVar (asArray (arg 1))
              val valToLitsR = ref (InfMap.empty : M.lit list InfMap.map)
              val () = Vector.app (fn xv =>
                List.app (fn (v, l) =>
                  let val prev = Option.getOpt (InfMap.find (!valToLitsR, v), [])
                  in valToLitsR := InfMap.insert (!valToLitsR, v, l :: prev) end) (getFullEncoding xv)) xs
              val presentTerms =
                List.map (fn (_, lits) =>
                  let
                    val p = newBoolVar ""
                    val () = List.app (fn l => addImplication ([l], p)) lits
                    val () = addEnfCon ([p], M.BoolOr (Vector.fromList lits))
                  in (one, p) end) (InfMap.toList (!valToLitsR))
            in
              case asVarOrConst nR of
                (NONE, nv) => addLinearDom ([], presentTerms, FdDomain.singleton nv)
              | (SOME nv, _) => addLinearDom ([], (IntInf.~ one, nv) :: presentTerms, FdDomain.singleton zero)
            end
          else if nm = "fzn_value_precede_int" orelse nm = "ortools_precede_chain_int"
                  orelse nm = "fzn_seq_precede_chain_int" then
            let
              fun addPairPrecede (beforeVal : IntInf.int, afterVal : IntInf.int, xs : int vector) =
                let
                  val k = Vector.length xs
                  val hold = Vector.tabulate (k, fn i => if i = 0 then constVar zero else newBoolVar "")
                  fun loop i =
                    if i >= k then ()
                    else
                      let
                        val isB = getOrCreateEqLit (Vector.sub (xs, i), beforeVal)
                        val isA = getOrCreateEqLit (Vector.sub (xs, i), afterVal)
                        val hi = Vector.sub (hold, i)
                      in
                        if i + 1 < k then
                          let val hNext = Vector.sub (hold, i + 1)
                          in
                            addImplication ([isB], hNext);
                            addLinearDom ([M.notLit isB], [(one, hi), (IntInf.~ one, hNext)], FdDomain.singleton zero)
                          end
                        else ();
                        addImplication ([M.notLit hi], M.notLit isA);
                        loop (i + 1)
                      end
                in if k > 0 then loop 0 else () end
            in
              if nm = "fzn_value_precede_int" then
                addPairPrecede (asIntVal (arg 0), asIntVal (arg 1), Vector.map asVar (asArray (arg 2)))
              else
                let
                  val (chain, xs) =
                    if nm = "ortools_precede_chain_int" then
                      (asIntList (arg 0), Vector.map asVar (asArray (arg 1)))
                    else
                      let
                        val xsV = Vector.map asVar (asArray (arg 0))
                        val mx =
                          Vector.foldl (fn (v, acc) =>
                            case FdDomain.max (M.varDomain (!cpR, v)) of
                              FdDomain.Finite hi => IntInf.max (acc, hi)
                            | _ => acc) one xsV
                      in (expandRange (lim, one, mx), xsV) end
                  fun walk [] = ()
                    | walk [_] = ()
                    | walk (a :: (rest as b :: _)) = (addPairPrecede (a, b, xs); walk rest)
                in walk chain end
            end
          else if nm = "ortools_bin_packing" orelse nm = "fzn_bin_packing" then
            let
              val cap = asIntVal (arg 0)
              val bins = Vector.map asVar (asArray (arg 1))
              val weights = Vector.fromList (asIntList (arg 2))
              val k = Vector.length bins
              val allBinsR = ref InfSet.empty
              val encs =
                Vector.tabulate (k, fn p =>
                  let
                    val enc = getFullEncoding (Vector.sub (bins, p))
                    val () = List.app (fn (b, _) => allBinsR := InfSet.add (!allBinsR, b)) enc
                  in
                    List.foldl (fn ((b, l), m) => InfMap.insert (m, b, l)) InfMap.empty enc
                  end)
            in
              List.app (fn b =>
                let
                  fun collect (p, acc) =
                    if p >= k then acc
                    else
                      case InfMap.find (Vector.sub (encs, p), b) of
                        NONE => collect (p + 1, acc)
                      | SOME l => collect (p + 1, (Vector.sub (weights, p), l) :: acc)
                in
                  addLinearDom ([], collect (0, []),
                    FdDomain.interval (FdDomain.Finite zero, FdDomain.Finite cap))
                end) (InfSet.toList (!allBinsR))
            end
          else if nm = "ortools_bin_packing_capa" orelse nm = "fzn_bin_packing_capa" then
            let
              val caps = Vector.fromList (asIntList (arg 0))
              val bins = Vector.map asVar (asArray (arg 1))
              val (binIds, weights) =
                if nm = "ortools_bin_packing_capa" then
                  (asSetElems (arg 2), Vector.fromList (asIntList (arg 3)))
                else
                  (expandRange (lim, one, IntInf.fromInt (Vector.length caps)), Vector.fromList (asIntList (arg 2)))
              val binSet = InfSet.fromList binIds
              val k = Vector.length bins
              val encs =
                Vector.tabulate (k, fn p =>
                  let
                    val enc = getFullEncoding (Vector.sub (bins, p))
                    val () = List.app (fn (b, l) =>
                      if InfSet.member (binSet, b) then () else addImplication ([], M.notLit l)) enc
                  in List.foldl (fn ((b, l), m) => InfMap.insert (m, b, l)) InfMap.empty enc end)
              val firstB = case binIds of [] => one | h :: _ => h
            in
              List.app (fn b =>
                let
                  val off = IntInf.toInt (IntInf.- (b, firstB))
                  fun collect (p, acc) =
                    if p >= k then acc
                    else
                      case InfMap.find (Vector.sub (encs, p), b) of
                        NONE => collect (p + 1, acc)
                      | SOME l => collect (p + 1, (Vector.sub (weights, p), l) :: acc)
                in
                  addLinearDom ([], collect (0, []),
                    FdDomain.interval (FdDomain.Finite zero, FdDomain.Finite (Vector.sub (caps, off))))
                end) binIds
            end
          else if nm = "ortools_bin_packing_load" orelse nm = "fzn_bin_packing_load" then
            let
              val loads = asArray (arg 0)
              val bins = Vector.map asVar (asArray (arg 1))
              val (binIds, weights) =
                if nm = "ortools_bin_packing_load" then
                  (asSetElems (arg 2), Vector.fromList (asIntList (arg 3)))
                else
                  (expandRange (lim, one, IntInf.fromInt (Vector.length loads)), Vector.fromList (asIntList (arg 2)))
              val binSet = InfSet.fromList binIds
              val k = Vector.length bins
              val encs =
                Vector.tabulate (k, fn p =>
                  let
                    val enc = getFullEncoding (Vector.sub (bins, p))
                    val () = List.app (fn (b, l) =>
                      if InfSet.member (binSet, b) then () else addImplication ([], M.notLit l)) enc
                  in List.foldl (fn ((b, l), m) => InfMap.insert (m, b, l)) InfMap.empty enc end)
              val firstB = case binIds of [] => one | h :: _ => h
            in
              List.app (fn b =>
                let
                  val off = IntInf.toInt (IntInf.- (b, firstB))
                  fun collect (p, acc) =
                    if p >= k then acc
                    else
                      case InfMap.find (Vector.sub (encs, p), b) of
                        NONE => collect (p + 1, acc)
                      | SOME l => collect (p + 1, (Vector.sub (weights, p), l) :: acc)
                  val ts = collect (0, [])
                in
                  case asVarOrConst (Vector.sub (loads, off)) of
                    (NONE, lv) => addLinearDom ([], ts, FdDomain.singleton lv)
                  | (SOME lv, _) => addLinearDom ([], (IntInf.~ one, lv) :: ts, FdDomain.singleton zero)
                end) binIds
            end
          else if nm = "ortools_arg_max_int" orelse nm = "ortools_arg_max_bool"
                  orelse nm = "maximum_arg_int" orelse nm = "minimum_arg_int"
                  orelse nm = "fzn_maximum_arg_int" orelse nm = "fzn_minimum_arg_int"
                  orelse nm = "fzn_maximum_arg_bool" orelse nm = "fzn_minimum_arg_bool" then
            let
              val xs = Vector.map asVar (asArray (arg 0))
              val z = asVar (arg 1)
              val (minIdx, mult) =
                if nm = "ortools_arg_max_int" orelse nm = "ortools_arg_max_bool" then
                  (asIntVal (arg 2), asIntVal (arg 3))
                else if nm = "minimum_arg_int" orelse nm = "fzn_minimum_arg_int" orelse nm = "fzn_minimum_arg_bool" then
                  (one, IntInf.~ one)
                else (one, one)
              val n = Vector.length xs
              val nInf = IntInf.fromInt n
              val coeff = IntInf.* (nInf, mult)
            in
              if n = 0 then addUnsat ()
              else
                let
                  val exprs =
                    Vector.tabulate (n, fn i =>
                      M.affineExpr (coeff, Vector.sub (xs, i), IntInf.fromInt (n - i)))
                  val (minR, maxR) =
                    let
                      fun mm (i, loA, hiA) =
                        if i >= n then (loA, hiA)
                        else
                          let
                            val dom = M.varDomain (!cpR, Vector.sub (xs, i))
                            val dLo = case FdDomain.min dom of FdDomain.Finite a => a | _ => defaultIntLo
                            val dHi = case FdDomain.max dom of FdDomain.Finite b => b | _ => defaultIntHi
                            val off = IntInf.fromInt (n - i)
                            val e1 = IntInf.+ (IntInf.* (coeff, dLo), off)
                            val e2 = IntInf.+ (IntInf.* (coeff, dHi), off)
                            val loI = IntInf.min (e1, e2)
                            val hiI = IntInf.max (e1, e2)
                          in
                            if i = 0 then mm (1, loI, hiI)
                            else mm (i + 1, IntInf.min (loA, loI), IntInf.max (hiA, hiI))
                          end
                    in mm (0, zero, zero) end
                  val maxV = addCpVar ("", FdDomain.interval (FdDomain.Finite minR, FdDomain.Finite maxR))
                  val () = addPlainCon (M.LinMax {target = M.varExpr maxV, exprs = exprs})
                  val zEnc = getFullEncoding z
                in
                  List.app (fn (zVal, zLit) =>
                    let val offInf = IntInf.- (zVal, minIdx)
                    in
                      if IntInf.< (offInf, zero) orelse IntInf.>= (offInf, nInf) then
                        addImplication ([], M.notLit zLit)
                      else
                        let
                          val idx = IntInf.toInt offInf
                          val targetDiff = IntInf.fromInt (idx - n)
                          val ts = [(coeff, Vector.sub (xs, idx)), (IntInf.~ one, maxV)]
                        in
                          addLinearDom ([zLit], ts, FdDomain.singleton targetDiff);
                          addLinearDom ([M.notLit zLit], ts,
                            FdDomain.interval (FdDomain.NegInf, FdDomain.Finite (IntInf.- (targetDiff, one))))
                        end
                    end) zEnc
                end
            end
          else if nm = "sliding_sum" then
            let
              val low = asIntVal (arg 0)
              val up = asIntVal (arg 1)
              val seq = IntInf.toInt (asIntVal (arg 2))
              val xs = asArray (arg 3)
              val k = Vector.length xs
              fun slide i =
                if i + seq > k then ()
                else
                  let
                    fun terms (j, ts, shift) =
                      if j >= i + seq then (ts, shift)
                      else
                        case asVarOrConst (Vector.sub (xs, j)) of
                          (NONE, c) => terms (j + 1, ts, IntInf.+ (shift, c))
                        | (SOME v, _) => terms (j + 1, (one, v) :: ts, shift)
                    val (ts, sh) = terms (i, [], zero)
                  in
                    addLinearDom ([], ts,
                      FdDomain.interval (FdDomain.Finite (IntInf.- (low, sh)),
                                         FdDomain.Finite (IntInf.- (up, sh))));
                    slide (i + 1)
                  end
            in slide 0 end
          else if nm = "sort" then
            let
              val xs = asArray (arg 0)
              val ys = asArray (arg 1)
              val k = Vector.length xs
              (* y is non-decreasing and a permutation of x via permutation indices p[0..k-1] *)
              fun mono i =
                if i + 1 >= k then ()
                else (flattenBinRel ("plain", "le", Vector.sub (ys, i), Vector.sub (ys, i + 1), NONE); mono (i + 1))
              val () = mono 0
              val pDom = FdDomain.interval (FdDomain.Finite zero, FdDomain.Finite (IntInf.fromInt (k - 1)))
              val ps = Vector.tabulate (k, fn _ => addCpVar ("", pDom))
              val () = if k > 0 then addPlainCon (M.AllDiff (Vector.map M.varExpr ps)) else ()
              val xExprs = Vector.map asLinExpr xs
              fun link i =
                if i >= k then ()
                else
                  (addPlainCon (M.Element {
                     index = M.varExpr (Vector.sub (ps, i)),
                     target = asLinExpr (Vector.sub (ys, i)),
                     exprs = xExprs
                   });
                   link (i + 1))
            in link 0 end
          else
            E.fail (E.InvalidConstraint, "FlatZinc unsupported predicate '" ^ nm ^ "'")
        end

      val () = List.app flattenConstraint (#constraints mdl)

      (* ---- Solve Objective & Annotations ---- *)
      val () =
        case #goal (#solve mdl) of
          Satisfy => ()
        | Minimize e =>
            (case asVarOrConst (resolveExpr e) of
               (NONE, c) =>
                 cpR := M.minimize ([], Rational.toReal (Rational.fromIntInf c)) (!cpR)
             | (SOME v, _) =>
                 cpR := M.minimize ([(one, v)], 0.0) (!cpR))
        | Maximize e =>
            (case asVarOrConst (resolveExpr e) of
               (NONE, c) =>
                 cpR := M.maximize ([], Rational.toReal (Rational.fromIntInf c)) (!cpR)
             | (SOME v, _) =>
                 cpR := M.maximize ([(one, v)], 0.0) (!cpR))

      fun mapVarSel (s : string) : M.var_selection =
        if s = "first_fail" then M.ChooseMinDomainSize
        else if s = "anti_first_fail" then M.ChooseMaxDomainSize
        else if s = "smallest" then M.ChooseLowestMin
        else if s = "largest" then M.ChooseHighestMax
        else M.ChooseFirst

      fun mapValSel (s : string) : M.domain_reduction =
        if s = "indomain_max" then M.SelectMaxValue
        else if s = "indomain_split" then M.SelectLowerHalf
        else if s = "indomain_reverse_split" then M.SelectUpperHalf
        else if s = "indomain_median" then M.SelectMedianValue
        else if s = "indomain_random" orelse s = "indomain_split_random" then M.SelectRandomHalf
        else M.SelectMinValue

      fun annAtomName (a : ann) : string =
        case a of
          AnnAtom s => s
        | AnnExpr (EIdent s) => s
        | _ => ""

      fun annVars (a : ann) : int list =
        case a of
          AnnAtom id =>
            (case resolveExpr (EIdent id) of
               RVar v => [v]
             | RArray arr => Vector.foldr (fn (r, acc) => (case r of RVar v => v :: acc | _ => acc)) [] arr
             | _ => [])
        | AnnExpr e =>
            (case resolveExpr e of
               RVar v => [v]
             | RArray arr => Vector.foldr (fn (r, acc) => (case r of RVar v => v :: acc | _ => acc)) [] arr
             | _ => [])
        | AnnArray xs => List.concat (List.map annVars xs)
        | _ => []

      fun annInts (a : ann) : IntInf.int list =
        case a of
          AnnAtom id =>
            (case resolveExpr (EIdent id) of
               RConst c => [c]
             | RArray arr => Vector.foldr (fn (r, acc) => asIntVal r :: acc) [] arr
             | _ => [])
        | AnnExpr e =>
            (case resolveExpr e of
               RConst c => [c]
             | RArray arr => Vector.foldr (fn (r, acc) => asIntVal r :: acc) [] arr
             | _ => [])
        | AnnArray xs => List.concat (List.map annInts xs)
        | _ => []

      val hintsRevR = ref ([] : (int * IntInf.int) list)

      fun applySolveAnn (a : ann) : unit =
        case a of
          AnnCall ("seq_search", [AnnArray items]) => List.app applySolveAnn items
        | AnnCall ("int_search", varsA :: vsA :: drA :: _) =>
            let val vs = annVars varsA
            in
              if List.null vs then ()
              else
                cpR := M.addDecisionStrategy {
                  variables = Vector.fromList vs,
                  exprs = Vector.fromList [],
                  varSelection = mapVarSel (annAtomName vsA),
                  domainReduction = mapValSel (annAtomName drA)
                } (!cpR)
            end
        | AnnCall ("bool_search", varsA :: vsA :: drA :: _) =>
            let val vs = annVars varsA
            in
              if List.null vs then ()
              else
                cpR := M.addDecisionStrategy {
                  variables = Vector.fromList vs,
                  exprs = Vector.fromList [],
                  varSelection = mapVarSel (annAtomName vsA),
                  domainReduction = mapValSel (annAtomName drA)
                } (!cpR)
            end
        | AnnCall ("warm_start_array", [AnnArray items]) => List.app applySolveAnn items
        | AnnCall (wsName, [varsA, valsA]) =>
            if wsName = "warm_start" orelse wsName = "warm_start_int" orelse wsName = "warm_start_bool" then
              let
                val vs = annVars varsA
                val xs = annInts valsA
              in
                List.app (fn p => hintsRevR := p :: !hintsRevR) (ListPair.zip (vs, xs))
              end
            else ()
        | _ => ()

      val () = List.app applySolveAnn (#annotations (#solve mdl))
      val () =
        if List.null (!hintsRevR) then ()
        else
          let
            val dedup =
              List.foldl (fn ((v, x), m) => IntMap.insert (m, v, x)) IntMap.empty (List.rev (!hintsRevR))
          in
            cpR := M.setSolutionHint (IntMap.toList dedup) (!cpR)
          end
    in
      {model = !cpR, bindings = List.rev (!bindingsRevR)}
    end

  fun cpModel (fl : flattened) : M.t = #model fl

  fun toCpModel (lim : L.t) (mdl : model) : M.t =
    cpModel (flatten lim mdl)

  fun extractSolution (fl : flattened, cpSol : IntInf.int vector) : (string * sol_val) list =
    if Vector.length cpSol = 0 then []
    else
      List.map (fn (name, b) =>
        case b of
          FVar (v, isBool) =>
            let val x = Vector.sub (cpSol, v)
            in (name, if isBool then SolBool (x <> zero) else SolInt x) end
        | FConst (c, isBool) =>
            (name, if isBool then SolBool (c <> zero) else SolInt c)
        | FSet {elems, lits} =>
            let
              val k = Vector.length elems
              fun collect (i, acc) =
                if i >= k then List.rev acc
                else
                  let
                    val l = Vector.sub (lits, i)
                    val isTrue =
                      if l >= 0 then Vector.sub (cpSol, l) <> zero
                      else Vector.sub (cpSol, M.litVar l) = zero
                  in
                    if isTrue then collect (i + 1, Vector.sub (elems, i) :: acc)
                    else collect (i + 1, acc)
                  end
            in (name, SolIntSet (collect (0, []))) end) (#bindings fl)

  (* ======================================================================
     4. Independent AST Solution Verifier (`checkSolution`)
     ====================================================================== *)

  datatype eval_val =
      EVInt of IntInf.int
    | EVSet of IntInf.int list
    | EVArray of eval_val vector

  fun lexCompareIntList ([], []) = EQUAL
    | lexCompareIntList ([], _ :: _) = LESS
    | lexCompareIntList (_ :: _, []) = GREATER
    | lexCompareIntList (a :: xs, b :: ys) =
        (case IntInf.compare (a, b) of
           EQUAL => lexCompareIntList (xs, ys)
         | ord => ord)

  fun evalEnvBuild (mdl : model, values : (string * sol_val) list)
      : (expr -> eval_val) * (string -> eval_val option) =
    let
      val solMap =
        List.foldl (fn ((k, v), m) => StringMap.insert (m, k, v)) StringMap.empty values
      val parMap =
        List.foldl (fn (p, m) =>
          case #indexRange p of
            NONE => StringMap.insert (m, #name p, #value p)
          | SOME _ => m) StringMap.empty (#parameters mdl)
      val parArrMap =
        List.foldl (fn (p, m) =>
          case (#indexRange p, #value p) of
            (SOME (lo, _), EArrayLit es) => StringMap.insert (m, #name p, (lo, Vector.fromList es))
          | _ => m) StringMap.empty (#parameters mdl)
      val varArrMap =
        List.foldl (fn (vd, m) =>
          if not (#isArray vd) then m
          else
            let val lo = case #indexRange vd of SOME (l, _) => l | NONE => one
            in
              case #rhs vd of
                SOME (EArrayLit es) => StringMap.insert (m, #name vd, (lo, SOME (Vector.fromList es)))
              | SOME (EIdent other) =>
                  (case StringMap.find (m, other) of
                     SOME (_, esOpt) => StringMap.insert (m, #name vd, (lo, esOpt))
                   | NONE =>
                       (case StringMap.find (parArrMap, other) of
                          SOME (_, es) => StringMap.insert (m, #name vd, (lo, SOME es))
                        | NONE => m))
              | _ =>
                  let
                    val hi = case #indexRange vd of SOME (_, h) => h | NONE => IntInf.~ one
                    val cnt = if IntInf.> (lo, hi) then 0 else IntInf.toInt (IntInf.+ (IntInf.- (hi, lo), one))
                    val es =
                      Vector.tabulate (cnt, fn i =>
                        EIdent (#name vd ^ "[" ^ fmtInt (IntInf.+ (lo, IntInf.fromInt i)) ^ "]"))
                  in StringMap.insert (m, #name vd, (lo, SOME es)) end
            end) StringMap.empty (#variables mdl)

      fun solToEval (sv : sol_val) : eval_val =
        case sv of
          SolBool b => EVInt (if b then one else zero)
        | SolInt n => EVInt n
        | SolIntSet xs => EVSet (sortUniqueInf xs)

      fun evalRange (lo, hi) =
        let
          fun go (cur, acc) =
            if IntInf.> (cur, hi) then List.rev acc
            else go (IntInf.+ (cur, one), cur :: acc)
        in if IntInf.> (lo, hi) then [] else go (lo, []) end

      fun eval (e : expr) : eval_val =
        case e of
          EBool b => EVInt (if b then one else zero)
        | EInt n => EVInt n
        | EFloat _ => EVInt zero
        | EString _ => EVInt zero
        | ESetRange (lo, hi) => EVSet (evalRange (lo, hi))
        | ESetLit xs => EVSet (sortUniqueInf xs)
        | EArrayLit es => EVArray (Vector.fromList (List.map eval es))
        | EIdent id =>
            (case StringMap.find (solMap, id) of
               SOME sv => solToEval sv
             | NONE =>
                 (case StringMap.find (varArrMap, id) of
                    SOME (_, SOME es) => EVArray (Vector.map eval es)
                  | _ =>
                      (case StringMap.find (parMap, id) of
                         SOME pe => eval pe
                       | NONE =>
                           (case StringMap.find (parArrMap, id) of
                              SOME (_, es) => EVArray (Vector.map eval es)
                            | NONE => E.fail (E.InvalidModel, "unknown identifier '" ^ id ^ "'")))))
        | EArrayAccess (id, idx) =>
            let
              fun pick (lo, es) =
                let val off = IntInf.toInt (IntInf.- (idx, lo))
                in eval (Vector.sub (es, off)) end
            in
              case StringMap.find (varArrMap, id) of
                SOME (lo, SOME es) => pick (lo, es)
              | _ =>
                  (case StringMap.find (parArrMap, id) of
                     SOME (lo, es) => pick (lo, es)
                   | NONE => E.fail (E.InvalidModel, "unknown array '" ^ id ^ "'"))
            end

      fun lookupName (id : string) : eval_val option =
        case StringMap.find (solMap, id) of
          SOME sv => SOME (solToEval sv)
        | NONE => NONE
    in
      (eval, lookupName)
    end

  fun checkSolution (mdl : model, values : (string * sol_val) list) : string option =
    let
      val (eval, lookupName) = evalEnvBuild (mdl, values)

      fun asI (EVInt n) = n
        | asI _ = E.fail (E.InvalidModel, "expected integer value")
      fun asB (EVInt n) = n <> zero
        | asB _ = E.fail (E.InvalidModel, "expected boolean value")
      fun asS (EVSet xs) = xs
        | asS (EVInt n) = [n]
        | asS (EVArray v) = sortUniqueInf (Vector.foldr (fn (x, a) => asI x :: a) [] v)
      fun asA (EVArray v) = v
        | asA _ = E.fail (E.InvalidModel, "expected array value")
      fun asIVec (EVArray v) = Vector.map asI v
        | asIVec (EVSet xs) = Vector.fromList xs
        | asIVec (EVInt n) = Vector.fromList [n]

      fun inDom (dom : fz_domain, ev : eval_val) : bool =
        case (dom, ev) of
          (DomBool, EVInt n) => n = zero orelse n = one
        | (DomAllInt, EVInt _) => true
        | (DomIntRange (lo, hi), EVInt n) => IntInf.>= (n, lo) andalso IntInf.<= (n, hi)
        | (DomIntSet xs, EVInt n) => List.exists (fn x => x = n) xs
        | (DomSetOf elemDom, EVSet xs) => List.all (fn x => inDom (elemDom, EVInt x)) xs
        | _ => false

      fun checkVars [] = NONE
        | checkVars (vd :: rest) =
            if #isArray vd then
              (case (#rhs vd, #indexRange vd) of
                 (NONE, SOME (lo, hi)) =>
                   let
                     fun checkElems idx =
                       if IntInf.> (idx, hi) then checkVars rest
                       else
                         let val nm = #name vd ^ "[" ^ fmtInt idx ^ "]"
                         in
                           case lookupName nm of
                             NONE => SOME ("missing assignment for array element '" ^ nm ^ "'")
                           | SOME ev =>
                               if inDom (#domain vd, ev) then checkElems (IntInf.+ (idx, one))
                               else SOME ("array element '" ^ nm ^ "' value is outside declared domain")
                         end
                   in checkElems lo end
               | _ => checkVars rest)
            else
              case lookupName (#name vd) of
                NONE => SOME ("missing assignment for variable '" ^ #name vd ^ "'")
              | SOME ev =>
                  if not (inDom (#domain vd, ev)) then
                    SOME ("variable '" ^ #name vd ^ "' value is outside declared domain")
                  else
                    (case #rhs vd of
                       NONE => checkVars rest
                     | SOME rhsE =>
                         let val rhsV = eval rhsE
                         in
                           case (ev, rhsV) of
                             (EVInt a, EVInt b) =>
                               if a = b then checkVars rest
                               else SOME ("variable '" ^ #name vd ^ "' disagrees with RHS alias")
                           | (EVSet a, EVSet b) =>
                               if a = b then checkVars rest
                               else SOME ("set variable '" ^ #name vd ^ "' disagrees with RHS alias")
                           | _ => SOME ("variable '" ^ #name vd ^ "' RHS type mismatch")
                         end)

      fun relHolds (rel : string, a : IntInf.int, b : IntInf.int) : bool =
        if rel = "eq" then a = b
        else if rel = "ne" then a <> b
        else if rel = "le" then IntInf.<= (a, b)
        else if rel = "lt" then IntInf.< (a, b)
        else if rel = "ge" then IntInf.>= (a, b)
        else IntInf.> (a, b)

      fun dotProd (cs : IntInf.int vector, xs : IntInf.int vector) : IntInf.int =
        let
          val k = Vector.length cs
          fun go (i, acc) =
            if i >= k then acc
            else go (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (cs, i), Vector.sub (xs, i))))
        in go (0, zero) end

      fun checkOneCon (cd : constraint_decl) : bool =
        let
          val nm = #name cd
          val args = Vector.fromList (List.map eval (#args cd))
          fun a i = Vector.sub (args, i)
          fun checkBin (rel, mode) =
            let val hold = relHolds (rel, asI (a 0), asI (a 1))
            in
              if mode = "plain" then hold
              else if mode = "reif" then hold = asB (a 2)
              else (not (asB (a 2))) orelse hold
            end
          fun checkLin (rel, mode) =
            let
              val s = dotProd (asIVec (a 0), asIVec (a 1))
              val hold = relHolds (rel, s, asI (a 2))
            in
              if mode = "plain" then hold
              else if mode = "reif" then hold = asB (a 3)
              else (not (asB (a 3))) orelse hold
            end
        in
          if nm = "false_constraint" then false
          else if nm = "int_eq" orelse nm = "bool_eq" orelse nm = "bool2int" then checkBin ("eq", "plain")
          else if nm = "int_ne" orelse nm = "bool_ne" then checkBin ("ne", "plain")
          else if nm = "bool_not" then asB (a 0) <> asB (a 1)
          else if nm = "int_le" orelse nm = "bool_le" orelse nm = "bool_left_imp" then checkBin ("le", "plain")
          else if nm = "int_lt" orelse nm = "bool_lt" then checkBin ("lt", "plain")
          else if nm = "int_ge" orelse nm = "bool_ge" orelse nm = "bool_right_imp" then checkBin ("ge", "plain")
          else if nm = "int_gt" orelse nm = "bool_gt" then checkBin ("gt", "plain")
          else if nm = "int_eq_reif" orelse nm = "bool_eq_reif" then checkBin ("eq", "reif")
          else if nm = "int_ne_reif" orelse nm = "bool_ne_reif" then checkBin ("ne", "reif")
          else if nm = "int_le_reif" orelse nm = "bool_le_reif" then checkBin ("le", "reif")
          else if nm = "int_lt_reif" orelse nm = "bool_lt_reif" then checkBin ("lt", "reif")
          else if nm = "int_ge_reif" orelse nm = "bool_ge_reif" then checkBin ("ge", "reif")
          else if nm = "int_gt_reif" orelse nm = "bool_gt_reif" then checkBin ("gt", "reif")
          else if nm = "int_eq_imp" orelse nm = "bool_eq_imp" then checkBin ("eq", "imp")
          else if nm = "int_ne_imp" orelse nm = "bool_ne_imp" then checkBin ("ne", "imp")
          else if nm = "int_le_imp" orelse nm = "bool_le_imp" then checkBin ("le", "imp")
          else if nm = "int_lt_imp" orelse nm = "bool_lt_imp" then checkBin ("lt", "imp")
          else if nm = "int_ge_imp" orelse nm = "bool_ge_imp" then checkBin ("ge", "imp")
          else if nm = "int_gt_imp" orelse nm = "bool_gt_imp" then checkBin ("gt", "imp")
          else if nm = "bool_and" then (asB (a 0) andalso asB (a 1)) = asB (a 2)
          else if nm = "bool_or" then (asB (a 0) orelse asB (a 1)) = asB (a 2)
          else if nm = "bool_xor" then (asB (a 0) <> asB (a 1)) = asB (a 2)
          else if nm = "array_bool_and" then Vector.all asB (asA (a 0)) = asB (a 1)
          else if nm = "array_bool_or" then Vector.exists asB (asA (a 0)) = asB (a 1)
          else if nm = "array_bool_xor" then
            (Vector.foldl (fn (v, acc) => if asB v then acc + 1 else acc) 0 (asA (a 0))) mod 2 = 1
          else if nm = "bool_clause" then
            Vector.exists asB (asA (a 0)) orelse Vector.exists (fn v => not (asB v)) (asA (a 1))
          else if nm = "bool_clause_reif" then
            (Vector.exists asB (asA (a 0)) orelse Vector.exists (fn v => not (asB v)) (asA (a 1))) = asB (a 2)
          else if nm = "int_lin_eq" orelse nm = "bool_lin_eq" then checkLin ("eq", "plain")
          else if nm = "int_lin_ne" then checkLin ("ne", "plain")
          else if nm = "int_lin_le" orelse nm = "bool_lin_le" then checkLin ("le", "plain")
          else if nm = "int_lin_lt" then checkLin ("lt", "plain")
          else if nm = "int_lin_ge" then checkLin ("ge", "plain")
          else if nm = "int_lin_gt" then checkLin ("gt", "plain")
          else if nm = "int_lin_eq_reif" then checkLin ("eq", "reif")
          else if nm = "int_lin_ne_reif" then checkLin ("ne", "reif")
          else if nm = "int_lin_le_reif" then checkLin ("le", "reif")
          else if nm = "int_lin_lt_reif" then checkLin ("lt", "reif")
          else if nm = "int_lin_ge_reif" then checkLin ("ge", "reif")
          else if nm = "int_lin_gt_reif" then checkLin ("gt", "reif")
          else if nm = "int_lin_eq_imp" then checkLin ("eq", "imp")
          else if nm = "int_lin_ne_imp" then checkLin ("ne", "imp")
          else if nm = "int_lin_le_imp" then checkLin ("le", "imp")
          else if nm = "int_lin_lt_imp" then checkLin ("lt", "imp")
          else if nm = "int_lin_ge_imp" then checkLin ("ge", "imp")
          else if nm = "int_lin_gt_imp" then checkLin ("gt", "imp")
          else if nm = "int_plus" then IntInf.+ (asI (a 0), asI (a 1)) = asI (a 2)
          else if nm = "int_minus" then IntInf.- (asI (a 0), asI (a 1)) = asI (a 2)
          else if nm = "int_negate" then IntInf.~ (asI (a 0)) = asI (a 1)
          else if nm = "int_abs" then IntInf.abs (asI (a 0)) = asI (a 1)
          else if nm = "int_max" then IntInf.max (asI (a 0), asI (a 1)) = asI (a 2)
          else if nm = "int_min" then IntInf.min (asI (a 0), asI (a 1)) = asI (a 2)
          else if nm = "array_int_maximum" orelse nm = "maximum_int" orelse nm = "fzn_maximum_int" then
            let val xs = asIVec (a 1)
            in Vector.length xs > 0 andalso Vector.foldl IntInf.max (Vector.sub (xs, 0)) xs = asI (a 0) end
          else if nm = "array_int_minimum" orelse nm = "minimum_int" orelse nm = "fzn_minimum_int" then
            let val xs = asIVec (a 1)
            in Vector.length xs > 0 andalso Vector.foldl IntInf.min (Vector.sub (xs, 0)) xs = asI (a 0) end
          else if nm = "int_times" then IntInf.* (asI (a 0), asI (a 1)) = asI (a 2)
          else if nm = "int_div" then
            let val d = asI (a 1)
            in d <> zero andalso IntInf.quot (asI (a 0), d) = asI (a 2) end
          else if nm = "int_mod" then
            let val d = asI (a 1)
            in d <> zero andalso IntInf.rem (asI (a 0), d) = asI (a 2) end
          else if nm = "int_pow" then
            let
              val e = asI (a 1)
              fun pow (b, k, acc) =
                if k = zero then acc
                else if IntInf.mod (k, IntInf.fromInt 2) = one then
                  pow (IntInf.* (b, b), IntInf.div (k, IntInf.fromInt 2), IntInf.* (acc, b))
                else pow (IntInf.* (b, b), IntInf.div (k, IntInf.fromInt 2), acc)
            in IntInf.>= (e, zero) andalso pow (asI (a 0), e, one) = asI (a 2) end
          else if nm = "array_int_element" orelse nm = "array_bool_element"
                  orelse nm = "array_var_int_element" orelse nm = "array_var_bool_element"
                  orelse nm = "array_int_element_nonshifted"
                  orelse nm = "fzn_element_int" orelse nm = "fzn_element_bool" then
            let
              val sh = if nm = "array_int_element_nonshifted" then zero else one
              val off = IntInf.toInt (IntInf.- (asI (a 0), sh))
              val xs = asIVec (a 1)
            in off >= 0 andalso off < Vector.length xs andalso Vector.sub (xs, off) = asI (a 2) end
          else if nm = "ortools_array_int_element" orelse nm = "ortools_array_bool_element"
                  orelse nm = "ortools_array_var_int_element" orelse nm = "ortools_array_var_bool_element" then
            let
              val iset = asS (a 1)
              val minI = case iset of [] => one | h :: _ => h
              val off = IntInf.toInt (IntInf.- (asI (a 0), minI))
              val xs = asIVec (a 2)
            in off >= 0 andalso off < Vector.length xs andalso Vector.sub (xs, off) = asI (a 3) end
          else if nm = "array_set_element" orelse nm = "array_var_set_element"
                  orelse nm = "ortools_array_set_element" orelse nm = "ortools_array_var_set_element" then
            let
              val (idx, minI, arr, tgt) =
                if nm = "ortools_array_set_element" orelse nm = "ortools_array_var_set_element" then
                  (asI (a 0), (case asS (a 1) of [] => one | h :: _ => h), asA (a 2), asS (a 3))
                else (asI (a 0), one, asA (a 1), asS (a 2))
              val off = IntInf.toInt (IntInf.- (idx, minI))
            in off >= 0 andalso off < Vector.length arr andalso asS (Vector.sub (arr, off)) = tgt end
          else if nm = "set_in" orelse nm = "int_in" then
            List.exists (fn x => x = asI (a 0)) (asS (a 1))
          else if nm = "set_in_negated" orelse nm = "int_not_in" orelse nm = "set_not_in" then
            not (List.exists (fn x => x = asI (a 0)) (asS (a 1)))
          else if nm = "set_in_reif" then
            (List.exists (fn x => x = asI (a 0)) (asS (a 1))) = asB (a 2)
          else if nm = "set_card" then
            IntInf.fromInt (List.length (asS (a 0))) = asI (a 1)
          else if nm = "set_eq" then asS (a 0) = asS (a 1)
          else if nm = "set_ne" then asS (a 0) <> asS (a 1)
          else if nm = "set_subset" then InfSet.isSubset (InfSet.fromList (asS (a 0)), InfSet.fromList (asS (a 1)))
          else if nm = "set_superset" then InfSet.isSubset (InfSet.fromList (asS (a 1)), InfSet.fromList (asS (a 0)))
          else if nm = "set_eq_reif" then (asS (a 0) = asS (a 1)) = asB (a 2)
          else if nm = "set_ne_reif" then (asS (a 0) <> asS (a 1)) = asB (a 2)
          else if nm = "set_subset_reif" then
            InfSet.isSubset (InfSet.fromList (asS (a 0)), InfSet.fromList (asS (a 1))) = asB (a 2)
          else if nm = "set_superset_reif" then
            InfSet.isSubset (InfSet.fromList (asS (a 1)), InfSet.fromList (asS (a 0))) = asB (a 2)
          else if nm = "set_union" then
            InfSet.toList (InfSet.union (InfSet.fromList (asS (a 0)), InfSet.fromList (asS (a 1)))) = asS (a 2)
          else if nm = "set_intersect" then
            InfSet.toList (InfSet.intersection (InfSet.fromList (asS (a 0)), InfSet.fromList (asS (a 1)))) = asS (a 2)
          else if nm = "set_diff" then
            InfSet.toList (InfSet.difference (InfSet.fromList (asS (a 0)), InfSet.fromList (asS (a 1)))) = asS (a 2)
          else if nm = "set_symdiff" then
            let
              val s1 = InfSet.fromList (asS (a 0))
              val s2 = InfSet.fromList (asS (a 1))
              val sym = InfSet.union (InfSet.difference (s1, s2), InfSet.difference (s2, s1))
            in InfSet.toList sym = asS (a 2) end
          else if nm = "set_le" then lexCompareIntList (asS (a 0), asS (a 1)) <> GREATER
          else if nm = "set_lt" then lexCompareIntList (asS (a 0), asS (a 1)) = LESS
          else if nm = "set_le_reif" then (lexCompareIntList (asS (a 0), asS (a 1)) <> GREATER) = asB (a 2)
          else if nm = "set_lt_reif" then (lexCompareIntList (asS (a 0), asS (a 1)) = LESS) = asB (a 2)
          else if nm = "fzn_disjoint" then
            InfSet.disjoint (InfSet.fromList (asS (a 0)), InfSet.fromList (asS (a 1)))
          else if nm = "fzn_all_disjoint" then
            let
              val sets = Vector.map (fn v => InfSet.fromList (asS v)) (asA (a 0))
              val k = Vector.length sets
              fun scan (i, seen) =
                if i >= k then true
                else
                  let val si = Vector.sub (sets, i)
                  in InfSet.disjoint (seen, si) andalso scan (i + 1, InfSet.union (seen, si)) end
            in scan (0, InfSet.empty) end
          else if nm = "fzn_all_different_set" then
            let
              val sets = Vector.map asS (asA (a 0))
              val k = Vector.length sets
              fun outer i =
                if i >= k then true
                else
                  let
                    fun inner j =
                      if j >= k then outer (i + 1)
                      else Vector.sub (sets, i) <> Vector.sub (sets, j) andalso inner (j + 1)
                  in inner (i + 1) end
            in outer 0 end
          else if nm = "fzn_all_equal_set" then
            let val sets = Vector.map asS (asA (a 0))
            in Vector.length sets <= 1 orelse Vector.all (fn s => s = Vector.sub (sets, 0)) sets end
          else if nm = "fzn_partition_set" then
            let
              val sets = Vector.map (fn v => InfSet.fromList (asS v)) (asA (a 0))
              val univ = InfSet.fromList (asS (a 1))
              val k = Vector.length sets
              fun scan (i, seen) =
                if i >= k then InfSet.equal (seen, univ)
                else
                  let val si = Vector.sub (sets, i)
                  in InfSet.disjoint (seen, si) andalso scan (i + 1, InfSet.union (seen, si)) end
            in scan (0, InfSet.empty) end
          else if nm = "fzn_all_different_int" orelse nm = "ortools_all_different" then
            let
              val xs = asIVec (a 0)
              fun loop (i, seen) =
                if i >= Vector.length xs then true
                else
                  let val v = Vector.sub (xs, i)
                  in not (InfSet.member (seen, v)) andalso loop (i + 1, InfSet.add (seen, v)) end
            in loop (0, InfSet.empty) end
          else if nm = "fzn_all_equal_int" then
            let val xs = asIVec (a 0)
            in Vector.length xs <= 1 orelse Vector.all (fn v => v = Vector.sub (xs, 0)) xs end
          else if nm = "alldifferent_except_0" then
            let
              val xs = asIVec (a 0)
              fun loop (i, seen) =
                if i >= Vector.length xs then true
                else
                  let val v = Vector.sub (xs, i)
                  in
                    if v = zero then loop (i + 1, seen)
                    else not (InfSet.member (seen, v)) andalso loop (i + 1, InfSet.add (seen, v))
                  end
            in loop (0, InfSet.empty) end
          else if nm = "symmetric_all_different" then
            let
              val xs = asIVec (a 0)
              val n = Vector.length xs
              fun loop i =
                if i >= n then true
                else
                  let val v = IntInf.toInt (IntInf.- (Vector.sub (xs, i), one))
                  in v >= 0 andalso v < n andalso IntInf.toInt (IntInf.- (Vector.sub (xs, v), one)) = i andalso loop (i + 1) end
            in loop 0 end
          else if nm = "ortools_circuit" orelse nm = "ortools_subcircuit"
                  orelse nm = "fzn_circuit" orelse nm = "fzn_subcircuit" then
            let
              val xs = asIVec (a 0)
              val n = Vector.length xs
              val minI = if Vector.length args >= 2 then asI (a 1) else one
              val isFull = (nm = "ortools_circuit" orelse nm = "fzn_circuit")
              fun inRange v =
                IntInf.>= (v, minI) andalso IntInf.< (v, IntInf.+ (minI, IntInf.fromInt n))
            in
              if n = 0 then true
              else if not (Vector.all inRange xs) then false
              else
                let
                  val nexts = Vector.map (fn v => IntInf.toInt (IntInf.- (v, minI))) xs
                  val nonSelf =
                    let
                      fun cnt (i, c, st) =
                        if i >= n then (c, st)
                        else if Vector.sub (nexts, i) = i then cnt (i + 1, c, st)
                        else cnt (i + 1, c + 1, SOME i)
                    in cnt (0, 0, NONE) end
                in
                  case nonSelf of
                    (0, _) => (not isFull) orelse n <= 1
                  | (cycSz, SOME startN) =>
                      if isFull andalso cycSz <> n then false
                      else
                        let
                          fun walk (cur, vis, steps) =
                            if IntSet.member (vis, cur) then cur = startN andalso steps = cycSz
                            else walk (Vector.sub (nexts, cur), IntSet.add (vis, cur), steps + 1)
                        in walk (startN, IntSet.empty, 0) end
                  | _ => false
                end
            end
          else if nm = "ortools_inverse" orelse nm = "fzn_inverse" then
            let
              val f = asIVec (a 0)
              val inv = asIVec (a 1)
              val n = Vector.length f
              val baseF = if Vector.length args >= 4 then asI (a 2) else one
              val baseInv = if Vector.length args >= 4 then asI (a 3) else one
              fun loop i =
                if i >= n then true
                else
                  let val j = IntInf.toInt (IntInf.- (Vector.sub (f, i), baseInv))
                  in
                    j >= 0 andalso j < n
                    andalso Vector.sub (inv, j) = IntInf.+ (baseF, IntInf.fromInt i)
                    andalso loop (i + 1)
                  end
            in Vector.length inv = n andalso loop 0 end
          else if nm = "ortools_table_int" orelse nm = "ortools_table_bool"
                  orelse nm = "fzn_table_int" orelse nm = "fzn_table_bool" then
            let
              val tup = asIVec (a 0)
              val flat = asIVec (a 1)
              val arity = Vector.length tup
              fun rowOk base =
                let
                  fun go j = if j >= arity then true else Vector.sub (tup, j) = Vector.sub (flat, base + j) andalso go (j + 1)
                in go 0 end
              fun search base =
                if base >= Vector.length flat then false
                else rowOk base orelse search (base + arity)
            in arity = 0 orelse search 0 end
          else if nm = "ortools_regular" orelse nm = "fzn_regular" then
            let
              val xs = asIVec (a 0)
              val nQ = IntInf.toInt (asI (a 1))
              val nS = IntInf.toInt (asI (a 2))
              val d = asIVec (a 3)
              val q0 = asI (a 4)
              val finals = InfSet.fromList (asS (a 5))
              fun step (i, st) =
                if i >= Vector.length xs then InfSet.member (finals, st)
                else
                  let
                    val s = IntInf.toInt st
                    val sym = IntInf.toInt (Vector.sub (xs, i))
                  in
                    if s < 1 orelse s > nQ orelse sym < 1 orelse sym > nS then false
                    else
                      let val nxt = Vector.sub (d, (s - 1) * nS + (sym - 1))
                      in nxt <> zero andalso step (i + 1, nxt) end
                  end
            in step (0, q0) end
          else if nm = "fzn_disjunctive_strict" orelse nm = "fzn_disjunctive"
                  orelse nm = "ortools_disjunctive_strict_opt" then
            let
              val (isStrict, hasOpt, occs, starts, durs) =
                if nm = "ortools_disjunctive_strict_opt" then
                  (true, true, asIVec (a 0), asIVec (a 1), asIVec (a 2))
                else
                  (nm = "fzn_disjunctive_strict", false, Vector.fromList [], asIVec (a 0), asIVec (a 1))
              val k = Vector.length starts
              fun outer i =
                if i >= k then true
                else if hasOpt andalso Vector.sub (occs, i) = zero then outer (i + 1)
                else if IntInf.< (Vector.sub (durs, i), zero) then false
                else if not isStrict andalso Vector.sub (durs, i) = zero then outer (i + 1)
                else
                  let
                    val si = Vector.sub (starts, i)
                    val ei = IntInf.+ (si, Vector.sub (durs, i))
                    fun inner j =
                      if j >= k then outer (i + 1)
                      else if hasOpt andalso Vector.sub (occs, j) = zero then inner (j + 1)
                      else if not isStrict andalso Vector.sub (durs, j) = zero then inner (j + 1)
                      else
                        let
                          val sj = Vector.sub (starts, j)
                          val ej = IntInf.+ (sj, Vector.sub (durs, j))
                        in
                          (IntInf.<= (ei, sj) orelse IntInf.<= (ej, si)) andalso inner (j + 1)
                        end
                  in inner (i + 1) end
            in outer 0 end
          else if nm = "fzn_cumulative" orelse nm = "fixed_cumulative"
                  orelse nm = "var_cumulative" orelse nm = "variable_cumulative"
                  orelse nm = "ortools_cumulative_opt" then
            let
              val (hasOpt, occs, starts, durs, dems, cap) =
                if nm = "ortools_cumulative_opt" then
                  (true, asIVec (a 0), asIVec (a 1), asIVec (a 2), asIVec (a 3), asI (a 4))
                else
                  (false, Vector.fromList [], asIVec (a 0), asIVec (a 1), asIVec (a 2), asI (a 3))
              val k = Vector.length starts
              fun collect (i, acc) =
                if i >= k then SOME acc
                else if hasOpt andalso Vector.sub (occs, i) = zero then collect (i + 1, acc)
                else
                  let
                    val s = Vector.sub (starts, i)
                    val d = Vector.sub (durs, i)
                    val r = Vector.sub (dems, i)
                  in
                    if IntInf.< (d, zero) orelse IntInf.< (r, zero) then NONE
                    else if d = zero orelse r = zero then collect (i + 1, acc)
                    else collect (i + 1, (s, r) :: (IntInf.+ (s, d), IntInf.~ r) :: acc)
                  end
            in
              if IntInf.< (cap, zero) then false
              else
                case collect (0, []) of
                  NONE => false
                | SOME evs =>
                    let
                      val sorted =
                        ListSort.sort (fn ((t1, d1), (t2, d2)) =>
                          case IntInf.compare (t1, t2) of EQUAL => IntInf.compare (d1, d2) | ord => ord) evs
                      fun sweep ([], _) = true
                        | sweep ((_, delta) :: rest, load) =
                            let val load' = IntInf.+ (load, delta)
                            in IntInf.<= (load', cap) andalso sweep (rest, load') end
                    in sweep (sorted, zero) end
            end
          else if nm = "fzn_diffn" orelse nm = "fzn_diffn_nonstrict" then
            let
              val isStrict = (nm = "fzn_diffn")
              val xs = asIVec (a 0)
              val ys = asIVec (a 1)
              val dxs = asIVec (a 2)
              val dys = asIVec (a 3)
              val k = Vector.length xs
              fun outer i =
                if i >= k then true
                else
                  let
                    val xi = Vector.sub (xs, i) val dxi = Vector.sub (dxs, i)
                    val yi = Vector.sub (ys, i) val dyi = Vector.sub (dys, i)
                  in
                    if IntInf.< (dxi, zero) orelse IntInf.< (dyi, zero) then false
                    else if not isStrict andalso (dxi = zero orelse dyi = zero) then outer (i + 1)
                    else
                      let
                        fun inner j =
                          if j >= k then outer (i + 1)
                          else
                            let
                              val xj = Vector.sub (xs, j) val dxj = Vector.sub (dxs, j)
                              val yj = Vector.sub (ys, j) val dyj = Vector.sub (dys, j)
                            in
                              if not isStrict andalso (dxj = zero orelse dyj = zero) then inner (j + 1)
                              else
                                (IntInf.<= (IntInf.+ (xi, dxi), xj)
                                 orelse IntInf.<= (IntInf.+ (xj, dxj), xi)
                                 orelse IntInf.<= (IntInf.+ (yi, dyi), yj)
                                 orelse IntInf.<= (IntInf.+ (yj, dyj), yi))
                                andalso inner (j + 1)
                            end
                      in inner (i + 1) end
                  end
            in outer 0 end
          else if nm = "ortools_lex_less_int" orelse nm = "ortools_lex_less_bool"
                  orelse nm = "fzn_lex_less_int" orelse nm = "fzn_lex_less_bool" then
            lexCompareIntList (Vector.foldr (op ::) [] (asIVec (a 0)),
                               Vector.foldr (op ::) [] (asIVec (a 1))) = LESS
          else if nm = "ortools_lex_lesseq_int" orelse nm = "ortools_lex_lesseq_bool"
                  orelse nm = "fzn_lex_lesseq_int" orelse nm = "fzn_lex_lesseq_bool" then
            lexCompareIntList (Vector.foldr (op ::) [] (asIVec (a 0)),
                               Vector.foldr (op ::) [] (asIVec (a 1))) <> GREATER
          else if nm = "ortools_count_eq_cst" orelse nm = "ortools_count_eq"
                  orelse nm = "fzn_count_eq" orelse nm = "count_eq" orelse nm = "count"
                  orelse nm = "count_leq" orelse nm = "count_lt"
                  orelse nm = "count_geq" orelse nm = "count_gt" orelse nm = "count_neq" then
            let
              val xs = asIVec (a 0)
              val y = asI (a 1)
              val c = asI (a 2)
              val cnt = Vector.foldl (fn (v, acc) => if v = y then IntInf.+ (acc, one) else acc) zero xs
            in
              if nm = "count_leq" then IntInf.<= (c, cnt)
              else if nm = "count_lt" then IntInf.< (c, cnt)
              else if nm = "count_geq" then IntInf.>= (c, cnt)
              else if nm = "count_gt" then IntInf.> (c, cnt)
              else if nm = "count_neq" then cnt <> c
              else cnt = c
            end
          else if nm = "at_most_int" then
            let
              val nVal = asI (a 0)
              val xs = asIVec (a 1)
              val v = asI (a 2)
              val cnt = Vector.foldl (fn (x, acc) => if x = v then IntInf.+ (acc, one) else acc) zero xs
            in IntInf.<= (cnt, nVal) end
          else if nm = "among" then
            let
              val nVal = asI (a 0)
              val xs = asIVec (a 1)
              val s = InfSet.fromList (asS (a 2))
              val cnt = Vector.foldl (fn (x, acc) => if InfSet.member (s, x) then IntInf.+ (acc, one) else acc) zero xs
            in cnt = nVal end
          else if nm = "ortools_global_cardinality"
                  orelse nm = "fzn_global_cardinality"
                  orelse nm = "fzn_global_cardinality_closed" then
            let
              val xs = asIVec (a 0)
              val cover = asIVec (a 1)
              val counts = asIVec (a 2)
              val closed =
                if nm = "ortools_global_cardinality" then asI (a 3) <> zero
                else nm = "fzn_global_cardinality_closed"
              val cSet = InfSet.fromList (Vector.foldr (op ::) [] cover)
              val closedOk = (not closed) orelse Vector.all (fn x => InfSet.member (cSet, x)) xs
              fun chk i =
                if i >= Vector.length cover then true
                else
                  let
                    val v = Vector.sub (cover, i)
                    val cnt = Vector.foldl (fn (x, acc) => if x = v then IntInf.+ (acc, one) else acc) zero xs
                  in cnt = Vector.sub (counts, i) andalso chk (i + 1) end
            in closedOk andalso chk 0 end
          else if nm = "ortools_global_cardinality_low_up"
                  orelse nm = "fzn_global_cardinality_low_up"
                  orelse nm = "fzn_global_cardinality_low_up_closed" then
            let
              val xs = asIVec (a 0)
              val cover = asIVec (a 1)
              val lbs = asIVec (a 2)
              val ubs = asIVec (a 3)
              val closed =
                if nm = "ortools_global_cardinality_low_up" then asI (a 4) <> zero
                else nm = "fzn_global_cardinality_low_up_closed"
              val cSet = InfSet.fromList (Vector.foldr (op ::) [] cover)
              val closedOk = (not closed) orelse Vector.all (fn x => InfSet.member (cSet, x)) xs
              fun chk i =
                if i >= Vector.length cover then true
                else
                  let
                    val v = Vector.sub (cover, i)
                    val cnt = Vector.foldl (fn (x, acc) => if x = v then IntInf.+ (acc, one) else acc) zero xs
                  in IntInf.>= (cnt, Vector.sub (lbs, i)) andalso IntInf.<= (cnt, Vector.sub (ubs, i)) andalso chk (i + 1) end
            in closedOk andalso chk 0 end
          else if nm = "ortools_network_flow" orelse nm = "fzn_network_flow"
                  orelse nm = "ortools_network_flow_cost" orelse nm = "fzn_network_flow_cost" then
            let
              val arcs = asIVec (a 0)
              val bal = asIVec (a 1)
              val (baseNode, flow, costOpt) =
                if nm = "ortools_network_flow" then (asI (a 2), asIVec (a 3), NONE)
                else if nm = "fzn_network_flow" then (one, asIVec (a 2), NONE)
                else if nm = "ortools_network_flow_cost" then (asI (a 2), asIVec (a 3), SOME (asIVec (a 4), asI (a 5)))
                else (one, asIVec (a 3), SOME (asIVec (a 2), asI (a 4)))
              val nNodes = Vector.length bal
              val nArcs = Vector.length arcs div 2
              val net = Array.array (nNodes, zero)
              fun accArc i =
                if i >= nArcs then ()
                else
                  let
                    val t = IntInf.toInt (IntInf.- (Vector.sub (arcs, 2 * i), baseNode))
                    val h = IntInf.toInt (IntInf.- (Vector.sub (arcs, 2 * i + 1), baseNode))
                    val fv = Vector.sub (flow, i)
                  in
                    Array.update (net, t, IntInf.+ (Array.sub (net, t), fv));
                    Array.update (net, h, IntInf.- (Array.sub (net, h), fv));
                    accArc (i + 1)
                  end
              val () = accArc 0
              fun chkBal i = if i >= nNodes then true else Array.sub (net, i) = Vector.sub (bal, i) andalso chkBal (i + 1)
              val costOk =
                case costOpt of
                  NONE => true
                | SOME (ws, c) => dotProd (ws, flow) = c
            in chkBal 0 andalso costOk end
          else if nm = "ortools_nvalue" orelse nm = "fzn_nvalue" then
            let
              val xs = asIVec (a 1)
              val uniq = Vector.foldl (fn (v, s) => InfSet.add (s, v)) InfSet.empty xs
            in IntInf.fromInt (InfSet.size uniq) = asI (a 0) end
          else if nm = "fzn_value_precede_int" then
            let
              val bVal = asI (a 0)
              val aVal = asI (a 1)
              val xs = asIVec (a 2)
              fun scan (i, seenB) =
                if i >= Vector.length xs then true
                else
                  let val v = Vector.sub (xs, i)
                  in
                    if v = bVal then scan (i + 1, true)
                    else if v = aVal andalso not seenB then false
                    else scan (i + 1, seenB)
                  end
            in scan (0, false) end
          else if nm = "ortools_precede_chain_int" orelse nm = "fzn_seq_precede_chain_int" then
            let
              val (chain, xs) =
                if nm = "ortools_precede_chain_int" then (asS (a 0), asIVec (a 1))
                else
                  let
                    val xv = asIVec (a 0)
                    val mx = Vector.foldl IntInf.max one xv
                    fun rng (c, acc) = if IntInf.> (c, mx) then List.rev acc else rng (IntInf.+ (c, one), c :: acc)
                  in (rng (one, []), xv) end
              val valIdx =
                let
                  fun go ([], _, m) = m
                    | go (v :: vs, k, m) = go (vs, k + 1, InfMap.insert (m, v, k))
                in go (chain, 0, InfMap.empty) end
              fun scan (i, maxVis) =
                if i >= Vector.length xs then true
                else
                  case InfMap.find (valIdx, Vector.sub (xs, i)) of
                    NONE => scan (i + 1, maxVis)
                  | SOME idx =>
                      if idx > maxVis + 1 then false
                      else scan (i + 1, Int.max (maxVis, idx))
            in scan (0, ~1) end
          else if nm = "ortools_bin_packing" orelse nm = "fzn_bin_packing" then
            let
              val cap = asI (a 0)
              val bins = asIVec (a 1)
              val ws = asIVec (a 2)
              val loads =
                Vector.foldli (fn (i, b, m) =>
                  InfMap.insertWith IntInf.+ (m, b, Vector.sub (ws, i))) InfMap.empty bins
            in InfMap.all (fn l => IntInf.<= (l, cap)) loads end
          else if nm = "ortools_bin_packing_capa" orelse nm = "fzn_bin_packing_capa" then
            let
              val caps = asIVec (a 0)
              val bins = asIVec (a 1)
              val (bIds, ws) =
                if nm = "ortools_bin_packing_capa" then (asS (a 2), asIVec (a 3))
                else
                  let fun rng (c, n, acc) = if c > n then List.rev acc else rng (c + 1, n, IntInf.fromInt c :: acc)
                  in (rng (1, Vector.length caps, []), asIVec (a 2)) end
              val firstB = case bIds of [] => one | h :: _ => h
              val bSet = InfSet.fromList bIds
              val loads =
                Vector.foldli (fn (i, b, m) =>
                  InfMap.insertWith IntInf.+ (m, b, Vector.sub (ws, i))) InfMap.empty bins
            in
              Vector.all (fn b => InfSet.member (bSet, b)) bins
              andalso List.all (fn b =>
                let
                  val off = IntInf.toInt (IntInf.- (b, firstB))
                  val ld = Option.getOpt (InfMap.find (loads, b), zero)
                in IntInf.<= (ld, Vector.sub (caps, off)) end) bIds
            end
          else if nm = "ortools_bin_packing_load" orelse nm = "fzn_bin_packing_load" then
            let
              val expected = asIVec (a 0)
              val bins = asIVec (a 1)
              val (bIds, ws) =
                if nm = "ortools_bin_packing_load" then (asS (a 2), asIVec (a 3))
                else
                  let fun rng (c, n, acc) = if c > n then List.rev acc else rng (c + 1, n, IntInf.fromInt c :: acc)
                  in (rng (1, Vector.length expected, []), asIVec (a 2)) end
              val firstB = case bIds of [] => one | h :: _ => h
              val bSet = InfSet.fromList bIds
              val loads =
                Vector.foldli (fn (i, b, m) =>
                  InfMap.insertWith IntInf.+ (m, b, Vector.sub (ws, i))) InfMap.empty bins
            in
              Vector.all (fn b => InfSet.member (bSet, b)) bins
              andalso List.all (fn b =>
                let
                  val off = IntInf.toInt (IntInf.- (b, firstB))
                  val ld = Option.getOpt (InfMap.find (loads, b), zero)
                in ld = Vector.sub (expected, off) end) bIds
            end
          else if nm = "ortools_arg_max_int" orelse nm = "ortools_arg_max_bool"
                  orelse nm = "maximum_arg_int" orelse nm = "minimum_arg_int"
                  orelse nm = "fzn_maximum_arg_int" orelse nm = "fzn_minimum_arg_int"
                  orelse nm = "fzn_maximum_arg_bool" orelse nm = "fzn_minimum_arg_bool" then
            let
              val xs = asIVec (a 0)
              val z = asI (a 1)
              val (minI, mult) =
                if nm = "ortools_arg_max_int" orelse nm = "ortools_arg_max_bool" then (asI (a 2), asI (a 3))
                else if nm = "minimum_arg_int" orelse nm = "fzn_minimum_arg_int" orelse nm = "fzn_minimum_arg_bool" then (one, IntInf.~ one)
                else (one, one)
              val n = Vector.length xs
              fun findBest (i, bestI, bestV) =
                if i >= n then bestI
                else
                  let val v = IntInf.* (mult, Vector.sub (xs, i))
                  in
                    if IntInf.> (v, bestV) then findBest (i + 1, i, v)
                    else findBest (i + 1, bestI, bestV)
                  end
            in
              n > 0 andalso z = IntInf.+ (minI, IntInf.fromInt (findBest (1, 0, IntInf.* (mult, Vector.sub (xs, 0)))))
            end
          else if nm = "sliding_sum" then
            let
              val lo = asI (a 0)
              val hi = asI (a 1)
              val seq = IntInf.toInt (asI (a 2))
              val xs = asIVec (a 3)
              val k = Vector.length xs
              fun check i =
                if i + seq > k then true
                else
                  let
                    fun sum (j, acc) = if j >= i + seq then acc else sum (j + 1, IntInf.+ (acc, Vector.sub (xs, j)))
                    val s = sum (i, zero)
                  in IntInf.>= (s, lo) andalso IntInf.<= (s, hi) andalso check (i + 1) end
            in check 0 end
          else if nm = "sort" then
            let
              val xs = ListSort.sort IntInf.compare (Vector.foldr (op ::) [] (asIVec (a 0)))
              val ys = Vector.foldr (op ::) [] (asIVec (a 1))
            in xs = ys end
          else false
        end

      fun checkCons (_, []) = NONE
        | checkCons (idx, cd :: rest) =
            let
              val ok = checkOneCon cd handle _ => false
            in
              if ok then checkCons (idx + 1, rest)
              else SOME ("FlatZinc constraint #" ^ Int.toString idx ^ " (" ^ #name cd ^ ") violated")
            end
    in
      case checkVars (#variables mdl) of
        SOME e => SOME e
      | NONE => checkCons (0, #constraints mdl)
    end
    handle E.Error {message, ...} => SOME message

  (* ======================================================================
     5. Standard MiniZinc Solution Formatter & Driver
     ====================================================================== *)

  fun hasAtomAnn (target : string, anns : ann list) : bool =
    List.exists (fn AnnAtom s => s = target | _ => false) anns

  fun findOutputArrayAnn (anns : ann list) : (IntInf.int * IntInf.int) list option =
    let
      fun extractRange (AnnExpr (ESetRange (lo, hi))) = SOME (lo, hi)
        | extractRange _ = NONE
      fun scan [] = NONE
        | scan (AnnCall ("output_array", [AnnArray items]) :: _) =
            let
              val ranges =
                List.foldr (fn (it, acc) =>
                  case extractRange it of SOME r => r :: acc | NONE => acc) [] items
            in SOME ranges end
        | scan (_ :: rest) = scan rest
    in scan anns end

  fun fmtEvalVal (isBool : bool, ev : eval_val) : string =
    case ev of
      EVInt n => if isBool then (if n <> zero then "true" else "false") else fmtInt n
    | EVSet xs => "{" ^ String.concatWith ", " (List.map fmtInt xs) ^ "}"
    | EVArray vs => "[" ^ String.concatWith ", " (Vector.foldr (fn (v, a) => fmtEvalVal (isBool, v) :: a) [] vs) ^ "]"

  fun formatSolution (mdl : model, sol : solution) : string =
    case #status sol of
      S.Infeasible => "=====UNSATISFIABLE=====\n"
    | S.Unknown => "=====UNKNOWN=====\n"
    | S.ModelInvalid => "=====ERROR=====\n"
    | st =>
        let
          val (eval, _) = evalEnvBuild (mdl, #values sol)
          val buf = CharBuf.new 128
          fun emitVar (vd : var_decl) =
            let
              val isBool = (case #domain vd of DomBool => true | _ => false)
            in
              if not (#isArray vd) andalso hasAtomAnn ("output_var", #annotations vd) then
                let val v = eval (EIdent (#name vd))
                in CharBuf.pushString (buf, #name vd ^ " = " ^ fmtEvalVal (isBool, v) ^ ";\n") end
              else
                case findOutputArrayAnn (#annotations vd) of
                  NONE => ()
                | SOME dims =>
                    let
                      val v = eval (EIdent (#name vd))
                      val dimCount = List.length dims
                      val arrStr = fmtEvalVal (isBool, v)
                    in
                      if dimCount = 0 then
                        CharBuf.pushString (buf, #name vd ^ " = " ^ arrStr ^ ";\n")
                      else
                        let
                          val dimStrs = List.map (fn (lo, hi) => fmtInt lo ^ ".." ^ fmtInt hi) dims
                        in
                          CharBuf.pushString (buf,
                            #name vd ^ " = array" ^ Int.toString dimCount ^ "d("
                            ^ String.concatWith ", " dimStrs ^ ", " ^ arrStr ^ ");\n")
                        end
                    end
            end
          val () = List.app emitVar (#variables mdl)
          val () = CharBuf.pushString (buf, "----------\n")
          val () =
            if st = S.Optimal then CharBuf.pushString (buf, "==========\n")
            else ()
        in
          CharBuf.toString buf
        end

  fun solve (opts : S.options) (mdl : model) : solution =
    let
      val fl = flatten (#limits opts) mdl
      val resp = S.solve opts (cpModel fl)
      val vals =
        case #status resp of
          S.Optimal => extractSolution (fl, #solution resp)
        | S.Feasible => extractSolution (fl, #solution resp)
        | _ => []
      val objOpt =
        case (#goal (#solve mdl), #status resp) of
          (Satisfy, _) => NONE
        | (_, S.Optimal) => SOME (#objectiveValue resp)
        | (_, S.Feasible) => SOME (#objectiveValue resp)
        | _ => NONE
    in
      {status = #status resp,
       values = vals,
       objectiveValue = objOpt,
       cpResponse = resp}
    end

  fun solveString (opts : S.options) (src : string) : solution =
    solve opts (parse (#limits opts) src)
end
