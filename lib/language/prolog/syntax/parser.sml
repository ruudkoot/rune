(* Implements: PL_PARSER *)
structure PlParser :> PL_PARSER =
struct
  structure S = PlSource
  structure T = PlToken
  structure A = PlAst

  type state = {ops : PlOp.table, lexer : PlLexer.config}

  val strictIsoState : state = {ops = PlOp.iso, lexer = PlLexer.strictIsoConfig}

  val swiState : state = {
    ops = PlOp.merge (PlOp.iso,
            PlOp.merge (PlOp.swiExt,
              PlOp.merge (PlOp.dictExt,
                PlOp.merge (PlOp.rationalExt,
                  PlOp.merge (PlOp.clpfdExt, PlOp.chrExt))))),
    lexer = PlLexer.swiConfig
  }

  fun syntaxErr (sp, kind, msg) =
    raise S.SyntaxError {span = sp, kind = kind, message = msg}

  type stream = {
    peek0 : unit -> T.located,
    peek1 : unit -> T.located,
    bump  : unit -> T.located
  }

  fun isTerminalTok tok =
    case tok of
      T.TokEnd => true
    | T.TokEof => true
    | _ => false

  fun makeLiveStream (cfg : PlLexer.config, initLex : PlLexer.state) =
    let
      val lexRef = ref initLex
      val bufRef : T.located list ref = ref []

      fun lastIsTerminal [] = false
        | lastIsTerminal [t] = isTerminalTok (#token t)
        | lastIsTerminal (_ :: xs) = lastIsTerminal xs

      fun fill k =
        if List.length (!bufRef) >= k then ()
        else if lastIsTerminal (!bufRef) then ()
        else
          let val (tok, nextLex) = PlLexer.nextToken (cfg, !lexRef) in
            lexRef := nextLex;
            bufRef := (!bufRef) @ [tok];
            fill k
          end

      fun eofTok () =
        case !bufRef of
          t :: _ => {token = T.TokEof, span = #span t}
        | [] => {token = T.TokEof, span = S.noSpan}

      fun peek0 () =
        (fill 1;
         case !bufRef of
           t :: _ => t
         | [] => eofTok ())

      fun peek1 () =
        (fill 2;
         case !bufRef of
           _ :: t1 :: _ => t1
         | [t0] => {token = T.TokEof, span = #span t0}
         | [] => eofTok ())

      fun bump () =
        (fill 1;
         case !bufRef of
           t :: rest => (bufRef := rest; t)
         | [] => eofTok ())
    in
      ({peek0 = peek0, peek1 = peek1, bump = bump}, lexRef)
    end

  fun makeListStream (toks : T.located list) : stream =
    let
      val remRef = ref toks
      val lastSpan = ref S.noSpan
      fun eofTok () = {token = T.TokEof, span = !lastSpan}
      fun peek0 () =
        case !remRef of
          t :: _ => (lastSpan := #span t; t)
        | [] => eofTok ()
      fun peek1 () =
        case !remRef of
          _ :: t1 :: _ => t1
        | [t0] => {token = T.TokEof, span = #span t0}
        | [] => eofTok ()
      fun bump () =
        case !remRef of
          t :: rest => (lastSpan := #span t; remRef := rest; t)
        | [] => eofTok ()
    in
      {peek0 = peek0, peek1 = peek1, bump = bump}
    end

  fun convertDoubleQuoted (cfg : PlLexer.config, s : string, sp : S.span) : A.term =
    case #doubleQuotes cfg of
      PlLexer.DQCodes =>
        A.mkList (List.map (fn cp => A.Int (IntInf.fromInt cp, sp)) (Utf8.explode s), sp)
    | PlLexer.DQChars =>
        A.mkList (List.map (fn cp => A.Atom (Utf8.encode cp, sp)) (Utf8.explode s), sp)
    | PlLexer.DQAtom => A.Atom (s, sp)
    | PlLexer.DQSwiString =>
        if #swiStrings cfg then A.String (s, sp)
        else syntaxErr (sp, "extension_disabled", "SWI strings extension is disabled")

  fun convertBackQuoted (cfg : PlLexer.config, s : string, sp : S.span) : A.term =
    case #backQuotes cfg of
      PlLexer.BQCodes =>
        A.mkList (List.map (fn cp => A.Int (IntInf.fromInt cp, sp)) (Utf8.explode s), sp)
    | PlLexer.BQChars =>
        A.mkList (List.map (fn cp => A.Atom (Utf8.encode cp, sp)) (Utf8.explode s), sp)
    | PlLexer.BQAtom => A.Atom (s, sp)
    | PlLexer.BQString =>
        if #swiStrings cfg then A.String (s, sp)
        else syntaxErr (sp, "extension_disabled", "SWI strings extension is disabled")

  fun isOperandTerminator tok =
    case tok of
      T.TokEnd => true
    | T.TokEof => true
    | T.TokClose => true
    | T.TokCloseList => true
    | T.TokCloseCurly => true
    | T.TokComma => true
    | T.TokBar => true
    | _ => false

  fun isCallArgEnd tok =
    case tok of
      T.TokComma => true
    | T.TokClose => true
    | _ => false

  fun isListItemEnd tok =
    case tok of
      T.TokComma => true
    | T.TokBar => true
    | T.TokCloseList => true
    | _ => false

  fun isListTailEnd tok =
    case tok of
      T.TokCloseList => true
    | _ => false

  fun isDictValEnd tok =
    case tok of
      T.TokComma => true
    | T.TokCloseCurly => true
    | _ => false

  fun showIntInf z =
    if IntInf.< (z, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ z)
    else IntInf.toString z

  fun parseOne ({ops, lexer} : state, strm : stream) : A.term =
    let
      val peek0 = #peek0 strm
      val peek1 = #peek1 strm
      val bump = #bump strm

      fun expect (pred, expectedDesc) =
        let val t = peek0 () in
          if pred (#token t) then bump ()
          else
            syntaxErr (#span t, "unexpected_token",
                       "expected " ^ expectedDesc ^ ", found " ^ T.describe (#token t))
        end

      fun lookupInfixOrPostfixTok tok =
        case tok of
          T.TokComma =>
            (case PlOp.lookupInfixOrPostfix (ops, ",") of
               SOME (p, f) => SOME (",", p, f)
             | NONE => SOME (",", 1000, PlOp.XFY))
        | T.TokBar =>
            (case PlOp.lookupInfixOrPostfix (ops, "|") of
               SOME (p, f) => SOME ("|", p, f)
             | NONE => NONE)
        | T.TokAtom (name, quoted) =>
            (case PlOp.lookupInfixOrPostfix (ops, name) of
               SOME (p, f) => SOME (name, p, f)
             | NONE =>
                 if #swiDicts lexer andalso not quoted andalso name = "." then
                   SOME ("$dict_dot", 100, PlOp.YFX)
                 else NONE)
        | _ => NONE

      (* ISO 6.3.3.1: arg = atom | term(999). *)
      fun parseArg isEnd =
        let
          val t0 = peek0 ()
          val t1 = peek1 ()
        in
          case #token t0 of
            T.TokAtom (name, _) =>
              if isEnd (#token t1) then (ignore (bump ()); A.Atom (name, #span t0))
              else #1 (parseExpr 999)
          | _ => #1 (parseExpr 999)
        end

      and parseCompoundArgs (functorName, startSpan) =
        let
          val _ = bump () (* TokOpenCT *)
          val tNext = peek0 ()
          val () =
            case #token tNext of
              T.TokClose =>
                syntaxErr (#span tNext, "empty_arg_list",
                           "compound term `" ^ functorName ^ "` requires at least one argument")
            | _ => ()
          fun loop acc =
            let
              val arg = parseArg isCallArgEnd
              val sep = peek0 ()
            in
              case #token sep of
                T.TokComma => (ignore (bump ()); loop (arg :: acc))
              | T.TokClose =>
                  let val closeTok = bump () in
                    (A.Compound (functorName, List.rev (arg :: acc),
                                 S.join (startSpan, #span closeTok)),
                     0)
                  end
              | _ =>
                  syntaxErr (#span sep, "unexpected_token",
                             "expected `,` or `)` in argument list, found " ^ T.describe (#token sep))
            end
        in
          loop []
        end

      and parseDict (tag, tagSpan) =
        let
          val _ = bump () (* TokOpenCurlyCT *)
          fun parseKey () =
            let val kTok = peek0 () in
              case #token kTok of
                T.TokAtom (k, _) => (ignore (bump ()); (k, #span kTok))
              | T.TokInt z => (ignore (bump ()); (showIntInf z, #span kTok))
              | _ =>
                  syntaxErr (#span kTok, "unexpected_token",
                             "expected atom or integer dict key, found " ^ T.describe (#token kTok))
            end
          fun parseKeyWithNeg () =
            let
              val k0 = peek0 ()
              val k1 = peek1 ()
            in
              case (#token k0, #token k1) of
                (T.TokAtom ("-", false), T.TokInt z) =>
                  (ignore (bump ());
                   let val zTok = bump () in
                     (showIntInf (IntInf.~ z), S.join (#span k0, #span zTok))
                   end)
              | _ => parseKey ()
            end
          fun hasKey (k, seen) = List.exists (fn s => s = k) seen
          fun loop (pairs, seen) =
            let
              val (k, kSpan) = parseKeyWithNeg ()
              val () =
                if hasKey (k, seen) then
                  syntaxErr (kSpan, "duplicate_key", "duplicate key `" ^ k ^ "` in dict literal")
                else ()
              val colonTok = peek0 ()
              val () =
                case #token colonTok of
                  T.TokAtom (":", false) => ignore (bump ())
                | _ =>
                    syntaxErr (#span colonTok, "unexpected_token",
                               "expected `:` after dict key `" ^ k ^ "`, found "
                               ^ T.describe (#token colonTok))
              val v = parseArg isDictValEnd
              val sep = peek0 ()
            in
              case #token sep of
                T.TokComma => (ignore (bump ()); loop ((k, v) :: pairs, k :: seen))
              | T.TokCloseCurly =>
                  let val closeTok = bump () in
                    (A.Dict (tag, List.rev ((k, v) :: pairs), S.join (tagSpan, #span closeTok)), 0)
                  end
              | _ =>
                  syntaxErr (#span sep, "unexpected_token",
                             "expected `,` or `}` in dict literal, found " ^ T.describe (#token sep))
            end
        in
          case #token (peek0 ()) of
            T.TokCloseCurly =>
              let val closeTok = bump () in
                (A.Dict (tag, [], S.join (tagSpan, #span closeTok)), 0)
              end
          | _ => loop ([], [])
        end

      and parsePrimary maxPrio =
        let
          val t0 = peek0 ()
          val sp0 = #span t0
        in
          case #token t0 of
            T.TokVar name =>
              let
                val _ = bump ()
                val base = if name = "_" then A.Anon sp0 else A.Var (name, sp0)
                val next = peek0 ()
              in
                case #token next of
                  T.TokOpenCurlyCT =>
                    if #swiDicts lexer then parseDict (base, sp0)
                    else (base, 0)
                | T.TokOpenCT =>
                    syntaxErr (#span next, "unexpected_token",
                               "variable `" ^ name ^ "` cannot be functor of compound term")
                | _ => (base, 0)
              end
          | T.TokInt z => (ignore (bump ()); (A.Int (z, sp0), 0))
          | T.TokFloat r => (ignore (bump ()); (A.Float (r, sp0), 0))
          | T.TokRat pq => (ignore (bump ()); (A.Rat (pq, sp0), 0))
          | T.TokString s => (ignore (bump ()); (A.String (s, sp0), 0))
          | T.TokDoubleQuoted s => (ignore (bump ()); (convertDoubleQuoted (lexer, s, sp0), 0))
          | T.TokBackQuoted s => (ignore (bump ()); (convertBackQuoted (lexer, s, sp0), 0))
          | T.TokOpen =>
              let
                val _ = bump ()
                val (inner, _) = parseExpr 1201
                val _ = expect (fn T.TokClose => true | _ => false, "`)`")
              in
                (inner, 0)
              end
          | T.TokOpenCT =>
              let
                val _ = bump ()
                val (inner, _) = parseExpr 1201
                val _ = expect (fn T.TokClose => true | _ => false, "`)`")
              in
                (inner, 0)
              end
          | T.TokOpenList =>
              let
                val _ = bump ()
              in
                case #token (peek0 ()) of
                  T.TokCloseList =>
                    let
                      val closeTok = bump ()
                      val emptySpan = S.join (sp0, #span closeTok)
                    in
                      case #token (peek0 ()) of
                        T.TokOpenCT => parseCompoundArgs ("[]", emptySpan)
                      | T.TokOpenCurlyCT =>
                          if #swiDicts lexer then parseDict (A.Atom ("[]", emptySpan), emptySpan)
                          else (A.Atom ("[]", emptySpan), 0)
                      | _ => (A.Atom ("[]", emptySpan), 0)
                    end
                | _ =>
                    let
                      fun loopElems acc =
                        let
                          val elem = parseArg isListItemEnd
                          val sep = peek0 ()
                        in
                          case #token sep of
                            T.TokComma => (ignore (bump ()); loopElems (elem :: acc))
                          | T.TokBar =>
                              let
                                val _ = bump ()
                                val tail = parseArg isListTailEnd
                                val closeTok = expect (fn T.TokCloseList => true | _ => false, "`]`")
                              in
                                (A.mkListTail (List.rev (elem :: acc), tail, S.join (sp0, #span closeTok)), 0)
                              end
                          | T.TokCloseList =>
                              let val closeTok = bump () in
                                (A.mkList (List.rev (elem :: acc), S.join (sp0, #span closeTok)), 0)
                              end
                          | _ =>
                              syntaxErr (#span sep, "unexpected_token",
                                         "expected `,`, `|`, or `]` in list, found " ^ T.describe (#token sep))
                        end
                    in
                      loopElems []
                    end
              end
          | T.TokOpenCurly => parseCurly (sp0)
          | T.TokOpenCurlyCT => parseCurly (sp0)
          | T.TokAtom (name, quoted) =>
              let
                val _ = bump ()
                val next = peek0 ()
              in
                case #token next of
                  T.TokOpenCT => parseCompoundArgs (name, sp0)
                | T.TokOpenCurlyCT =>
                    if #swiDicts lexer then parseDict (A.Atom (name, sp0), sp0)
                    else parseAtomAfter (name, quoted, sp0, maxPrio)
                | _ => parseAtomAfter (name, quoted, sp0, maxPrio)
              end
          | other =>
              syntaxErr (sp0, "unexpected_token", "expected term, found " ^ T.describe other)
        end

      and parseCurly sp0 =
        let
          val _ = bump () (* TokOpenCurly or TokOpenCurlyCT *)
        in
          case #token (peek0 ()) of
            T.TokCloseCurly =>
              let
                val closeTok = bump ()
                val emptySpan = S.join (sp0, #span closeTok)
              in
                case #token (peek0 ()) of
                  T.TokOpenCT => parseCompoundArgs ("{}", emptySpan)
                | _ => (A.Atom ("{}", emptySpan), 0)
              end
          | _ =>
              let
                val (inner, _) = parseExpr 1201
                val closeTok = expect (fn T.TokCloseCurly => true | _ => false, "`}`")
              in
                (A.Compound ("{}", [inner], S.join (sp0, #span closeTok)), 0)
              end
        end

      and parseAtomAfter (name, quoted, sp0, maxPrio) =
        let
          val next = peek0 ()
          fun negativeNumber () =
            if not quoted andalso name = "-" then
              case #token next of
                T.TokInt z =>
                  let val t1 = bump () in
                    SOME (A.Int (IntInf.~ z, S.join (sp0, #span t1)), 0)
                  end
              | T.TokFloat r =>
                  let val t1 = bump () in
                    SOME (A.Float (Real.~ r, S.join (sp0, #span t1)), 0)
                  end
              | T.TokRat (p, q) =>
                  let val t1 = bump () in
                    SOME (A.Rat ((IntInf.~ p, q), S.join (sp0, #span t1)), 0)
                  end
              | _ => NONE
            else NONE
        in
          case negativeNumber () of
            SOME res => res
          | NONE =>
              let
                val prefixRes =
                  if isOperandTerminator (#token next) then NONE
                  else
                    case PlOp.lookupPrefix (ops, name) of
                      SOME (p, fix) =>
                        if p <= maxPrio then
                          let
                            val rhsMax =
                              case fix of
                                PlOp.FX => p - 1
                              | PlOp.FY => p
                              | _ => p - 1
                            val (rhs, _) = parseExpr rhsMax
                          in
                            SOME (A.Compound (name, [rhs], S.join (sp0, A.spanOf rhs)), p)
                          end
                        else NONE
                    | NONE => NONE
              in
                case prefixRes of
                  SOME res => res
                | NONE =>
                    let
                      val prio = if PlOp.isOperator (ops, name) then 1201 else 0
                    in
                      if prio > maxPrio then
                        syntaxErr (sp0, "operator_clash",
                                   "operator `" ^ name ^ "` requires parentheses here")
                      else
                        (A.Atom (name, sp0), prio)
                    end
              end
        end

      and parseInfixLoop (lhs, lhsPrio, maxPrio) =
        let
          val t = peek0 ()
        in
          case lookupInfixOrPostfixTok (#token t) of
            NONE => (lhs, lhsPrio)
          | SOME (opName, opPrio, opFix) =>
              if opPrio > maxPrio then (lhs, lhsPrio)
              else
                let
                  val leftOk =
                    case opFix of
                      PlOp.YFX => lhsPrio <= opPrio
                    | PlOp.YF => lhsPrio <= opPrio
                    | _ => lhsPrio < opPrio
                in
                  if not leftOk then (lhs, lhsPrio)
                  else
                    let val opTok = bump () in
                      case opFix of
                        PlOp.XF =>
                          let val nextTerm = A.Compound (opName, [lhs], S.join (A.spanOf lhs, #span opTok)) in
                            parseInfixLoop (nextTerm, opPrio, maxPrio)
                          end
                      | PlOp.YF =>
                          let val nextTerm = A.Compound (opName, [lhs], S.join (A.spanOf lhs, #span opTok)) in
                            parseInfixLoop (nextTerm, opPrio, maxPrio)
                          end
                      | _ =>
                          let
                            val rhsMax =
                              case opFix of
                                PlOp.XFY => opPrio
                              | _ => opPrio - 1
                            val (rhs, _) = parseExpr rhsMax
                            val nextTerm = A.Compound (opName, [lhs, rhs], S.join (A.spanOf lhs, A.spanOf rhs))
                          in
                            parseInfixLoop (nextTerm, opPrio, maxPrio)
                          end
                    end
                end
        end

      and parseExpr maxPrio =
        let val (lhs, lhsPrio) = parsePrimary maxPrio in
          parseInfixLoop (lhs, lhsPrio, maxPrio)
        end

      val (term, _) = parseExpr 1201
      val endTok = peek0 ()
    in
      case #token endTok of
        T.TokEnd => (ignore (bump ()); term)
      | T.TokEof =>
          syntaxErr (#span endTok, "missing_full_stop", "unexpected end of input; expected full stop `.`")
      | other =>
          case lookupInfixOrPostfixTok other of
            SOME (opName, _, _) =>
              let val dispOp = if opName = "$dict_dot" then "." else opName in
                syntaxErr (#span endTok, "operator_clash",
                           "operator `" ^ dispOp ^ "` conflicts with preceding operator precedence")
              end
          | NONE =>
              syntaxErr (#span endTok, "unexpected_token",
                         "expected operator or full stop `.`, found " ^ T.describe other)
    end

  fun parseTermPrefix (st as {lexer, ...} : state, lexState : PlLexer.state) =
    let
      val (strm, lexRef) = makeLiveStream (lexer, lexState)
    in
      case #token (#peek0 strm ()) of
        T.TokEof => NONE
      | _ =>
          let val term = parseOne (st, strm) in
            SOME (term, !lexRef)
          end
    end

  fun parseTerm (st, file, src) =
    let
      val text = S.text {file = file, bytes = src}
      val lex0 = PlLexer.init text
    in
      case parseTermPrefix (st, lex0) of
        NONE =>
          syntaxErr ({file = file, start = 0, stop = 0, line = 1, column = 1},
                     "empty_input", "expected term, found end of input")
      | SOME (term, lex1) =>
          let val (afterTok, _) = PlLexer.nextToken (#lexer st, lex1) in
            case #token afterTok of
              T.TokEof => term
            | other =>
                syntaxErr (#span afterTok, "unexpected_token",
                           "unexpected trailing token after full stop: " ^ T.describe other)
          end
    end

  fun parseTermFromTokens (st, toks) =
    let
      val strm = makeListStream toks
    in
      case #token (#peek0 strm ()) of
        T.TokEof =>
          syntaxErr (#span (#peek0 strm ()), "empty_input", "expected term, found end of input")
      | _ =>
          let
            val term = parseOne (st, strm)
            val afterTok = #peek0 strm ()
          in
            case #token afterTok of
              T.TokEof => term
            | other =>
                syntaxErr (#span afterTok, "unexpected_token",
                           "unexpected trailing token after full stop: " ^ T.describe other)
          end
    end

  (* Live inline directive application for parseFile. *)
  fun extractAtomList term =
    case term of
      A.Atom (name, _) => SOME [name]
    | _ =>
        (case A.asList term of
           SOME (elems, NONE) =>
             let
               fun go ([], acc) = SOME (List.rev acc)
                 | go (A.Atom (n, _) :: xs, acc) = go (xs, n :: acc)
                 | go _ = NONE
             in
               go (elems, [])
             end
         | _ => NONE)

  fun withLexer (st : state, f : PlLexer.config -> PlLexer.config) : state =
    {ops = #ops st, lexer = f (#lexer st)}

  fun applyDirectiveGoal (st : state, goal : A.term, dirSpan : S.span) : state =
    case goal of
      A.Compound (",", [g1, g2], _) =>
        applyDirectiveGoal (applyDirectiveGoal (st, g1, dirSpan), g2, dirSpan)
    | A.Compound ("op", [prioTerm, fixTerm, nameTerm], sp) =>
        (case (prioTerm, fixTerm, extractAtomList nameTerm) of
           (A.Int (z, _), A.Atom (fixName, _), SOME names) =>
             if IntInf.< (z, IntInf.fromInt 0) orelse IntInf.> (z, IntInf.fromInt 1200) then
               syntaxErr (sp, "domain_error", "operator priority must be in 0..1200")
             else
               (case PlOp.fixityFromString fixName of
                  NONE =>
                    syntaxErr (sp, "domain_error", "invalid operator specifier `" ^ fixName ^ "`")
                | SOME fix =>
                    let
                      val prio = IntInf.toInt z
                      val ops' =
                        List.foldl
                          (fn (n, tbl) =>
                             PlOp.define (tbl, prio, fix, n)
                             handle PlOp.OpError {kind, message} => syntaxErr (sp, kind, message))
                          (#ops st)
                          names
                    in
                      {ops = ops', lexer = #lexer st}
                    end)
         | (A.Var _, _, _) => st
         | (_, A.Var _, _) => st
         | (_, _, NONE) =>
             (case nameTerm of A.Var _ => st | _ => syntaxErr (sp, "type_error", "invalid op/3 directive arguments"))
         | _ => syntaxErr (sp, "type_error", "invalid op/3 directive arguments"))
    | A.Compound ("char_conversion", [A.Atom (s1, _), A.Atom (s2, _)], sp) =>
        (case (Utf8.explode s1, Utf8.explode s2) of
           ([c1], [c2]) =>
             withLexer (st, fn l => {
               doubleQuotes = #doubleQuotes l,
               backQuotes = #backQuotes l,
               characterEscapes = #characterEscapes l,
               charConversion = #charConversion l,
               charConvTable = PlLexer.setCharConv (#charConvTable l, c1, c2),
               rationals = #rationals l,
               swiStrings = #swiStrings l,
               swiDicts = #swiDicts l,
               unicodeIdentifiers = #unicodeIdentifiers l
             })
         | _ => syntaxErr (sp, "type_error", "char_conversion/2 requires single-character atoms"))
    | A.Compound ("set_prolog_flag", [A.Atom (flagName, _), A.Atom (flagVal, _)], sp) =>
        (case flagName of
           "double_quotes" =>
             let
               val dq =
                 case flagVal of
                   "codes" => PlLexer.DQCodes
                 | "chars" => PlLexer.DQChars
                 | "atom" => PlLexer.DQAtom
                 | "string" =>
                     if #swiStrings (#lexer st) then PlLexer.DQSwiString
                     else syntaxErr (sp, "extension_disabled",
                                     "double_quotes=string requires SWI strings extension")
                 | _ => syntaxErr (sp, "domain_error", "invalid double_quotes flag value `" ^ flagVal ^ "`")
             in
               withLexer (st, fn l => {
                 doubleQuotes = dq,
                 backQuotes = #backQuotes l,
                 characterEscapes = #characterEscapes l,
                 charConversion = #charConversion l,
                 charConvTable = #charConvTable l,
                 rationals = #rationals l,
                 swiStrings = #swiStrings l,
                 swiDicts = #swiDicts l,
                 unicodeIdentifiers = #unicodeIdentifiers l
               })
             end
         | "back_quotes" =>
             let
               val bq =
                 case flagVal of
                   "codes" => PlLexer.BQCodes
                 | "chars" => PlLexer.BQChars
                 | "atom" => PlLexer.BQAtom
                 | "string" =>
                     if #swiStrings (#lexer st) then PlLexer.BQString
                     else syntaxErr (sp, "extension_disabled",
                                     "back_quotes=string requires SWI strings extension")
                 | _ => syntaxErr (sp, "domain_error", "invalid back_quotes flag value `" ^ flagVal ^ "`")
             in
               withLexer (st, fn l => {
                 doubleQuotes = #doubleQuotes l,
                 backQuotes = bq,
                 characterEscapes = #characterEscapes l,
                 charConversion = #charConversion l,
                 charConvTable = #charConvTable l,
                 rationals = #rationals l,
                 swiStrings = #swiStrings l,
                 swiDicts = #swiDicts l,
                 unicodeIdentifiers = #unicodeIdentifiers l
               })
             end
         | "character_escapes" =>
             let
               val ce =
                 case flagVal of
                   "true" => true
                 | "false" => false
                 | _ => syntaxErr (sp, "domain_error", "invalid character_escapes flag value `" ^ flagVal ^ "`")
             in
               withLexer (st, fn l => {
                 doubleQuotes = #doubleQuotes l,
                 backQuotes = #backQuotes l,
                 characterEscapes = ce,
                 charConversion = #charConversion l,
                 charConvTable = #charConvTable l,
                 rationals = #rationals l,
                 swiStrings = #swiStrings l,
                 swiDicts = #swiDicts l,
                 unicodeIdentifiers = #unicodeIdentifiers l
               })
             end
         | "char_conversion" =>
             let
               val cc =
                 case flagVal of
                   "on" => true
                 | "off" => false
                 | _ => syntaxErr (sp, "domain_error", "invalid char_conversion flag value `" ^ flagVal ^ "`")
             in
               withLexer (st, fn l => {
                 doubleQuotes = #doubleQuotes l,
                 backQuotes = #backQuotes l,
                 characterEscapes = #characterEscapes l,
                 charConversion = cc,
                 charConvTable = #charConvTable l,
                 rationals = #rationals l,
                 swiStrings = #swiStrings l,
                 swiDicts = #swiDicts l,
                 unicodeIdentifiers = #unicodeIdentifiers l
               })
             end
         | _ => st)
    | _ => st

  fun parseFile (st : state, file : string, src : string) : A.program_item list * state =
    let
      val text = S.text {file = file, bytes = src}
      fun loop (curSt, lexSt, acc) =
        case parseTermPrefix (curSt, lexSt) of
          NONE => (List.rev acc, curSt)
        | SOME (term, nextLex) =>
            (case term of
               A.Compound (":-", [goal], sp) =>
                 let val nextSt = applyDirectiveGoal (curSt, goal, sp) in
                   loop (nextSt, nextLex, A.Directive (goal, sp) :: acc)
                 end
             | _ => loop (curSt, nextLex, A.Clause (term, A.spanOf term) :: acc))
    in
      loop (st, PlLexer.init text, [])
    end
end
