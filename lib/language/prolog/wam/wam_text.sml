(* Deterministic S-expression printer and parser for WAM-lite programs
   (wam_text_sig.sml).

   Implements: WAM_TEXT *)
structure WamText : WAM_TEXT =
struct
  exception ParseError of int * string

  (* ---- Printing helpers ---- *)

  fun fmtInt (n : int) : string =
    if n < 0 then "-" ^ IntInf.toString (IntInf.~ (IntInf.fromInt n))
    else Int.toString n

  fun fmtIntInf (z : IntInf.int) : string =
    if IntInf.< (z, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ z)
    else IntInf.toString z

  fun fmtReal (f : real) : string =
    if Real.isNan f then "nan"
    else if Real.== (f, Real.posInf) then "+inf"
    else if Real.== (f, Real.negInf) then "-inf"
    else if Real.== (f, 0.0) then
      if Real.signBit f then "-0.0" else "0.0"
    else
      let
        val raw = Real.fmt (StringCvt.GEN (SOME 17)) f
        val clean = String.translate (fn #"~" => "-" | c => String.str c) raw
        val hasFrac =
          CharVector.exists (fn c => c = #"." orelse c = #"e" orelse c = #"E") clean
      in
        if hasFrac then clean else clean ^ ".0"
      end

  fun pad3 (n : int) : string =
    let val s = Int.toString n
    in
      case String.size s of
        1 => "00" ^ s
      | 2 => "0" ^ s
      | _ => s
    end

  fun fmtString (s : string) : string =
    let
      fun esc c =
        case c of
          #"\\" => "\\\\"
        | #"\"" => "\\\""
        | #"\n" => "\\n"
        | #"\r" => "\\r"
        | #"\t" => "\\t"
        | _ =>
            let val k = Char.ord c
            in
              if k >= 32 andalso k <= 126 then String.str c
              else "\\" ^ pad3 k
            end
    in
      "\"" ^ String.translate esc s ^ "\""
    end

  fun fmtBool true = "true"
    | fmtBool false = "false"

  fun showDet (d : Wam.det) : string =
    case d of
      Wam.Det => "det"
    | Wam.Semidet => "semidet"
    | Wam.Multi => "multi"
    | Wam.Nondet => "nondet"

  fun showPi ({module, name, arity} : Wam.pi) : string =
    "(pi " ^ fmtString module ^ " " ^ fmtString name ^ " " ^ fmtInt arity ^ ")"

  fun fmtIntList (xs : int list) : string =
    "(" ^ String.concatWith " " (List.map fmtInt xs) ^ ")"

  fun fmtPairList (xs : (int * int) list) : string =
    "(" ^ String.concatWith " " (List.map (fn (a, b) => "(" ^ fmtInt a ^ " " ^ fmtInt b ^ ")") xs) ^ ")"

  fun fmtIntInfPairList (xs : (IntInf.int * int) list) : string =
    "(" ^ String.concatWith " " (List.map (fn (a, b) => "(" ^ fmtIntInf a ^ " " ^ fmtInt b ^ ")") xs) ^ ")"

  fun showInstr (i : Wam.instr) : string =
    case i of
      Wam.GetVar (d, s) => "(get-var " ^ fmtInt d ^ " " ^ fmtInt s ^ ")"
    | Wam.GetVal (r1, r2) => "(get-val " ^ fmtInt r1 ^ " " ^ fmtInt r2 ^ ")"
    | Wam.GetAtom (a, r) => "(get-atom " ^ fmtInt a ^ " " ^ fmtInt r ^ ")"
    | Wam.GetInt (z, r) => "(get-int " ^ fmtIntInf z ^ " " ^ fmtInt r ^ ")"
    | Wam.GetFloat (f, r) => "(get-float " ^ fmtReal f ^ " " ^ fmtInt r ^ ")"
    | Wam.GetString (s, r) => "(get-string " ^ fmtString s ^ " " ^ fmtInt r ^ ")"
    | Wam.GetRat (p, q, r) => "(get-rat " ^ fmtIntInf p ^ " " ^ fmtIntInf q ^ " " ^ fmtInt r ^ ")"
    | Wam.GetList (s, h, t) => "(get-list " ^ fmtInt s ^ " " ^ fmtInt h ^ " " ^ fmtInt t ^ ")"
    | Wam.GetStr (fid, ar, s, args) =>
        "(get-str " ^ fmtInt fid ^ " " ^ fmtInt ar ^ " " ^ fmtInt s ^ " " ^ fmtIntList args ^ ")"
    | Wam.PutVar r => "(put-var " ^ fmtInt r ^ ")"
    | Wam.PutAtom (r, a) => "(put-atom " ^ fmtInt r ^ " " ^ fmtInt a ^ ")"
    | Wam.PutInt (r, z) => "(put-int " ^ fmtInt r ^ " " ^ fmtIntInf z ^ ")"
    | Wam.PutFloat (r, f) => "(put-float " ^ fmtInt r ^ " " ^ fmtReal f ^ ")"
    | Wam.PutString (r, s) => "(put-string " ^ fmtInt r ^ " " ^ fmtString s ^ ")"
    | Wam.PutRat (r, p, q) => "(put-rat " ^ fmtInt r ^ " " ^ fmtIntInf p ^ " " ^ fmtIntInf q ^ ")"
    | Wam.PutList (d, h, t) => "(put-list " ^ fmtInt d ^ " " ^ fmtInt h ^ " " ^ fmtInt t ^ ")"
    | Wam.PutStr (d, fid, args) =>
        "(put-str " ^ fmtInt d ^ " " ^ fmtInt fid ^ " " ^ fmtIntList args ^ ")"
    | Wam.PutDict (d, tg, kvs) =>
        "(put-dict " ^ fmtInt d ^ " " ^ fmtInt tg ^ " " ^ fmtPairList kvs ^ ")"
    | Wam.SwitchOnTerm {arg, l_var, l_atom, l_int, l_float, l_list, l_str, l_other} =>
        let
          fun arm (_, NONE) = []
            | arm (tag, SOME l) = ["(" ^ tag ^ " " ^ fmtInt l ^ ")"]
          val parts =
            arm ("var", l_var) @ arm ("atom", l_atom) @ arm ("int", l_int)
            @ arm ("float", l_float) @ arm ("list", l_list) @ arm ("str", l_str)
            @ arm ("other", l_other)
        in
          case parts of
            [] => "(switch-on-term " ^ fmtInt arg ^ ")"
          | _ => "(switch-on-term " ^ fmtInt arg ^ " " ^ String.concatWith " " parts ^ ")"
        end
    | Wam.SwitchOnConst {arg, atoms, ints, default} =>
        let
          val defPart =
            case default of
              NONE => ""
            | SOME l => " (default " ^ fmtInt l ^ ")"
        in
          "(switch-on-const " ^ fmtInt arg ^ " (atoms " ^ fmtPairList atoms
          ^ ") (ints " ^ fmtIntInfPairList ints ^ ")" ^ defPart ^ ")"
        end
    | Wam.SwitchOnStruct {arg, table, default} =>
        let
          val defPart =
            case default of
              NONE => ""
            | SOME l => " (default " ^ fmtInt l ^ ")"
        in
          "(switch-on-struct " ^ fmtInt arg ^ " " ^ fmtPairList table ^ defPart ^ ")"
        end
    | Wam.Try (b, a) => "(try " ^ fmtInt b ^ " " ^ fmtInt a ^ ")"
    | Wam.Retry (b, a) => "(retry " ^ fmtInt b ^ " " ^ fmtInt a ^ ")"
    | Wam.Trust b => "(trust " ^ fmtInt b ^ ")"
    | Wam.Jump l => "(jump " ^ fmtInt l ^ ")"
    | Wam.GetLevel r => "(get-level " ^ fmtInt r ^ ")"
    | Wam.Cut r => "(cut " ^ fmtInt r ^ ")"
    | Wam.NeckCut => "(neck-cut)"
    | Wam.Call (pi, args, cont) =>
        "(call " ^ showPi pi ^ " " ^ fmtIntList args ^ " " ^ fmtInt cont ^ ")"
    | Wam.Execute (pi, args) =>
        "(execute " ^ showPi pi ^ " " ^ fmtIntList args ^ ")"
    | Wam.Proceed => "(proceed)"
    | Wam.Fail => "(fail)"
    | Wam.DirectCall (pi, args, NONE) =>
        "(direct-call " ^ showPi pi ^ " " ^ fmtIntList args ^ ")"
    | Wam.DirectCall (pi, args, SOME r) =>
        "(direct-call " ^ showPi pi ^ " " ^ fmtIntList args ^ " -> " ^ fmtInt r ^ ")"
    | Wam.BranchBool (r, lt, lf) =>
        "(branch-bool " ^ fmtInt r ^ " " ^ fmtInt lt ^ " " ^ fmtInt lf ^ ")"
    | Wam.Catch (b, ball, h) =>
        "(catch " ^ fmtInt b ^ " " ^ fmtInt ball ^ " " ^ fmtInt h ^ ")"
    | Wam.Throw r => "(throw " ^ fmtInt r ^ ")"
    | Wam.Reset (b, ball, cont, a) =>
        "(reset " ^ fmtInt b ^ " " ^ fmtInt ball ^ " " ^ fmtInt cont ^ " " ^ fmtInt a ^ ")"
    | Wam.Shift r => "(shift " ^ fmtInt r ^ ")"
    | Wam.Builtin (name, args, NONE) =>
        "(builtin " ^ fmtString name ^ " " ^ fmtIntList args ^ ")"
    | Wam.Builtin (name, args, SOME r) =>
        "(builtin " ^ fmtString name ^ " " ^ fmtIntList args ^ " -> " ^ fmtInt r ^ ")"
    | Wam.Span (file, line, col) =>
        "(span " ^ fmtString file ^ " " ^ fmtInt line ^ " " ^ fmtInt col ^ ")"

  fun showBlock ({label, instrs} : Wam.block) : string =
    let
      val head = "    (block " ^ fmtInt label
      val body = List.map (fn i => "      " ^ showInstr i) instrs
    in
      case body of
        [] => head ^ ")"
      | _ => head ^ "\n" ^ String.concatWith "\n" body ^ ")"
    end

  fun showProc ({pi, det, shift_free, dynamic, arity, nregs, entry, blocks} : Wam.proc) : string =
    let
      val header =
        "  (proc " ^ showPi pi ^ "\n"
        ^ "    (det " ^ showDet det ^ ")\n"
        ^ "    (shift-free " ^ fmtBool shift_free ^ ")\n"
        ^ "    (dynamic " ^ fmtBool dynamic ^ ")\n"
        ^ "    (arity " ^ fmtInt arity ^ ")\n"
        ^ "    (nregs " ^ fmtInt nregs ^ ")\n"
        ^ "    (entry " ^ fmtInt entry ^ ")"
      val bs = List.map showBlock blocks
    in
      case bs of
        [] => header ^ ")"
      | _ => header ^ "\n" ^ String.concatWith "\n" bs ^ ")"
    end

  fun show ({atoms, functors, procs, init} : Wam.program) : string =
    let
      val atomLines =
        List.tabulate (Vector.length atoms, fn i =>
          "    (" ^ fmtInt i ^ " " ^ fmtString (Vector.sub (atoms, i)) ^ ")")
      val atomsSec =
        case atomLines of
          [] => "  (atoms)"
        | _ => "  (atoms\n" ^ String.concatWith "\n" atomLines ^ ")"
      val funcLines =
        List.tabulate (Vector.length functors, fn i =>
          let val (a, ar) = Vector.sub (functors, i)
          in "    (" ^ fmtInt i ^ " " ^ fmtInt a ^ " " ^ fmtInt ar ^ ")" end)
      val funcsSec =
        case funcLines of
          [] => "  (functors)"
        | _ => "  (functors\n" ^ String.concatWith "\n" funcLines ^ ")"
      val initLines = List.map (fn pi => "    " ^ showPi pi) init
      val initSec =
        case initLines of
          [] => "  (init)"
        | _ => "  (init\n" ^ String.concatWith "\n" initLines ^ ")"
      val procSecs = List.map showProc procs
      val allSecs = atomsSec :: funcsSec :: initSec :: procSecs
    in
      "(wam\n" ^ String.concatWith "\n" allSecs ^ ")\n"
    end

  (* ---- S-expression tokenizer and reader ---- *)

  datatype tok =
      TLParen of int
    | TRParen of int
    | TStr of string * int
    | TSym of string * int

  fun isSpace c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"

  fun isDelim c = isSpace c orelse c = #"(" orelse c = #")" orelse c = #";" orelse c = #"\""

  fun tokenize (text : string) : tok list =
    let
      val n = String.size text
      fun skipComment (i, line) =
        if i >= n then (i, line)
        else if String.sub (text, i) = #"\n" then (i + 1, line + 1)
        else skipComment (i + 1, line)
      fun readString (i, line, startLine, acc) =
        if i >= n then raise ParseError (startLine, "unterminated string literal")
        else
          let val c = String.sub (text, i)
          in
            if c = #"\"" then (String.implode (List.rev acc), i + 1, line)
            else if c = #"\n" then raise ParseError (line, "unescaped newline in string literal")
            else if c = #"\\" then
              if i + 1 >= n then raise ParseError (line, "unterminated escape in string literal")
              else
                let val e = String.sub (text, i + 1)
                in
                  case e of
                    #"\\" => readString (i + 2, line, startLine, #"\\" :: acc)
                  | #"\"" => readString (i + 2, line, startLine, #"\"" :: acc)
                  | #"n" => readString (i + 2, line, startLine, #"\n" :: acc)
                  | #"r" => readString (i + 2, line, startLine, #"\r" :: acc)
                  | #"t" => readString (i + 2, line, startLine, #"\t" :: acc)
                  | _ =>
                      if Char.isDigit e andalso i + 3 < n
                         andalso Char.isDigit (String.sub (text, i + 2))
                         andalso Char.isDigit (String.sub (text, i + 3))
                      then
                        let
                          val d1 = Char.ord e - Char.ord #"0"
                          val d2 = Char.ord (String.sub (text, i + 2)) - Char.ord #"0"
                          val d3 = Char.ord (String.sub (text, i + 3)) - Char.ord #"0"
                          val code = d1 * 100 + d2 * 10 + d3
                        in
                          if code > 255 then
                            raise ParseError (line, "byte escape out of range: \\" ^ Int.toString code)
                          else
                            readString (i + 4, line, startLine, Char.chr code :: acc)
                        end
                      else raise ParseError (line, "invalid escape sequence in string literal")
                end
            else readString (i + 1, line, startLine, c :: acc)
          end
      fun readSym (i, start) =
        if i >= n orelse isDelim (String.sub (text, i)) then
          (String.substring (text, start, i - start), i)
        else readSym (i + 1, start)
      fun loop (i, line, acc) =
        if i >= n then List.rev acc
        else
          let val c = String.sub (text, i)
          in
            if c = #"\n" then loop (i + 1, line + 1, acc)
            else if isSpace c then loop (i + 1, line, acc)
            else if c = #";" then
              let val (i', line') = skipComment (i + 1, line)
              in loop (i', line', acc) end
            else if c = #"(" then loop (i + 1, line, TLParen line :: acc)
            else if c = #")" then loop (i + 1, line, TRParen line :: acc)
            else if c = #"\"" then
              let val (s, i', line') = readString (i + 1, line, line, [])
              in loop (i', line', TStr (s, line) :: acc) end
            else
              let val (sym, i') = readSym (i + 1, i)
              in loop (i', line, TSym (sym, line) :: acc) end
          end
    in
      loop (0, 1, [])
    end

  datatype sexpr =
      SList of sexpr list * int
    | SStr of string * int
    | SSym of string * int

  fun sexprLine (SList (_, l)) = l
    | sexprLine (SStr (_, l)) = l
    | sexprLine (SSym (_, l)) = l

  fun parseSexprs (toks : tok list) : sexpr list =
    let
      fun readOne [] = NONE
        | readOne (TRParen l :: _) = raise ParseError (l, "unexpected ')'")
        | readOne (TStr (s, l) :: rest) = SOME (SStr (s, l), rest)
        | readOne (TSym (s, l) :: rest) = SOME (SSym (s, l), rest)
        | readOne (TLParen l :: rest) =
            let
              fun readList (TRParen _ :: r, acc) = (SList (List.rev acc, l), r)
                | readList ([], _) = raise ParseError (l, "unclosed '('")
                | readList (ts, acc) =
                    (case readOne ts of
                       NONE => raise ParseError (l, "unclosed '('")
                     | SOME (e, r) => readList (r, e :: acc))
            in
              SOME (readList (rest, []))
            end
      fun readAll (ts, acc) =
        case readOne ts of
          NONE => List.rev acc
        | SOME (e, r) => readAll (r, e :: acc)
    in
      readAll (toks, [])
    end

  (* ---- S-expression decoding ---- *)

  fun expectSym (SSym (s, _)) = s
    | expectSym e = raise ParseError (sexprLine e, "expected symbol")

  fun expectStr (SStr (s, _)) = s
    | expectStr e = raise ParseError (sexprLine e, "expected string")

  fun expectList (SList (xs, _)) = xs
    | expectList e = raise ParseError (sexprLine e, "expected list")

  fun parseIntStr (s : string, line : int) : int =
    let
      val norm =
        if String.size s > 0 andalso String.sub (s, 0) = #"-" then
          "~" ^ String.extract (s, 1, NONE)
        else s
    in
      case Int.fromString norm of
        SOME n =>
          if fmtInt n = s orelse (String.size s > 0 andalso String.sub (s, 0) = #"~" andalso Int.toString n = s)
          then n
          else raise ParseError (line, "invalid integer: " ^ s)
      | NONE => raise ParseError (line, "expected integer, got " ^ s)
    end
    handle Overflow => raise ParseError (line, "integer out of range: " ^ s)

  fun expectInt (SSym (s, l)) = parseIntStr (s, l)
    | expectInt e = raise ParseError (sexprLine e, "expected integer")

  fun parseIntInfStr (s : string, line : int) : IntInf.int =
    let
      val norm =
        if String.size s > 0 andalso String.sub (s, 0) = #"-" then
          "~" ^ String.extract (s, 1, NONE)
        else s
    in
      case IntInf.fromString norm of
        SOME z =>
          if fmtIntInf z = s orelse (String.size s > 0 andalso String.sub (s, 0) = #"~" andalso IntInf.toString z = s)
          then z
          else raise ParseError (line, "invalid arbitrary-precision integer: " ^ s)
      | NONE => raise ParseError (line, "expected integer, got " ^ s)
    end

  fun expectIntInf (SSym (s, l)) = parseIntInfStr (s, l)
    | expectIntInf e = raise ParseError (sexprLine e, "expected integer")

  fun expectReal (SSym (s, l)) : real =
        (case s of
           "nan" => Real.posInf - Real.posInf
         | "+inf" => Real.posInf
         | "inf" => Real.posInf
         | "-inf" => Real.negInf
         | "~inf" => Real.negInf
         | "-0.0" => Real.copySign (0.0, ~1.0)
         | "~0.0" => Real.copySign (0.0, ~1.0)
         | "-0" => Real.copySign (0.0, ~1.0)
         | _ =>
             let
               val norm = String.translate (fn #"-" => "~" | c => String.str c) s
             in
               case Real.scan Substring.getc (Substring.full norm) of
                 SOME (r, rest) =>
                   if Substring.isEmpty rest then r
                   else raise ParseError (l, "expected float, got " ^ s)
               | NONE => raise ParseError (l, "expected float, got " ^ s)
             end)
    | expectReal e = raise ParseError (sexprLine e, "expected float")

  fun expectBool (SSym ("true", _)) = true
    | expectBool (SSym ("false", _)) = false
    | expectBool e = raise ParseError (sexprLine e, "expected boolean (true or false)")

  fun expectDet (SSym ("det", _)) = Wam.Det
    | expectDet (SSym ("semidet", _)) = Wam.Semidet
    | expectDet (SSym ("multi", _)) = Wam.Multi
    | expectDet (SSym ("nondet", _)) = Wam.Nondet
    | expectDet e = raise ParseError (sexprLine e, "expected det (det, semidet, multi, or nondet)")

  fun expectPi (SList ([SSym ("pi", _), m, n, ar], _)) : Wam.pi =
        {module = expectStr m, name = expectStr n, arity = expectInt ar}
    | expectPi e = raise ParseError (sexprLine e, "expected (pi \"mod\" \"name\" arity)")

  fun expectIntList (e : sexpr) : int list =
    List.map expectInt (expectList e)

  fun expectPairList (e : sexpr) : (int * int) list =
    List.map (fn p =>
      case expectList p of
        [a, b] => (expectInt a, expectInt b)
      | _ => raise ParseError (sexprLine p, "expected (int int) pair")) (expectList e)

  fun expectIntInfPairList (e : sexpr) : (IntInf.int * int) list =
    List.map (fn p =>
      case expectList p of
        [a, b] => (expectIntInf a, expectInt b)
      | _ => raise ParseError (sexprLine p, "expected (intinf int) pair")) (expectList e)

  fun parseSwitchOnTerm (line : int, arg : int, arms : sexpr list) : Wam.instr =
    let
      fun go ([], lv, la, li, lf, ll, ls, lo) =
            Wam.SwitchOnTerm {
              arg = arg, l_var = lv, l_atom = la, l_int = li,
              l_float = lf, l_list = ll, l_str = ls, l_other = lo
            }
        | go (arm :: rest, lv, la, li, lf, ll, ls, lo) =
            (case expectList arm of
               [SSym (tag, tl), l] =>
                 let val lbl = SOME (expectInt l)
                 in
                   case tag of
                     "var" => go (rest, lbl, la, li, lf, ll, ls, lo)
                   | "atom" => go (rest, lv, lbl, li, lf, ll, ls, lo)
                   | "int" => go (rest, lv, la, lbl, lf, ll, ls, lo)
                   | "float" => go (rest, lv, la, li, lbl, ll, ls, lo)
                   | "list" => go (rest, lv, la, li, lf, lbl, ls, lo)
                   | "str" => go (rest, lv, la, li, lf, ll, lbl, lo)
                   | "other" => go (rest, lv, la, li, lf, ll, ls, lbl)
                   | _ => raise ParseError (tl, "unknown switch-on-term arm: " ^ tag)
                 end
             | _ => raise ParseError (sexprLine arm, "expected (tag label) in switch-on-term"))
      val _ = line
    in
      go (arms, NONE, NONE, NONE, NONE, NONE, NONE, NONE)
    end

  fun parseSwitchOnConst (line : int, arg : int, clauses : sexpr list) : Wam.instr =
    let
      fun go ([], atoms, ints, def) =
            Wam.SwitchOnConst {arg = arg, atoms = atoms, ints = ints, default = def}
        | go (c :: rest, atoms, ints, def) =
            (case expectList c of
               [SSym ("atoms", _), lst] => go (rest, expectPairList lst, ints, def)
             | [SSym ("ints", _), lst] => go (rest, atoms, expectIntInfPairList lst, def)
             | [SSym ("default", _), l] => go (rest, atoms, ints, SOME (expectInt l))
             | _ => raise ParseError (sexprLine c, "invalid clause in switch-on-const"))
      val _ = line
    in
      go (clauses, [], [], NONE)
    end

  fun parseInstr (e : sexpr) : Wam.instr =
    let val line = sexprLine e
    in
      case expectList e of
        [SSym ("get-var", _), d, s] => Wam.GetVar (expectInt d, expectInt s)
      | [SSym ("get-val", _), r1, r2] => Wam.GetVal (expectInt r1, expectInt r2)
      | [SSym ("get-atom", _), a, r] => Wam.GetAtom (expectInt a, expectInt r)
      | [SSym ("get-int", _), z, r] => Wam.GetInt (expectIntInf z, expectInt r)
      | [SSym ("get-float", _), f, r] => Wam.GetFloat (expectReal f, expectInt r)
      | [SSym ("get-string", _), s, r] => Wam.GetString (expectStr s, expectInt r)
      | [SSym ("get-rat", _), p, q, r] => Wam.GetRat (expectIntInf p, expectIntInf q, expectInt r)
      | [SSym ("get-list", _), s, h, t] => Wam.GetList (expectInt s, expectInt h, expectInt t)
      | [SSym ("get-str", _), fid, ar, s, args] =>
          Wam.GetStr (expectInt fid, expectInt ar, expectInt s, expectIntList args)
      | [SSym ("put-var", _), r] => Wam.PutVar (expectInt r)
      | [SSym ("put-atom", _), r, a] => Wam.PutAtom (expectInt r, expectInt a)
      | [SSym ("put-int", _), r, z] => Wam.PutInt (expectInt r, expectIntInf z)
      | [SSym ("put-float", _), r, f] => Wam.PutFloat (expectInt r, expectReal f)
      | [SSym ("put-string", _), r, s] => Wam.PutString (expectInt r, expectStr s)
      | [SSym ("put-rat", _), r, p, q] => Wam.PutRat (expectInt r, expectIntInf p, expectIntInf q)
      | [SSym ("put-list", _), d, h, t] => Wam.PutList (expectInt d, expectInt h, expectInt t)
      | [SSym ("put-str", _), d, fid, args] =>
          Wam.PutStr (expectInt d, expectInt fid, expectIntList args)
      | [SSym ("put-dict", _), d, tg, kvs] =>
          Wam.PutDict (expectInt d, expectInt tg, expectPairList kvs)
      | SSym ("switch-on-term", _) :: arg :: arms =>
          parseSwitchOnTerm (line, expectInt arg, arms)
      | SSym ("switch-on-const", _) :: arg :: clauses =>
          parseSwitchOnConst (line, expectInt arg, clauses)
      | [SSym ("switch-on-struct", _), arg, tbl] =>
          Wam.SwitchOnStruct {arg = expectInt arg, table = expectPairList tbl, default = NONE}
      | [SSym ("switch-on-struct", _), arg, tbl, SList ([SSym ("default", _), d], _)] =>
          Wam.SwitchOnStruct {arg = expectInt arg, table = expectPairList tbl, default = SOME (expectInt d)}
      | [SSym ("try", _), b, a] => Wam.Try (expectInt b, expectInt a)
      | [SSym ("retry", _), b, a] => Wam.Retry (expectInt b, expectInt a)
      | [SSym ("trust", _), b] => Wam.Trust (expectInt b)
      | [SSym ("jump", _), l] => Wam.Jump (expectInt l)
      | [SSym ("get-level", _), r] => Wam.GetLevel (expectInt r)
      | [SSym ("cut", _), r] => Wam.Cut (expectInt r)
      | [SSym ("neck-cut", _)] => Wam.NeckCut
      | [SSym ("call", _), pi, args, cont] =>
          Wam.Call (expectPi pi, expectIntList args, expectInt cont)
      | [SSym ("execute", _), pi, args] =>
          Wam.Execute (expectPi pi, expectIntList args)
      | [SSym ("proceed", _)] => Wam.Proceed
      | [SSym ("fail", _)] => Wam.Fail
      | [SSym ("direct-call", _), pi, args] =>
          Wam.DirectCall (expectPi pi, expectIntList args, NONE)
      | [SSym ("direct-call", _), pi, args, SSym ("->", _), r] =>
          Wam.DirectCall (expectPi pi, expectIntList args, SOME (expectInt r))
      | [SSym ("branch-bool", _), r, lt, lf] =>
          Wam.BranchBool (expectInt r, expectInt lt, expectInt lf)
      | [SSym ("catch", _), b, ball, h] =>
          Wam.Catch (expectInt b, expectInt ball, expectInt h)
      | [SSym ("throw", _), r] => Wam.Throw (expectInt r)
      | [SSym ("reset", _), b, ball, cont, a] =>
          Wam.Reset (expectInt b, expectInt ball, expectInt cont, expectInt a)
      | [SSym ("shift", _), r] => Wam.Shift (expectInt r)
      | [SSym ("builtin", _), name, args] =>
          Wam.Builtin (expectStr name, expectIntList args, NONE)
      | [SSym ("builtin", _), name, args, SSym ("->", _), r] =>
          Wam.Builtin (expectStr name, expectIntList args, SOME (expectInt r))
      | [SSym ("span", _), file, ln, col] =>
          Wam.Span (expectStr file, expectInt ln, expectInt col)
      | SSym (opName, _) :: _ => raise ParseError (line, "invalid instruction form: " ^ opName)
      | _ => raise ParseError (line, "expected instruction form")
    end

  fun parseBlock (e : sexpr) : Wam.block =
    case expectList e of
      SSym ("block", _) :: lbl :: instrs =>
        {label = expectInt lbl, instrs = List.map parseInstr instrs}
    | _ => raise ParseError (sexprLine e, "expected (block LABEL INSTR ...)")

  fun parseProc (e : sexpr) : Wam.proc =
    let val line = sexprLine e
    in
      case expectList e of
        SSym ("proc", _) :: piForm :: rest =>
          let
            val pi = expectPi piForm
            fun go ([], det, sf, dyn, ar, nr, ent, bs) =
                  (case (det, sf, dyn, ar, nr, ent) of
                     (SOME d, SOME s, SOME dy, SOME a, SOME n, SOME en) =>
                       {pi = pi, det = d, shift_free = s, dynamic = dy,
                        arity = a, nregs = n, entry = en, blocks = List.rev bs}
                   | _ => raise ParseError (line, "proc missing required metadata fields"))
              | go (item :: more, det, sf, dyn, ar, nr, ent, bs) =
                  (case expectList item of
                     [SSym ("det", _), v] =>
                       go (more, SOME (expectDet v), sf, dyn, ar, nr, ent, bs)
                   | [SSym ("shift-free", _), v] =>
                       go (more, det, SOME (expectBool v), dyn, ar, nr, ent, bs)
                   | [SSym ("dynamic", _), v] =>
                       go (more, det, sf, SOME (expectBool v), ar, nr, ent, bs)
                   | [SSym ("arity", _), v] =>
                       go (more, det, sf, dyn, SOME (expectInt v), nr, ent, bs)
                   | [SSym ("nregs", _), v] =>
                       go (more, det, sf, dyn, ar, SOME (expectInt v), ent, bs)
                   | [SSym ("entry", _), v] =>
                       go (more, det, sf, dyn, ar, nr, SOME (expectInt v), bs)
                   | SSym ("block", _) :: _ =>
                       go (more, det, sf, dyn, ar, nr, ent, parseBlock item :: bs)
                   | _ => raise ParseError (sexprLine item, "unexpected form in proc"))
          in
            go (rest, NONE, NONE, NONE, NONE, NONE, NONE, [])
          end
      | _ => raise ParseError (line, "expected (proc (pi ...) ...)")
    end

  fun parseAtoms (entries : sexpr list) : string vector =
    let
      fun go ([], _, acc) = Vector.fromList (List.rev acc)
        | go (e :: rest, idx, acc) =
            (case expectList e of
               [idE, nameE] =>
                 let
                   val id = expectInt idE
                   val name = expectStr nameE
                 in
                   if id <> idx then
                     raise ParseError (sexprLine e,
                       "atom id " ^ Int.toString id ^ " out of sequence (expected " ^ Int.toString idx ^ ")")
                   else go (rest, idx + 1, name :: acc)
                 end
             | _ => raise ParseError (sexprLine e, "expected (id \"name\") in atoms"))
    in
      go (entries, 0, [])
    end

  fun parseFunctors (entries : sexpr list) : (int * int) vector =
    let
      fun go ([], _, acc) = Vector.fromList (List.rev acc)
        | go (e :: rest, idx, acc) =
            (case expectList e of
               [idE, atomE, arE] =>
                 let
                   val id = expectInt idE
                   val atomId = expectInt atomE
                   val arity = expectInt arE
                 in
                   if id <> idx then
                     raise ParseError (sexprLine e,
                       "functor id " ^ Int.toString id ^ " out of sequence (expected " ^ Int.toString idx ^ ")")
                   else go (rest, idx + 1, (atomId, arity) :: acc)
                 end
             | _ => raise ParseError (sexprLine e, "expected (id atomId arity) in functors"))
    in
      go (entries, 0, [])
    end

  fun parse (text : string) : Wam.program =
    case parseSexprs (tokenize text) of
      [SList (SSym ("wam", _) :: sections, line)] =>
        let
          fun go ([], atoms, functors, init, procs) =
                {atoms = Option.getOpt (atoms, Vector.fromList []),
                 functors = Option.getOpt (functors, Vector.fromList []),
                 init = Option.getOpt (init, []),
                 procs = List.rev procs}
            | go (sec :: rest, atoms, functors, init, procs) =
                (case expectList sec of
                   SSym ("atoms", _) :: entries =>
                     go (rest, SOME (parseAtoms entries), functors, init, procs)
                 | SSym ("functors", _) :: entries =>
                     go (rest, atoms, SOME (parseFunctors entries), init, procs)
                 | SSym ("init", _) :: pis =>
                     go (rest, atoms, functors, SOME (List.map expectPi pis), procs)
                 | SSym ("proc", _) :: _ =>
                     go (rest, atoms, functors, init, parseProc sec :: procs)
                 | _ => raise ParseError (sexprLine sec, "unexpected top-level section in wam"))
          val _ = line
        in
          go (sections, NONE, NONE, NONE, [])
        end
    | [] => raise ParseError (1, "empty WAM-lite input")
    | e :: _ => raise ParseError (sexprLine e, "expected single top-level (wam ...) form")
end
