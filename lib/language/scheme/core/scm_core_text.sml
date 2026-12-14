(* Deterministic S-expression text codec for ScmCore
   (docs/plans/language/scheme.md, M6).

   Provides lossless `show` and `parse` functions satisfying
   `show (parse (show p)) = show p` across all `ScmCore` forms, including
   cyclic `CGraph` literals, rationals, complex numbers, IEEE-754 special
   floats (`-0.0`, `+inf.0`, `-inf.0`, `+nan.0`), bytevectors, and spans.

   Area: Languages *)
signature SCM_CORE_TEXT =
sig
  (* Raised on malformed S-expression syntax with the 0-based byte offset and reason. *)
  exception ParseError of int * string

  (* `show prog` renders `prog` as a deterministic S-expression string. *)
  val show : ScmCore.program -> string

  (* `parse s` parses a `program` from `s`.

     Raises: `ParseError` on invalid syntax or trailing junk. *)
  val parse : string -> ScmCore.program

  (* `showExp e` renders a `core_exp` as an S-expression string. *)
  val showExp : ScmCore.core_exp -> string

  (* `parseExp s` parses a `core_exp` from `s`.

     Raises: `ParseError` on invalid syntax or trailing junk. *)
  val parseExp : string -> ScmCore.core_exp

  (* `showConst d` renders a `const_datum` as an S-expression string. *)
  val showConst : ScmCore.const_datum -> string

  (* `parseConst s` parses a `const_datum` from `s`.

     Raises: `ParseError` on invalid syntax or trailing junk. *)
  val parseConst : string -> ScmCore.const_datum
end

