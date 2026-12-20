(* Implements: HS_LEXER *)
structure HsLexer :> HS_LEXER =
struct
  structure T = HsToken
  structure C = HsChar

  type options = {language : HsLanguage.t}
  val defaults : options = {language = HsLanguage.ofEdition HsLanguage.Haskell98}

  val asciiNames =
    [("NUL", 0), ("SOH", 1), ("STX", 2), ("ETX", 3), ("EOT", 4), ("ENQ", 5), ("ACK", 6),
     ("BEL", 7), ("BS", 8), ("HT", 9), ("LF", 10), ("VT", 11), ("FF", 12), ("CR", 13),
     ("SO", 14), ("SI", 15), ("DLE", 16), ("DC1", 17), ("DC2", 18), ("DC3", 19), ("DC4", 20),
     ("NAK", 21), ("SYN", 22), ("ETB", 23), ("CAN", 24), ("EM", 25), ("SUB", 26), ("ESC", 27),
     ("FS", 28), ("GS", 29), ("RS", 30), ("US", 31), ("SP", 32), ("DEL", 127)]

  fun allDashes s = size s >= 2 andalso CharVector.all (fn c => c = #"-") s

  val identAscii = Vector.tabulate (128, HsChar.isIdent)
  val symAscii = Vector.tabulate (128, HsChar.isSymbol)

  fun hexCode c = "U+" ^ StringCvt.padLeft #"0" 4 (Int.fmt StringCvt.HEX c)

  (* A character of a multiline string as read (MultilineStrings): a code
     point as written, a newline for each line end, or an escape read
     (`NONE` for `\&` and a gap) with the characters it is written in. *)
  datatype piece = Raw of int | Esc of int option * int

  (* The code points of a multiline string from its pieces, by GHC's steps
     after its gaps (`GHC/Parser/String.hs`, lexMultilineString): in each
     line the tabs to spaces to the next multiple of 8; from each line
     after the first, the white space common to those of them not blank;
     a blank line after the first emptied; a newline first and one last
     dropped; then the escapes, which are no white space to the steps
     before. *)
  fun multiline (ps : piece list) : int list =
    let
      fun isSpace (Raw c) = c = 32 orelse (c >= 9 andalso c <= 13)
        | isSpace (Esc _) = false
      fun split ([], line, acc) = List.rev (List.rev line :: acc)
        | split (Raw 10 :: r, line, acc) = split (r, [], List.rev line :: acc)
        | split (p :: r, line, acc) = split (r, p :: line, acc)
      fun tabs (_, [], acc) = List.rev acc
        | tabs (col, Raw 9 :: r, acc) =
            let val fill = 8 - col mod 8
            in tabs (col + fill, r, List.tabulate (fill, fn _ => Raw 32) @ acc) end
        | tabs (col, (p as Esc (_, w)) :: r, acc) = tabs (col + w, r, p :: acc)
        | tabs (col, p :: r, acc) = tabs (col + 1, r, p :: acc)
      val lines = List.map (fn l => tabs (0, l, [])) (split (ps, [], []))
      fun leading (n, p :: r) = if isSpace p then leading (n + 1, r) else n
        | leading (n, []) = n
      fun blank l = List.all isSpace l
      fun common (l, m) =
        if blank l then m
        else case m of NONE => SOME (leading (0, l)) | SOME k => SOME (Int.min (k, leading (0, l)))
      fun drop (0, l) = l
        | drop (_, []) = []
        | drop (k, _ :: r) = drop (k - 1, r)
      val trimmed =
        case lines of
          first :: rest =>
            let val k = getOpt (List.foldl common NONE rest, 0)
            in first :: List.map (fn l => let val l' = drop (k, l) in if blank l' then [] else l' end) rest end
        | [] => []
      val noFirst = case trimmed of [] :: (r as _ :: _) => r | ls => ls
      val noLast = case List.rev noFirst of [] :: (r as _ :: _) => List.rev r | _ => noFirst
      fun resolve (Raw c, acc) = c :: acc
        | resolve (Esc (SOME v, _), acc) = v :: acc
        | resolve (Esc (NONE, _), acc) = acc
      fun join ([], acc) = List.rev acc
        | join ([l], acc) = List.rev (List.foldl resolve acc l)
        | join (l :: r, acc) = join (r, 10 :: List.foldl resolve acc l)
    in
      join (noLast, [])
    end

  fun tokens ({language} : options, file, src) : T.item vector =
    let
      val hierarchical = HsLanguage.has (language, HsLanguage.HierarchicalModules)
      (* `foreign` is reserved where the language has the FFI (Haskell
         2010's 2.4 and 8.3), a variable in Haskell 98 (R62) *)
      val foreign = HsLanguage.has (language, HsLanguage.ForeignFunctionInterface)
      (* a prefix `!` is a bang where the language has BangPatterns, which
         a file's first `!` asks, so that a file without one asks nothing
         (hs/syntax/budget) *)
      val bangs = ref (NONE : bool option)
      fun bangPatterns () =
        case !bangs of
          SOME b => b
        | NONE => let val b = HsLanguage.has (language, HsLanguage.BangPatterns) in bangs := SOME b; b end
      (* GHC's lexical extensions (the haskell2010 roadmap's M19) *)
      val binary = HsLanguage.has (language, HsLanguage.BinaryLiterals)
      val hexFloat = HsLanguage.has (language, HsLanguage.HexFloatLiterals)
      val underscores = HsLanguage.has (language, HsLanguage.NumericUnderscores)
      val lexicalNeg = HsLanguage.has (language, HsLanguage.LexicalNegation)
      val negLiterals = lexicalNeg orelse HsLanguage.has (language, HsLanguage.NegativeLiterals)
      val multilines = HsLanguage.has (language, HsLanguage.MultilineStrings)
      val unicodeSyntax = HsLanguage.has (language, HsLanguage.UnicodeSyntax)
      (* UnicodeSyntax's `forall`, a keyword only where ExplicitForAll is
         (the haskell2010 roadmap's D36) *)
      val explicitForAll = HsLanguage.has (language, HsLanguage.ExplicitForAll)
      val n = size src
      val i = ref 0
      val line = ref 1
      val col = ref 1
      val bol = ref true
      val pre : T.trivium list ref = ref []
      val out : T.item list ref = ref []

      fun byte k = if k < n then Char.ord (String.sub (src, k)) else ~1

      fun failAt (a, b, msg) = raise HsSource.Error ({file = file, start = a, stop = b}, msg)
      fun fail msg = failAt (!i, Int.min (n, !i + 1), msg)

      (* The code point at byte k and its width; a byte that begins no
         sequence of UTF-8 is its own code point. *)
      fun decode k =
        let val b = byte k
        in
          if b < 128 then (b, 1)
          else case Utf8.decode (src, k) of SOME cw => cw | NONE => (b, 1)
        end
      fun cpAt k = if k >= n then ~1 else let val b = byte k in if b < 128 then b else #1 (decode k) end

      fun newline () = (line := !line + 1; col := 1; bol := true)

      (* past one character, keeping the line and the column (9.3) *)
      fun step () =
        let val c = byte (!i) in
          if c = 10 orelse c = 12 then (i := !i + 1; newline ())
          else if c = 13 then (i := !i + 1; if byte (!i) = 10 then i := !i + 1 else (); newline ())
          else if c = 9 then (i := !i + 1; col := ((!col - 1) div 8 + 1) * 8 + 1)
          else if c < 128 then (i := !i + 1; col := !col + 1)
          else (i := !i + #2 (decode (!i)); col := !col + 1)
        end

      fun trivium (kind, a) = pre := {kind = kind, start = a, stop = !i} :: !pre

      fun emit (t, a, sl, sc, b) =
        (out := {token = t, start = a, stop = !i, line = sl, column = sc, first = b,
                 trivia = case !pre of [] => [] | (l as [_]) => l | l => List.rev l} :: !out;
         pre := [];
         bol := false)

      (* A run of the characters whose class `pred` accepts, `ascii` the
         same for a byte below 128. *)
      fun scanWhile (ascii : bool vector, pred) =
        let
          val a = !i
          fun loop (j, chars) =
            if j >= n then (j, chars)
            else
              let val b = Char.ord (String.sub (src, j))
              in
                if b < 128 then (if Vector.sub (ascii, b) then loop (j + 1, chars + 1) else (j, chars))
                else
                  let val (cp, w) = decode j
                  in if pred cp then loop (j + w, chars + 1) else (j, chars) end
              end
          val (j, chars) = loop (a, 0)
        in
          i := j; col := !col + chars; String.substring (src, a, j - a)
        end

      fun scanIdent () = scanWhile (identAscii, C.isIdent)
      fun scanSym () = scanWhile (symAscii, C.isSymbol)

      fun isWhite c = c = 32 orelse (c >= 9 andalso c <= 13) orelse (c >= 128 andalso C.classify (cpAt (!i)) = C.White)

      fun whitespace () =
        let
          val a = !i
          (* spaces at once, the rest a character at a time *)
          fun spaces j = if j < n andalso String.sub (src, j) = #" " then spaces (j + 1) else j
          fun loop () =
            let
              val j = spaces (!i)
              val () = (col := !col + (j - !i); i := j)
              val c = byte j
            in
              if c >= 0 andalso isWhite c then (step (); loop ()) else ()
            end
        in loop (); trivium (T.Whitespace, a) end

      fun nestedComment () =
        let
          val a = !i
          val kind = if byte (a + 2) = 35 then T.Pragma else T.BlockComment
          fun loop depth =
            if depth = 0 then ()
            else
              let val c = byte (!i) in
                if c < 0 then failAt (a, a + 2, "unterminated nested comment: no `-}` closes this `{-`")
                else if c = 123 andalso byte (!i + 1) = 45 then (i := !i + 2; col := !col + 2; loop (depth + 1))
                else if c = 45 andalso byte (!i + 1) = 125 then (i := !i + 2; col := !col + 2; loop (depth - 1))
                else (step (); loop depth)
              end
          (* GHC's SPECIALISE instance pragma (M26), read where the module
             has ExplicitForAll only as far as GHC's refusal of a nested
             `forall` or context in its type, which T18455 tests; a comment
             else, as every other SPECIALISE pragma *)
          fun specialiseInstance () =
            let
              val stop = !i - 3
              fun isWord c = (c >= 65 andalso c <= 90) orelse (c >= 97 andalso c <= 122) orelse (c >= 48 andalso c <= 57)
                             orelse c = 95 orelse c = 39
              fun isSym c = c > 32 andalso c < 127 andalso CharVector.exists (fn d => ord d = c) "!#$%&*+./<=>?@\\^|-~:"
              fun run (p, k) = if k < stop andalso p (byte k) then run (p, k + 1) else k
              fun words (k, acc) =
                if k >= stop then List.rev acc
                else
                  let
                    val c = byte k
                    val j = if isWord c then run (isWord, k) else if isSym c then run (isSym, k) else k + 1
                  in
                    if c = 32 orelse (c >= 9 andalso c <= 13) then words (k + 1, acc)
                    else words (j, (k, String.substring (src, k, j - k)) :: acc)
                  end
              (* past a `forall` heading the type, and then a context *)
              fun pastForall ((_, "forall") :: r) =
                    let fun dot ((_, ".") :: r) = r | dot (_ :: r) = dot r | dot [] = [] in dot r end
                | pastForall r = r
              fun pastContext r =
                let
                  fun go ([], _) = r
                    | go ((_, "=>") :: r', 0) = r'
                    | go ((_, "(") :: r', d) = go (r', d + 1)
                    | go ((_, ")") :: r', d) = go (r', d - 1)
                    | go (_ :: r', d) = go (r', d)
                in go (r, 0) end
            in
              case words (a + 3, []) of
                (_, w) :: (_, "instance") :: rest =>
                  if w <> "SPECIALISE" andalso w <> "SPECIALIZE" then ()
                  else
                    (case List.find (fn (_, x) => x = "forall" orelse x = "=>") (pastContext (pastForall rest)) of
                       SOME (k, x) =>
                         failAt (k, k + size x, "a SPECIALISE instance pragma's type with a nested `forall` or context, "
                                                ^ "which GHC refuses")
                     | NONE => ())
              | _ => ()
            end
          (* a pragma of overlap: its one word, between white space; a
             SPECIALISE instance pragma read first *)
          fun overlap () =
            let
              val () = if explicitForAll then specialiseInstance () else ()
              fun white k = k < !i andalso (byte k = 32 orelse byte k = 9 orelse byte k = 10 orelse byte k = 13)
              fun skip k = if white k then skip (k + 1) else k
              fun upper k = if k < !i andalso byte k >= 65 andalso byte k <= 90 then upper (k + 1) else k
              val w0 = skip (a + 3)
              val w1 = upper w0
              val word = String.substring (src, w0, w1 - w0)
            in
              if skip w1 <> !i - 3 then T.Pragma
              else
                case word of
                  "OVERLAPPING" => T.OverlappingPragma
                | "OVERLAPPABLE" => T.OverlappablePragma
                | "OVERLAPS" => T.OverlapsPragma
                | "INCOHERENT" => T.IncoherentPragma
                | _ => T.Pragma
            end
        in
          i := !i + 2; col := !col + 2; loop 1; trivium (if kind = T.Pragma then overlap () else kind, a)
        end

      (* from its dashes, which are read, to the end of the line *)
      fun lineComment a =
        let
          fun loop () =
            let val c = byte (!i)
            in if c < 0 orelse c = 10 orelse c = 13 orelse c = 12 then () else (step (); loop ()) end
        in loop (); trivium (T.LineComment, a) end

      fun digitsWhile pred =
        let
          val a = !i
          fun loop () = if pred (byte (!i)) then (i := !i + 1; col := !col + 1; loop ()) else ()
        in loop (); String.substring (src, a, !i - a) end

      fun adv k = (i := !i + k; col := !col + k)

      fun isDec c = c >= 48 andalso c <= 57
      fun isOct c = c >= 48 andalso c <= 55
      fun isBin c = c = 48 orelse c = 49
      fun isHex c = isDec c orelse (c >= 65 andalso c <= 70) orelse (c >= 97 andalso c <= 102)
      fun hexVal c = if c <= 57 then c - 48 else if c <= 70 then c - 55 else c - 87

      (* the digits' value, past NumericUnderscores' underscores *)
      fun value (base, s) =
        CharVector.foldl
          (fn (c, acc) =>
             if c = #"_" then acc
             else IntInf.+ (IntInf.* (acc, IntInf.fromInt base), IntInf.fromInt (hexVal (Char.ord c))))
          (IntInf.fromInt 0) s

      (* past the underscores at k, where NumericUnderscores allows them:
         GHC's spacer (`Lexer.x`'s @numspc) *)
      fun spacer k = if underscores andalso byte k = 95 then spacer (k + 1) else k

      (* A run of digits of `pred` from the current byte, which is one;
         with NumericUnderscores, underscores between two of them. *)
      fun digitsU pred =
        let
          val a = !i
          fun loop () =
            if pred (byte (!i)) then (adv 1; loop ())
            else
              let val k = spacer (!i)
              in if k > !i andalso pred (byte k) then (adv (k - !i); loop ()) else () end
        in
          loop (); String.substring (src, a, !i - a)
        end

      (* an exponent at k, past a spacer: `e`, or HexFloatLiterals' `p`
         where `hex`, a sign and a digit *)
      fun exponentAt (k0, hex) =
        let
          val k = spacer k0
          val e = byte k
        in
          (if hex then e = 112 orelse e = 80 else e = 101 orelse e = 69) andalso
          (let val s = byte (k + 1)
           in isDec s orelse ((s = 43 orelse s = 45) andalso isDec (byte (k + 2))) end)
        end

      fun takeExponent hex =
        exponentAt (!i, hex) andalso
        (adv (spacer (!i) - !i + 1);
         if isDec (byte (!i)) then () else adv 1;
         ignore (digitsU isDec);
         true)

      (* A numeric literal from its first digit, the current byte: `a` is
         where it begins, at its `-` where it is a negative literal
         (NegativeLiterals, LexicalNegation), its value then negative and
         its text with the sign. *)
      fun number (a, sl, sc, b) =
        let
          val negative = a < !i
          val d = !i
          val c1 = byte (d + 1)
          fun text () = String.substring (src, a, !i - a)
          fun integer v = emit (T.INTEGER (if negative then IntInf.~ v else v, text ()), a, sl, sc, b)
          fun float () = emit (T.FLOAT (text ()), a, sl, sc, b)
          (* the first digit of `pred` after the `0x`, `0o` or `0b`, past a
             spacer *)
          fun radix pred = let val k = spacer (d + 2) in if pred (byte k) then k else ~1 end
          val zero = byte d = 48
          val hexAt = if zero andalso (c1 = 120 orelse c1 = 88) then radix isHex else ~1
          val octAt = if zero andalso (c1 = 111 orelse c1 = 79) then radix isOct else ~1
          val binAt = if binary andalso zero andalso (c1 = 98 orelse c1 = 66) then radix isBin else ~1
        in
          if hexAt >= 0 then
            (adv (hexAt - d);
             let val ds = digitsU isHex
             in
               if hexFloat andalso byte (!i) = 46 andalso isHex (byte (!i + 1)) then
                 (adv 1; ignore (digitsU isHex); ignore (takeExponent true); float ())
               else if hexFloat andalso takeExponent true then float ()
               else integer (value (16, ds))
             end)
          else if octAt >= 0 then (adv (octAt - d); integer (value (8, digitsU isOct)))
          else if binAt >= 0 then (adv (binAt - d); integer (value (2, digitsU isBin)))
          else
            let val ds = digitsU isDec
            in
              if byte (!i) = 46 andalso isDec (byte (!i + 1)) then
                (adv 1; ignore (digitsU isDec); ignore (takeExponent false); float ())
              else if takeExponent false then float ()
              else integer (value (10, ds))
            end
        end

      (* After the backslash of an escape of the literal `what`; NONE is
         `\&`. *)
      fun escape what =
        let
          val a = !i - 1
          val c = byte (!i)
          fun take v = (step (); SOME v)
          fun bad msg = failAt (a, Int.min (n, !i + 1), msg ^ " in " ^ what)
          fun numeric (base, pred) =
            let val v = value (base, digitsWhile pred)
            in
              if IntInf.> (v, IntInf.fromInt 1114111) then
                failAt (a, !i, "a numeric escape above 0x10FFFF in " ^ what)
              else SOME (IntInf.toInt v)
            end
        in
          case c of
            97 => take 7 | 98 => take 8 | 102 => take 12 | 110 => take 10
          | 114 => take 13 | 116 => take 9 | 118 => take 11
          | 92 => take 92 | 34 => take 34 | 39 => take 39
          | 38 => (step (); NONE)
          | 94 =>
              let val d = byte (!i + 1) in
                if (d >= 64 andalso d <= 95) then (step (); step (); SOME (d - 64))
                else bad "a control escape `\\^` not followed by `@`, `A` to `Z`, `[`, `\\`, `]`, `^` or `_`"
              end
          | 111 => if isOct (byte (!i + 1)) then (step (); numeric (8, isOct)) else bad "an octal escape with no digit"
          | 120 => if isHex (byte (!i + 1)) then (step (); numeric (16, isHex)) else bad "a hexadecimal escape with no digit"
          | _ =>
              if isDec c then numeric (10, isDec)
              else
                let
                  (* the longest name, so that \SOH is not \SO then H *)
                  fun matches (name, _) =
                    let
                      val l = size name
                      fun go k = k >= l orelse (byte (!i + k) = Char.ord (String.sub (name, k)) andalso go (k + 1))
                    in go 0 end
                  val best =
                    List.foldl
                      (fn (h, NONE) => if matches h then SOME h else NONE
                        | (h, SOME g) => if matches h andalso size (#1 h) > size (#1 g) then SOME h else SOME g)
                      NONE asciiNames
                in
                  case best of
                    SOME (name, v) => (i := !i + size name; col := !col + size name; SOME v)
                  | NONE => bad "an escape that is none of the Report's"
                end
        end

      (* the white space of a string gap of the literal at `a`, to its `\` *)
      fun gap a =
        let val e = byte (!i) in
          if e >= 0 andalso isWhite e then (step (); gap a)
          else if e = 92 then step ()
          else failAt (a, Int.min (n, !i + 1), "a string gap that does not end in `\\`")
        end

      fun stringLit () =
        let
          val (a, sl, sc, b) = (!i, !line, !col, !bol)
          val acc = ref []
          fun loop () =
            let val c = byte (!i) in
              if c < 0 orelse c = 10 orelse c = 13 then
                failAt (a, a + 1, "unterminated string literal: no `\"` closes it on its line")
              else if c = 34 then step ()
              else if c = 92 then
                (step ();
                 let val d = byte (!i) in
                   if d >= 0 andalso isWhite d then (gap a; loop ())
                   else
                     (case escape "a string literal" of
                        SOME v => acc := v :: !acc
                      | NONE => ();
                      loop ())
                 end)
              else if c < 32 orelse c = 127 then
                failAt (!i, !i + 1, "a control character in a string literal: write it as an escape")
              else (acc := cpAt (!i) :: !acc; step (); loop ())
            end
        in
          step ();
          loop ();
          emit (T.STRING (List.rev (!acc), String.substring (src, a, !i - a)), a, sl, sc, b)
        end

      (* MultilineStrings' literal, from its `"""` to the next: GHC's
         (`GHC/Parser/Lexer/String.x`): a quote or two inside, a tab only in
         a line's indentation, and the text made by `multiline` *)
      fun multilineString () =
        let
          val (a, sl, sc, b) = (!i, !line, !col, !bol)
          val acc : piece list ref = ref []
          fun push p = acc := p :: !acc
          fun loop leading =
            let val c = byte (!i) in
              if c < 0 then failAt (a, a + 3, "unterminated multiline string literal: no `\"\"\"` closes it")
              else if c = 34 then
                if byte (!i + 1) = 34 andalso byte (!i + 2) = 34 then adv 3
                else (push (Raw 34); adv 1; loop false)
              else if c = 92 then
                let val e = !i in
                  step ();
                  if byte (!i) >= 0 andalso isWhite (byte (!i)) then (gap a; push (Esc (NONE, 2)); loop leading)
                  else let val v = escape "a multiline string literal" in push (Esc (v, !i - e)); loop false end
                end
              else if c = 10 orelse c = 13 orelse c = 12 then (push (Raw 10); step (); loop true)
              else if c = 9 then
                if leading then (push (Raw 9); step (); loop true)
                else
                  failAt (!i, !i + 1, "a tab in a multiline string literal after its line's indentation: write it as `\\t`")
              else if c < 32 orelse c = 127 then
                failAt (!i, !i + 1, "a control character in a multiline string literal: write it as an escape")
              else (push (Raw (cpAt (!i))); step (); loop (leading andalso c = 32))
            end
        in
          adv 3;
          loop false;
          emit (T.STRING (multiline (List.rev (!acc)), String.substring (src, a, !i - a)), a, sl, sc, b)
        end

      fun charLit () =
        let
          val (a, sl, sc, b) = (!i, !line, !col, !bol)
          val () = step ()
          val c = byte (!i)
          val v =
            if c = 92 then
              (step ();
               case escape "a character literal" of
                 SOME v => v
               | NONE => failAt (a, !i, "`\\&` in a character literal, which holds one character"))
            else if c < 0 orelse c < 32 orelse c = 127 then
              failAt (a, Int.min (n, !i + 1), "a character literal with a control character or none")
            else if c = 39 then failAt (a, !i + 1, "an empty character literal")
            else let val v = cpAt (!i) in step (); v end
        in
          if byte (!i) = 39 then step ()
          else failAt (a, Int.min (n, !i + 1), "unterminated character literal: no `'` closes it");
          emit (T.CHAR (v, String.substring (src, a, !i - a)), a, sl, sc, b)
        end

      (* Whether the character before k closes a token, as GHC has it for
         a `-` (`Lexer.x`'s precededByClosingToken; its proposal 229): an
         identifier's, a closing quote, bracket or parenthesis, or a `}`
         that ends no comment. *)
      fun closingBefore k =
        k > 0 andalso
        (let val c = byte (k - 1) in
           if c < 128 then
             c = 41 orelse c = 93 orelse c = 34 orelse Vector.sub (identAscii, c) orelse
             (c = 125 andalso not (k >= 2 andalso byte (k - 2) = 45))
           else
             let fun back j = if j > 0 andalso byte j >= 128 andalso byte j < 192 then back (j - 1) else j
             in C.isIdent (#1 (decode (back (k - 1)))) end
         end)

      (* Whether the character at k opens a token, as GHC has it
         (followedByOpeningToken): an identifier's, an opening quote,
         bracket or parenthesis, or a `{` that begins no comment. *)
      fun openingAt k =
        let val c = byte k in
          if c < 0 then false
          else if c < 128 then
            c = 40 orelse c = 91 orelse c = 34 orelse Vector.sub (identAscii, c) orelse
            (c = 123 andalso byte (k + 1) <> 45)
          else C.isIdent (cpAt k)
        end

      (* UnicodeSyntax's reserved symbols, GHC's (`Lexer.x`'s
         reservedSymsFM), each a lexeme alone; the star is the parser's. The forall symbol is
         `forall`'s token where ExplicitForAll is on, as GHC has one token
         for both; where it is off, a refusal anywhere: GHC 9.4.7 refuses
         it in a type ("Illegal symbol") and reads it in an expression as
         the variable `forall`, which GHC 9.14.1 refuses. *)
      fun unicodeSym (s, a, sl, sc, b) =
        let
          val (cp, w) = decode a
          fun refused what = failAt (a, !i, "`" ^ s ^ "`, which UnicodeSyntax reads as " ^ what)
        in
          if w <> size s then emit (T.VARSYM s, a, sl, sc, b)
          else
            case cp of
              0x2237 => emit (T.DCOLON, a, sl, sc, b)
            | 0x21D2 => emit (T.DARROW, a, sl, sc, b)
            | 0x2192 => emit (T.RARROW, a, sl, sc, b)
            | 0x2190 => emit (T.LARROW, a, sl, sc, b)
            | 0x2200 =>
                if explicitForAll then emit (T.VARID "forall", a, sl, sc, b)
                else
                  refused ("`forall`, a keyword only where ExplicitForAll is on\n" ^
                           HsLanguage.hint (language, HsLanguage.One "ExplicitForAll"))
            | 0x22B8 => refused "the linear arrow, LinearTypes', which rhc does not support"
            | _ => emit (T.VARSYM s, a, sl, sc, b)
        end

      fun symbol () =
        let
          val (a, sl, sc, b) = (!i, !line, !col, !bol)
        in
          (* a negative literal: `-` and a digit after no closing token *)
          if negLiterals andalso byte a = 45 andalso isDec (byte (a + 1)) andalso not (closingBefore a) then
            (adv 1; number (a, sl, sc, b))
          else
            let val s = scanSym ()
            in
              if allDashes s then lineComment a
              else
                case T.reservedOp s of
                  SOME t => emit (t, a, sl, sc, b)
                | NONE =>
                    if lexicalNeg andalso s = "-" then
                      emit (if not (closingBefore a) andalso openingAt (!i) then T.PREFIXMINUS else T.VARSYM s,
                            a, sl, sc, b)
                    else if s = "!" andalso bangPatterns () andalso not (closingBefore a) andalso openingAt (!i) then
                      emit (T.BANG, a, sl, sc, b)
                    else if unicodeSyntax andalso Char.ord (String.sub (s, 0)) >= 128 then unicodeSym (s, a, sl, sc, b)
                    else emit (if String.sub (s, 0) = #":" then T.CONSYM s else T.VARSYM s, a, sl, sc, b)
            end
        end

      fun large () =
        let
          val (a, sl, sc, b) = (!i, !line, !col, !bol)
          fun con (prefix, name) = if prefix = "" then T.CONID name else T.QCONID (prefix, name)
          (* A conid has been read, prefix its qualifier so far. *)
          fun qualified (prefix, name) =
            let
              val modname = if prefix = "" then name else prefix ^ "." ^ name
              val (si, sc') = (!i, !col)
              fun restore () = (i := si; col := sc'; emit (con (prefix, name), a, sl, sc, b))
            in
              if byte (!i) <> 46 then emit (con (prefix, name), a, sl, sc, b)
              else
                let val next = cpAt (!i + 1)
                in
                  case C.classify next of
                    C.Large =>
                      (i := !i + 1; col := !col + 1;
                       let val name2 = scanIdent ()
                       in
                         if hierarchical then qualified (modname, name2)
                         else emit (T.QCONID (modname, name2), a, sl, sc, b)
                       end)
                  | C.Small =>
                      (i := !i + 1; col := !col + 1;
                       let val v = scanIdent ()
                       in
                         case T.reservedId v of
                           (* `M.do` is one lexeme, a `do` of the module `M`'s
                              operations, where the language has QualifiedDo,
                              asked here, where it is written, and not of every
                              file; Haskell 2010 reads it as `M`, `.` and `do`
                              (2.4, a reserved identifier is never qualified) *)
                           SOME (T.DO NONE) =>
                             if HsLanguage.has (language, HsLanguage.QualifiedDo) then
                               emit (T.DO (SOME modname), a, sl, sc, b)
                             else restore ()
                         | SOME _ => restore ()
                         | NONE =>
                             (* a reserved identifier is never qualified: `foreign` where it is one *)
                             if foreign andalso v = "foreign" then restore ()
                             else emit (T.QVARID (modname, v), a, sl, sc, b)
                       end)
                  | _ =>
                      if C.isSymbol next then
                        (i := !i + 1; col := !col + 1;
                         let
                           val (j, c) = (!i, !col)
                           val s = scanSym ()
                           (* the longest lexeme: the longest run of the symbols that
                              is an operator, neither reserved nor dashes, so that
                              `F.--` is `F.-` then `-`, and `F.->` is `F.-` then `>` *)
                           fun boundary k = k = 0 orelse k = size s orelse
                                            let val x = Char.ord (String.sub (s, k)) in x < 128 orelse x >= 192 end
                           fun chars p = CharVector.foldl (fn (ch, n) => if Char.ord ch < 128 orelse Char.ord ch >= 192 then n + 1 else n) 0 p
                           fun operator p = not (allDashes p) andalso not (isSome (T.reservedOp p))
                           fun longest k =
                             if k = 0 then NONE
                             else if boundary k andalso operator (String.substring (s, 0, k)) then SOME (String.substring (s, 0, k))
                             else longest (k - 1)
                         in
                           case longest (size s) of
                             NONE => restore ()
                           | SOME p =>
                               (i := j + size p; col := c + chars p;
                                if String.sub (p, 0) = #":" then emit (T.QCONSYM (modname, p), a, sl, sc, b)
                                else emit (T.QVARSYM (modname, p), a, sl, sc, b))
                         end)
                      else restore ()
                end
            end
        in
          qualified ("", scanIdent ())
        end

      fun small () =
        let
          val (a, sl, sc, b) = (!i, !line, !col, !bol)
          val s = scanIdent ()
        in
          case T.reservedId s of
            SOME t => emit (t, a, sl, sc, b)
          | NONE => if foreign andalso s = "foreign" then emit (T.FOREIGN, a, sl, sc, b) else emit (T.VARID s, a, sl, sc, b)
        end

      fun single t =
        let val (a, sl, sc, b) = (!i, !line, !col, !bol)
        in i := !i + 1; col := !col + 1; emit (t, a, sl, sc, b) end

      fun loop () =
        if !i >= n then ()
        else
          let val c = byte (!i) in
            (if c = 32 orelse (c >= 9 andalso c <= 13) then whitespace ()
             else
               case c of
                 40 => single T.LPAREN | 41 => single T.RPAREN | 44 => single T.COMMA
               | 59 => single T.SEMI | 91 => single T.LBRACKET | 93 => single T.RBRACKET
               | 96 => single T.BACKQUOTE | 125 => single T.RBRACE
               | 123 => if byte (!i + 1) = 45 then nestedComment () else single T.LBRACE
               | 34 =>
                   if multilines andalso byte (!i + 1) = 34 andalso byte (!i + 2) = 34 then multilineString ()
                   else stringLit ()
               | 39 => charLit ()
               | 58 => symbol ()
               | _ =>
                 let val cp = cpAt (!i) in
                   case C.classify cp of
                     C.Small => small ()
                   | C.Large => large ()
                   | C.Digit =>
                       if c < 128 then number (!i, !line, !col, !bol)
                       else fail ("a digit above ASCII, " ^ hexCode cp ^ ", in a number: the Report's are ASCII (R6)")
                   | C.Symbol => symbol ()
                   | C.White => whitespace ()
                   | _ =>
                       if cp >= 128 then
                         failAt (!i, !i + #2 (decode (!i)),
                                 "the character " ^ hexCode cp ^ " outside a comment or a literal: its general category, " ^
                                 CodePoint.abbreviation (CodePoint.category cp) ^ ", is of none of the Report's classes")
                       else fail ("the character " ^ hexCode cp ^ " outside a comment or a literal")
                 end);
            loop ()
          end
    in
      if n >= 3 andalso String.substring (src, 0, 3) = "\239\187\191" then
        (i := 3; trivium (T.ByteOrderMark, 0))
      else ();
      (* a first line `#!`, trivia where the module's language allows it *)
      if HsLanguage.has (language, HsLanguage.ShebangLine) andalso byte (!i) = 35 andalso byte (!i + 1) = 33
      then lineComment (!i)
      else ();
      loop ();
      out := {token = T.EOF, start = n, stop = n, line = !line, column = 0, first = false,
              trivia = List.rev (!pre)} :: !out;
      Vector.fromList (List.rev (!out))
    end
end