(* Implements: SCM_CORE_TEXT *)
structure ScmCoreText :> SCM_CORE_TEXT =
struct
  structure C = ScmCore

  exception ParseError of int * string

  (* ---- Deterministic S-expression formatter ---- *)

  fun hexDigit (n : int) : char =
    if n < 10 then Char.chr (48 + n) else Char.chr (87 + n)

  fun pushEscapedString (buf : CharBuf.t, s : string) : unit =
    let
      val n = String.size s
      fun loop i =
        if i >= n then ()
        else
          let
            val ch = String.sub (s, i)
            val code = Char.ord ch
          in
            case ch of
              #"\"" => CharBuf.pushString (buf, "\\\"")
            | #"\\" => CharBuf.pushString (buf, "\\\\")
            | #"\n" => CharBuf.pushString (buf, "\\n")
            | #"\r" => CharBuf.pushString (buf, "\\r")
            | #"\t" => CharBuf.pushString (buf, "\\t")
            | _ =>
                if code < 32 orelse code = 127 then (
                  CharBuf.pushString (buf, "\\x");
                  CharBuf.pushChar (buf, hexDigit (code div 16));
                  CharBuf.pushChar (buf, hexDigit (code mod 16));
                  CharBuf.pushChar (buf, #";")
                ) else
                  CharBuf.pushChar (buf, ch);
            loop (i + 1)
          end
    in
      CharBuf.pushChar (buf, #"\"");
      loop 0;
      CharBuf.pushChar (buf, #"\"")
    end

  fun pushIntInf (buf : CharBuf.t, z : IntInf.int) : unit =
    if z < 0 then (
      CharBuf.pushChar (buf, #"-");
      CharBuf.pushString (buf, IntInf.toString (IntInf.~ z))
    ) else
      CharBuf.pushString (buf, IntInf.toString z)

  fun pushInt (buf : CharBuf.t, n : int) : unit =
    if n < 0 then (
      CharBuf.pushChar (buf, #"-");
      CharBuf.pushString (buf, IntInf.toString (IntInf.~ (IntInf.fromInt n)))
    ) else
      CharBuf.pushString (buf, Int.toString n)

  fun pushReal (buf : CharBuf.t, r : real) : unit =
    if Real.isNan r then
      CharBuf.pushString (buf, "+nan.0")
    else if not (Real.isFinite r) then
      CharBuf.pushString (buf, if Real.signBit r then "-inf.0" else "+inf.0")
    else if Real.== (r, 0.0) then
      CharBuf.pushString (buf, if Real.signBit r then "-0.0" else "0.0")
    else
      let
        val txt = Real.fmt StringCvt.EXACT r
        val mapped = String.map (fn #"~" => #"-" | c => c) txt
      in
        CharBuf.pushString (buf, mapped)
      end

  fun pushSpan (buf : CharBuf.t, {file, line, col} : C.span) : unit =
    if file = "" andalso line = 0 andalso col = 0 then
      CharBuf.pushString (buf, "(span)")
    else (
      CharBuf.pushString (buf, "(span ");
      pushEscapedString (buf, file);
      CharBuf.pushChar (buf, #" ");
      pushInt (buf, line);
      CharBuf.pushChar (buf, #" ");
      pushInt (buf, col);
      CharBuf.pushChar (buf, #")")
    )

  fun pushLibRef (buf : CharBuf.t, {libPath, name} : C.lib_ref) : unit = (
    CharBuf.pushString (buf, "(lib (");
    let
      fun loop [] = ()
        | loop [x] = pushEscapedString (buf, x)
        | loop (x :: xs) = (pushEscapedString (buf, x); CharBuf.pushChar (buf, #" "); loop xs)
    in
      loop libPath
    end;
    CharBuf.pushString (buf, ") ");
    pushEscapedString (buf, name);
    CharBuf.pushChar (buf, #")")
  )

  fun pushArity (buf : CharBuf.t, ar : C.arity) : unit =
    case ar of
      C.Fixed n => (
        CharBuf.pushString (buf, "(fixed ");
        pushInt (buf, n);
        CharBuf.pushChar (buf, #")")
      )
    | C.AtLeast n => (
        CharBuf.pushString (buf, "(at-least ");
        pushInt (buf, n);
        CharBuf.pushChar (buf, #")")
      )

  fun pushGraphNode (buf : CharBuf.t, gn : C.graph_node) : unit =
    case gn of
      C.GAtom d => (
        CharBuf.pushString (buf, "(gatom ");
        pushConst (buf, d);
        CharBuf.pushChar (buf, #")")
      )
    | C.GPair (a, b) => (
        CharBuf.pushString (buf, "(gpair ");
        pushInt (buf, a);
        CharBuf.pushChar (buf, #" ");
        pushInt (buf, b);
        CharBuf.pushChar (buf, #")")
      )
    | C.GVec v => (
        CharBuf.pushString (buf, "(gvec");
        Vector.app (fn idx => (CharBuf.pushChar (buf, #" "); pushInt (buf, idx))) v;
        CharBuf.pushChar (buf, #")")
      )

  and pushConst (buf : CharBuf.t, d : C.const_datum) : unit =
    case d of
      C.CNull => CharBuf.pushString (buf, "null")
    | C.CBool true => CharBuf.pushString (buf, "#t")
    | C.CBool false => CharBuf.pushString (buf, "#f")
    | C.CVoid => CharBuf.pushString (buf, "(void)")
    | C.CEof => CharBuf.pushString (buf, "(eof)")
    | C.CChar c => (
        CharBuf.pushString (buf, "(char ");
        pushInt (buf, c);
        CharBuf.pushChar (buf, #")")
      )
    | C.CSym s => (
        CharBuf.pushString (buf, "(sym ");
        pushEscapedString (buf, s);
        CharBuf.pushChar (buf, #")")
      )
    | C.CStr s => (
        CharBuf.pushString (buf, "(str ");
        pushEscapedString (buf, s);
        CharBuf.pushChar (buf, #")")
      )
    | C.CBytes bv => (
        CharBuf.pushString (buf, "(bytes");
        Word8Vector.app (fn b => (CharBuf.pushChar (buf, #" "); pushInt (buf, Word8.toInt b))) bv;
        CharBuf.pushChar (buf, #")")
      )
    | C.CInt z => (
        CharBuf.pushString (buf, "(int ");
        pushIntInf (buf, z);
        CharBuf.pushChar (buf, #")")
      )
    | C.CRat (p, q) => (
        CharBuf.pushString (buf, "(rat ");
        pushIntInf (buf, p);
        CharBuf.pushChar (buf, #" ");
        pushIntInf (buf, q);
        CharBuf.pushChar (buf, #")")
      )
    | C.CFlo r => (
        CharBuf.pushString (buf, "(flo ");
        pushReal (buf, r);
        CharBuf.pushChar (buf, #")")
      )
    | C.CComp (re, im) => (
        CharBuf.pushString (buf, "(comp ");
        pushConst (buf, re);
        CharBuf.pushChar (buf, #" ");
        pushConst (buf, im);
        CharBuf.pushChar (buf, #")")
      )
    | C.CPair (a, b) => (
        CharBuf.pushString (buf, "(pair ");
        pushConst (buf, a);
        CharBuf.pushChar (buf, #" ");
        pushConst (buf, b);
        CharBuf.pushChar (buf, #")")
      )
    | C.CVec v => (
        CharBuf.pushString (buf, "(vec");
        Vector.app (fn x => (CharBuf.pushChar (buf, #" "); pushConst (buf, x))) v;
        CharBuf.pushChar (buf, #")")
      )
    | C.CGraph {root, nodes} => (
        CharBuf.pushString (buf, "(graph ");
        pushInt (buf, root);
        Vector.app (fn gn => (CharBuf.pushChar (buf, #" "); pushGraphNode (buf, gn))) nodes;
        CharBuf.pushChar (buf, #")")
      )

  fun pushList (buf : CharBuf.t, f : CharBuf.t * 'a -> unit, xs : 'a list) : unit = (
    CharBuf.pushChar (buf, #"(");
    let
      fun loop [] = ()
        | loop [x] = f (buf, x)
        | loop (x :: rest) = (f (buf, x); CharBuf.pushChar (buf, #" "); loop rest)
    in
      loop xs
    end;
    CharBuf.pushChar (buf, #")")
  )

  fun pushBinding (buf : CharBuf.t, (v, rhs) : int * C.core_exp) : unit = (
    CharBuf.pushChar (buf, #"(");
    pushInt (buf, v);
    CharBuf.pushChar (buf, #" ");
    pushExp (buf, rhs);
    CharBuf.pushChar (buf, #")")
  )

  and pushClause (buf : CharBuf.t, (ar, ps, body) : C.arity * int list * C.core_exp) : unit = (
    CharBuf.pushChar (buf, #"(");
    pushArity (buf, ar);
    CharBuf.pushChar (buf, #" ");
    pushList (buf, pushInt, ps);
    CharBuf.pushChar (buf, #" ");
    pushExp (buf, body);
    CharBuf.pushChar (buf, #")")
  )

  and pushExp (buf : CharBuf.t, e : C.core_exp) : unit =
    case e of
      C.Lit d => (
        CharBuf.pushString (buf, "(lit ");
        pushConst (buf, d);
        CharBuf.pushChar (buf, #")")
      )
    | C.Var v => (
        CharBuf.pushString (buf, "(var ");
        pushInt (buf, v);
        CharBuf.pushChar (buf, #")")
      )
    | C.Global (lib, slot) => (
        CharBuf.pushString (buf, "(global ");
        pushLibRef (buf, lib);
        CharBuf.pushChar (buf, #" ");
        pushInt (buf, slot);
        CharBuf.pushChar (buf, #")")
      )
    | C.SetVar (v, rhs) => (
        CharBuf.pushString (buf, "(set-var ");
        pushInt (buf, v);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, rhs);
        CharBuf.pushChar (buf, #")")
      )
    | C.SetGlobal (lib, slot, rhs) => (
        CharBuf.pushString (buf, "(set-global ");
        pushLibRef (buf, lib);
        CharBuf.pushChar (buf, #" ");
        pushInt (buf, slot);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, rhs);
        CharBuf.pushChar (buf, #")")
      )
    | C.Lam {id, name, clauses, span} => (
        CharBuf.pushString (buf, "(lam ");
        pushInt (buf, id);
        CharBuf.pushChar (buf, #" ");
        (case name of
           NONE => CharBuf.pushString (buf, "#f")
         | SOME nm => pushEscapedString (buf, nm));
        CharBuf.pushChar (buf, #" ");
        pushSpan (buf, span);
        CharBuf.pushChar (buf, #" ");
        pushList (buf, pushClause, clauses);
        CharBuf.pushChar (buf, #")")
      )
    | C.App (f, args, sp) => (
        CharBuf.pushString (buf, "(app ");
        pushSpan (buf, sp);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, f);
        CharBuf.pushChar (buf, #" ");
        pushList (buf, pushExp, args);
        CharBuf.pushChar (buf, #")")
      )
    | C.If (c, t, f) => (
        CharBuf.pushString (buf, "(if ");
        pushExp (buf, c);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, t);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, f);
        CharBuf.pushChar (buf, #")")
      )
    | C.Begin es => (
        CharBuf.pushString (buf, "(begin");
        List.app (fn x => (CharBuf.pushChar (buf, #" "); pushExp (buf, x))) es;
        CharBuf.pushChar (buf, #")")
      )
    | C.Let (bs, body) => (
        CharBuf.pushString (buf, "(let ");
        pushList (buf, pushBinding, bs);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, body);
        CharBuf.pushChar (buf, #")")
      )
    | C.LetrecStar (bs, body) => (
        CharBuf.pushString (buf, "(letrec* ");
        pushList (buf, pushBinding, bs);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, body);
        CharBuf.pushChar (buf, #")")
      )
    | C.PrimOp (nm, args, sp) => (
        CharBuf.pushString (buf, "(prim ");
        pushEscapedString (buf, nm);
        CharBuf.pushChar (buf, #" ");
        pushSpan (buf, sp);
        CharBuf.pushChar (buf, #" ");
        pushList (buf, pushExp, args);
        CharBuf.pushChar (buf, #")")
      )
    | C.CallCC (f, sp) => (
        CharBuf.pushString (buf, "(call/cc ");
        pushSpan (buf, sp);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, f);
        CharBuf.pushChar (buf, #")")
      )
    | C.Values es => (
        CharBuf.pushString (buf, "(values");
        List.app (fn x => (CharBuf.pushChar (buf, #" "); pushExp (buf, x))) es;
        CharBuf.pushChar (buf, #")")
      )
    | C.CallWithValues (p, c, sp) => (
        CharBuf.pushString (buf, "(call-with-values ");
        pushSpan (buf, sp);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, p);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, c);
        CharBuf.pushChar (buf, #")")
      )
    | C.DynamicWind (b, t, a, sp) => (
        CharBuf.pushString (buf, "(dynamic-wind ");
        pushSpan (buf, sp);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, b);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, t);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, a);
        CharBuf.pushChar (buf, #")")
      )
    | C.WithExnHandler (h, t, sp) => (
        CharBuf.pushString (buf, "(with-exception-handler ");
        pushSpan (buf, sp);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, h);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, t);
        CharBuf.pushChar (buf, #")")
      )
    | C.Raise (ex, sp) => (
        CharBuf.pushString (buf, "(raise ");
        pushSpan (buf, sp);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, ex);
        CharBuf.pushChar (buf, #")")
      )
    | C.RaiseContinuable (ex, sp) => (
        CharBuf.pushString (buf, "(raise-continuable ");
        pushSpan (buf, sp);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, ex);
        CharBuf.pushChar (buf, #")")
      )

  fun pushGlobal (buf : CharBuf.t, (lib, slot, name) : C.lib_ref * int * string) : unit = (
    CharBuf.pushChar (buf, #"(");
    pushLibRef (buf, lib);
    CharBuf.pushChar (buf, #" ");
    pushInt (buf, slot);
    CharBuf.pushChar (buf, #" ");
    pushEscapedString (buf, name);
    CharBuf.pushChar (buf, #")")
  )

  fun showConst (d : C.const_datum) : string =
    let val buf = CharBuf.new 64 in
      pushConst (buf, d);
      CharBuf.contents buf
    end

  fun showExp (e : C.core_exp) : string =
    let val buf = CharBuf.new 128 in
      pushExp (buf, e);
      CharBuf.contents buf
    end

  fun show ({globals, init} : C.program) : string =
    let val buf = CharBuf.new 256 in
      CharBuf.pushString (buf, "(program ");
      pushList (buf, pushGlobal, globals);
      CharBuf.pushChar (buf, #" ");
      pushExp (buf, init);
      CharBuf.pushChar (buf, #")");
      CharBuf.contents buf
    end

  (* ---- S-expression parser ---- *)

  datatype sexpr =
      SAtom of int * string
    | SStr of int * string
    | SList of int * sexpr list

  fun sexprPos (SAtom (p, _)) = p
    | sexprPos (SStr (p, _)) = p
    | sexprPos (SList (p, _)) = p

  fun parseSexprs (src : string) : sexpr list =
    let
      val len = String.size src

      fun skipWs (i : int) : int =
        if i >= len then i
        else
          let val c = String.sub (src, i) in
            if Char.isSpace c then skipWs (i + 1)
            else if c = #";" then skipComment (i + 1)
            else i
          end
      and skipComment (i : int) : int =
        if i >= len then i
        else if String.sub (src, i) = #"\n" then skipWs (i + 1)
        else skipComment (i + 1)

      fun hexVal (pos : int, c : char) : int =
        if c >= #"0" andalso c <= #"9" then Char.ord c - 48
        else if c >= #"a" andalso c <= #"f" then Char.ord c - 87
        else if c >= #"A" andalso c <= #"F" then Char.ord c - 55
        else raise ParseError (pos, "invalid hex escape digit")

      fun readString (startPos : int, i : int, buf : CharBuf.t) : sexpr * int =
        if i >= len then raise ParseError (startPos, "unterminated string literal")
        else
          let val c = String.sub (src, i) in
            if c = #"\"" then (SStr (startPos, CharBuf.contents buf), i + 1)
            else if c = #"\\" then
              if i + 1 >= len then raise ParseError (i, "unterminated string escape")
              else
                let val e = String.sub (src, i + 1) in
                  case e of
                    #"\"" => (CharBuf.pushChar (buf, #"\""); readString (startPos, i + 2, buf))
                  | #"\\" => (CharBuf.pushChar (buf, #"\\"); readString (startPos, i + 2, buf))
                  | #"n" => (CharBuf.pushChar (buf, #"\n"); readString (startPos, i + 2, buf))
                  | #"r" => (CharBuf.pushChar (buf, #"\r"); readString (startPos, i + 2, buf))
                  | #"t" => (CharBuf.pushChar (buf, #"\t"); readString (startPos, i + 2, buf))
                  | #"x" =>
                      let
                        fun readHex (j : int, acc : int, digits : int) : int * int =
                          if j >= len then raise ParseError (i, "unterminated \\x escape")
                          else
                            let val hc = String.sub (src, j) in
                              if hc = #";" then
                                if digits = 0 then raise ParseError (i, "empty \\x escape")
                                else (acc, j + 1)
                              else if acc > 255 then raise ParseError (j, "\\x escape out of byte range")
                              else readHex (j + 1, acc * 16 + hexVal (j, hc), digits + 1)
                            end
                        val (b, nextIdx) = readHex (i + 2, 0, 0)
                      in
                        if b > 255 then raise ParseError (i, "\\x escape exceeds byte 255")
                        else (CharBuf.pushChar (buf, Char.chr b); readString (startPos, nextIdx, buf))
                      end
                  | _ => raise ParseError (i, "unknown string escape")
                end
            else (CharBuf.pushChar (buf, c); readString (startPos, i + 1, buf))
          end

      fun isAtomStop (c : char) : bool =
        Char.isSpace c orelse c = #"(" orelse c = #")" orelse c = #"\"" orelse c = #";"

      fun readAtom (startPos : int, i : int) : sexpr * int =
        if i >= len orelse isAtomStop (String.sub (src, i)) then
          (SAtom (startPos, String.substring (src, startPos, i - startPos)), i)
        else
          readAtom (startPos, i + 1)

      fun readOne (i0 : int) : sexpr * int =
        let val i = skipWs i0 in
          if i >= len then raise ParseError (i, "unexpected end of input")
          else
            let val c = String.sub (src, i) in
              if c = #"(" then readList (i, i + 1, [])
              else if c = #")" then raise ParseError (i, "unexpected closing parenthesis")
              else if c = #"\"" then readString (i, i + 1, CharBuf.new 16)
              else readAtom (i, i + 1)
            end
        end

      and readList (openPos : int, i0 : int, acc : sexpr list) : sexpr * int =
        let val i = skipWs i0 in
          if i >= len then raise ParseError (openPos, "unterminated list")
          else if String.sub (src, i) = #")" then (SList (openPos, List.rev acc), i + 1)
          else
            let val (elem, nextIdx) = readOne i in
              readList (openPos, nextIdx, elem :: acc)
            end
        end

      fun readAll (i0 : int, acc : sexpr list) : sexpr list =
        let val i = skipWs i0 in
          if i >= len then List.rev acc
          else
            let val (s, nextIdx) = readOne i in
              readAll (nextIdx, s :: acc)
            end
        end
    in
      readAll (0, [])
    end

  fun parseIntInfAtom (pos : int, s : string) : IntInf.int =
    let
      val s' =
        if String.size s > 0 andalso String.sub (s, 0) = #"-" then
          "~" ^ String.substring (s, 1, String.size s - 1)
        else s
    in
      case IntInf.fromString s' of
        SOME z =>
          (* Ensure entire string was consumed and valid integer digits *)
          let
            val checkStr =
              if String.size s > 0 andalso String.sub (s, 0) = #"-" then
                String.substring (s, 1, String.size s - 1)
              else s
          in
            if String.size checkStr > 0 andalso CharVector.all Char.isDigit checkStr then z
            else raise ParseError (pos, "invalid integer literal: " ^ s)
          end
      | NONE => raise ParseError (pos, "invalid integer literal: " ^ s)
    end

  fun expectIntInf (SAtom (p, s)) = parseIntInfAtom (p, s)
    | expectIntInf sx = raise ParseError (sexprPos sx, "expected integer")

  fun expectInt (sx : sexpr) : int =
    let val z = expectIntInf sx in
      IntInf.toInt z handle Overflow => raise ParseError (sexprPos sx, "integer out of range")
    end

  fun expectStr (SStr (_, s)) = s
    | expectStr sx = raise ParseError (sexprPos sx, "expected string literal")

  fun expectList (SList (_, xs)) = xs
    | expectList sx = raise ParseError (sexprPos sx, "expected list")

  fun parseReal (pos : int, s : string) : real =
    case s of
      "+inf.0" => Real.posInf
    | "-inf.0" => Real.negInf
    | "+nan.0" => Real.posInf - Real.posInf
    | "-0.0" => ~0.0
    | "0.0" => 0.0
    | _ =>
        let
          val s' = String.map (fn #"-" => #"~" | c => c) s
        in
          case Real.fromString s' of
            SOME r => r
          | NONE => raise ParseError (pos, "invalid flonum literal: " ^ s)
        end

  fun decodeSpan (sx : sexpr) : C.span =
    case sx of
      SList (_, [SAtom (_, "span")]) => C.noSpan
    | SList (_, [SAtom (_, "span"), fSx, lSx, cSx]) =>
        {file = expectStr fSx, line = expectInt lSx, col = expectInt cSx}
    | _ => raise ParseError (sexprPos sx, "invalid span")

  fun decodeLibRef (sx : sexpr) : C.lib_ref =
    case sx of
      SList (_, [SAtom (_, "lib"), pathSx, nameSx]) =>
        {libPath = List.map expectStr (expectList pathSx), name = expectStr nameSx}
    | _ => raise ParseError (sexprPos sx, "invalid lib_ref")

  fun decodeArity (sx : sexpr) : C.arity =
    case sx of
      SList (_, [SAtom (_, "fixed"), nSx]) => C.Fixed (expectInt nSx)
    | SList (_, [SAtom (_, "at-least"), nSx]) => C.AtLeast (expectInt nSx)
    | _ => raise ParseError (sexprPos sx, "invalid arity")

  fun decodeGraphNode (sx : sexpr) : C.graph_node =
    case sx of
      SList (_, [SAtom (_, "gatom"), dSx]) => C.GAtom (decodeConst dSx)
    | SList (_, [SAtom (_, "gpair"), aSx, bSx]) => C.GPair (expectInt aSx, expectInt bSx)
    | SList (_, SAtom (_, "gvec") :: xs) => C.GVec (Vector.fromList (List.map expectInt xs))
    | _ => raise ParseError (sexprPos sx, "invalid graph node")

  and decodeConst (sx : sexpr) : C.const_datum =
    case sx of
      SAtom (_, "null") => C.CNull
    | SAtom (_, "#t") => C.CBool true
    | SAtom (_, "#f") => C.CBool false
    | SList (_, [SAtom (_, "void")]) => C.CVoid
    | SList (_, [SAtom (_, "eof")]) => C.CEof
    | SList (_, [SAtom (_, "char"), cSx]) => C.CChar (expectInt cSx)
    | SList (_, [SAtom (_, "sym"), sSx]) => C.CSym (expectStr sSx)
    | SList (_, [SAtom (_, "str"), sSx]) => C.CStr (expectStr sSx)
    | SList (_, SAtom (_, "bytes") :: xs) =>
        let
          fun toW8 x =
            let val n = expectInt x in
              if n < 0 orelse n > 255 then
                raise ParseError (sexprPos x, "byte out of range 0..255")
              else Word8.fromInt n
            end
        in
          C.CBytes (Word8Vector.fromList (List.map toW8 xs))
        end
    | SList (_, [SAtom (_, "int"), zSx]) => C.CInt (expectIntInf zSx)
    | SList (_, [SAtom (_, "rat"), pSx, qSx]) => C.CRat (expectIntInf pSx, expectIntInf qSx)
    | SList (_, [SAtom (_, "flo"), SAtom (p, rStr)]) => C.CFlo (parseReal (p, rStr))
    | SList (_, [SAtom (_, "comp"), reSx, imSx]) => C.CComp (decodeConst reSx, decodeConst imSx)
    | SList (_, [SAtom (_, "pair"), aSx, bSx]) => C.CPair (decodeConst aSx, decodeConst bSx)
    | SList (_, SAtom (_, "vec") :: xs) => C.CVec (Vector.fromList (List.map decodeConst xs))
    | SList (_, SAtom (_, "graph") :: rSx :: nodesSx) =>
        C.CGraph {root = expectInt rSx, nodes = Vector.fromList (List.map decodeGraphNode nodesSx)}
    | _ => raise ParseError (sexprPos sx, "invalid const_datum")

  fun decodeBinding (sx : sexpr) : int * C.core_exp =
    case sx of
      SList (_, [vSx, rhsSx]) => (expectInt vSx, decodeExp rhsSx)
    | _ => raise ParseError (sexprPos sx, "invalid let binding")

  and decodeClause (sx : sexpr) : C.arity * int list * C.core_exp =
    case sx of
      SList (_, [arSx, psSx, bodySx]) =>
        (decodeArity arSx, List.map expectInt (expectList psSx), decodeExp bodySx)
    | _ => raise ParseError (sexprPos sx, "invalid lam clause")

  and decodeExp (sx : sexpr) : C.core_exp =
    case sx of
      SList (_, [SAtom (_, "lit"), dSx]) => C.Lit (decodeConst dSx)
    | SList (_, [SAtom (_, "var"), vSx]) => C.Var (expectInt vSx)
    | SList (_, [SAtom (_, "global"), lSx, sSx]) =>
        C.Global (decodeLibRef lSx, expectInt sSx)
    | SList (_, [SAtom (_, "set-var"), vSx, rhsSx]) =>
        C.SetVar (expectInt vSx, decodeExp rhsSx)
    | SList (_, [SAtom (_, "set-global"), lSx, sSx, rhsSx]) =>
        C.SetGlobal (decodeLibRef lSx, expectInt sSx, decodeExp rhsSx)
    | SList (_, [SAtom (_, "lam"), idSx, nmSx, spSx, clsSx]) =>
        let
          val name =
            case nmSx of
              SAtom (_, "#f") => NONE
            | SStr (_, s) => SOME s
            | _ => raise ParseError (sexprPos nmSx, "invalid lam name")
        in
          C.Lam {
            id = expectInt idSx,
            name = name,
            clauses = List.map decodeClause (expectList clsSx),
            span = decodeSpan spSx
          }
        end
    | SList (_, [SAtom (_, "app"), spSx, fSx, argsSx]) =>
        C.App (decodeExp fSx, List.map decodeExp (expectList argsSx), decodeSpan spSx)
    | SList (_, [SAtom (_, "if"), cSx, tSx, eSx]) =>
        C.If (decodeExp cSx, decodeExp tSx, decodeExp eSx)
    | SList (_, SAtom (_, "begin") :: es) =>
        C.Begin (List.map decodeExp es)
    | SList (_, [SAtom (_, "let"), bsSx, bodySx]) =>
        C.Let (List.map decodeBinding (expectList bsSx), decodeExp bodySx)
    | SList (_, [SAtom (_, "letrec*"), bsSx, bodySx]) =>
        C.LetrecStar (List.map decodeBinding (expectList bsSx), decodeExp bodySx)
    | SList (_, [SAtom (_, "prim"), nmSx, spSx, argsSx]) =>
        C.PrimOp (expectStr nmSx, List.map decodeExp (expectList argsSx), decodeSpan spSx)
    | SList (_, [SAtom (_, "call/cc"), spSx, fSx]) =>
        C.CallCC (decodeExp fSx, decodeSpan spSx)
    | SList (_, SAtom (_, "values") :: es) =>
        C.Values (List.map decodeExp es)
    | SList (_, [SAtom (_, "call-with-values"), spSx, pSx, cSx]) =>
        C.CallWithValues (decodeExp pSx, decodeExp cSx, decodeSpan spSx)
    | SList (_, [SAtom (_, "dynamic-wind"), spSx, bSx, tSx, aSx]) =>
        C.DynamicWind (decodeExp bSx, decodeExp tSx, decodeExp aSx, decodeSpan spSx)
    | SList (_, [SAtom (_, "with-exception-handler"), spSx, hSx, tSx]) =>
        C.WithExnHandler (decodeExp hSx, decodeExp tSx, decodeSpan spSx)
    | SList (_, [SAtom (_, "raise"), spSx, exSx]) =>
        C.Raise (decodeExp exSx, decodeSpan spSx)
    | SList (_, [SAtom (_, "raise-continuable"), spSx, exSx]) =>
        C.RaiseContinuable (decodeExp exSx, decodeSpan spSx)
    | _ => raise ParseError (sexprPos sx, "invalid core_exp")

  fun decodeGlobal (sx : sexpr) : C.lib_ref * int * string =
    case sx of
      SList (_, [lSx, sSx, nSx]) => (decodeLibRef lSx, expectInt sSx, expectStr nSx)
    | _ => raise ParseError (sexprPos sx, "invalid global declaration")

  fun decodeProgram (sx : sexpr) : C.program =
    case sx of
      SList (_, [SAtom (_, "program"), gsSx, initSx]) =>
        {globals = List.map decodeGlobal (expectList gsSx), init = decodeExp initSx}
    | _ => raise ParseError (sexprPos sx, "expected (program ...)")

  fun parseSingle (s : string) : sexpr =
    case parseSexprs s of
      [sx] => sx
    | [] => raise ParseError (0, "empty input")
    | _ :: second :: _ => raise ParseError (sexprPos second, "trailing tokens after top-level form")

  fun parse (s : string) : C.program = decodeProgram (parseSingle s)
  fun parseExp (s : string) : C.core_exp = decodeExp (parseSingle s)
  fun parseConst (s : string) : C.const_datum = decodeConst (parseSingle s)
end
