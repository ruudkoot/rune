(* Implements: SCM_CORE_TEXT *)
structure ScmCoreText :> SCM_CORE_TEXT =
struct
  structure C = ScmCore

  exception ParseError of int * string

  (* ---- Deterministic S-expression formatter ---- *)

  val pushEscapedString = Sexpr.pushEscapedString
  val pushIntInf = Sexpr.pushIntInf
  val pushInt = Sexpr.pushInt
  val pushReal = Sexpr.pushReal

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
      CharBuf.toString buf
    end

  fun showExp (e : C.core_exp) : string =
    let val buf = CharBuf.new 128 in
      pushExp (buf, e);
      CharBuf.toString buf
    end

  fun show ({globals, init} : C.program) : string =
    let val buf = CharBuf.new 256 in
      CharBuf.pushString (buf, "(program ");
      pushList (buf, pushGlobal, globals);
      CharBuf.pushChar (buf, #" ");
      pushExp (buf, init);
      CharBuf.pushChar (buf, #")");
      CharBuf.toString buf
    end

  (* ---- S-expression parser ---- *)

  datatype sexpr = datatype Sexpr.t

  val coreCfg : Sexpr.config = {
    lineComment = SOME #";",
    blockComment = NONE,
    allowBrackets = false,
    maxDepth = 65536,
    maxNodes = 50000000,
    maxStringBytes = 67108864
  }

  fun spanPos sp =
    IntInf.toInt (#byteOffset (#startPos sp)) handle Overflow => 0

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

  fun expectIntInf (Atom s) = parseIntInfAtom (0, s)
    | expectIntInf _ = raise ParseError (0, "expected integer")

  fun expectInt (sx : sexpr) : int =
    let val z = expectIntInf sx in
      IntInf.toInt z handle Overflow => raise ParseError (0, "integer out of range")
    end

  fun expectStr (Str s) = s
    | expectStr _ = raise ParseError (0, "expected string literal")

  fun expectList (List xs) = xs
    | expectList _ = raise ParseError (0, "expected list")

  fun parseReal (pos : int, s : string) : real =
    case Sexpr.decodeReal s of
      SOME r => r
    | NONE => raise ParseError (pos, "invalid flonum literal: " ^ s)

  fun decodeSpan (sx : sexpr) : C.span =
    case sx of
      List [Atom "span"] => C.noSpan
    | List [Atom "span", fSx, lSx, cSx] =>
        {file = expectStr fSx, line = expectInt lSx, col = expectInt cSx}
    | _ => raise ParseError (0, "invalid span")

  fun decodeLibRef (sx : sexpr) : C.lib_ref =
    case sx of
      List [Atom "lib", pathSx, nameSx] =>
        {libPath = List.map expectStr (expectList pathSx), name = expectStr nameSx}
    | _ => raise ParseError (0, "invalid lib_ref")

  fun decodeArity (sx : sexpr) : C.arity =
    case sx of
      List [Atom "fixed", nSx] => C.Fixed (expectInt nSx)
    | List [Atom "at-least", nSx] => C.AtLeast (expectInt nSx)
    | _ => raise ParseError (0, "invalid arity")

  fun decodeGraphNode (sx : sexpr) : C.graph_node =
    case sx of
      List [Atom "gatom", dSx] => C.GAtom (decodeConst dSx)
    | List [Atom "gpair", aSx, bSx] => C.GPair (expectInt aSx, expectInt bSx)
    | List (Atom "gvec" :: xs) => C.GVec (Vector.fromList (List.map expectInt xs))
    | _ => raise ParseError (0, "invalid graph node")

  and decodeConst (sx : sexpr) : C.const_datum =
    case sx of
      Atom "null" => C.CNull
    | Atom "#t" => C.CBool true
    | Atom "#f" => C.CBool false
    | List [Atom "void"] => C.CVoid
    | List [Atom "eof"] => C.CEof
    | List [Atom "char", cSx] => C.CChar (expectInt cSx)
    | List [Atom "sym", sSx] => C.CSym (expectStr sSx)
    | List [Atom "str", sSx] => C.CStr (expectStr sSx)
    | List (Atom "bytes" :: xs) =>
        let
          fun toW8 x =
            let val n = expectInt x in
              if n < 0 orelse n > 255 then
                raise ParseError (0, "byte out of range 0..255")
              else Word8.fromInt n
            end
        in
          C.CBytes (Word8Vector.fromList (List.map toW8 xs))
        end
    | List [Atom "int", zSx] => C.CInt (expectIntInf zSx)
    | List [Atom "rat", pSx, qSx] => C.CRat (expectIntInf pSx, expectIntInf qSx)
    | List [Atom "flo", Atom rStr] => C.CFlo (parseReal (0, rStr))
    | List [Atom "comp", reSx, imSx] => C.CComp (decodeConst reSx, decodeConst imSx)
    | List [Atom "pair", aSx, bSx] => C.CPair (decodeConst aSx, decodeConst bSx)
    | List (Atom "vec" :: xs) => C.CVec (Vector.fromList (List.map decodeConst xs))
    | List (Atom "graph" :: rSx :: nodesSx) =>
        C.CGraph {root = expectInt rSx, nodes = Vector.fromList (List.map decodeGraphNode nodesSx)}
    | _ => raise ParseError (0, "invalid const_datum")

  fun decodeBinding (sx : sexpr) : int * C.core_exp =
    case sx of
      List [vSx, rhsSx] => (expectInt vSx, decodeExp rhsSx)
    | _ => raise ParseError (0, "invalid let binding")

  and decodeClause (sx : sexpr) : C.arity * int list * C.core_exp =
    case sx of
      List [arSx, psSx, bodySx] =>
        (decodeArity arSx, List.map expectInt (expectList psSx), decodeExp bodySx)
    | _ => raise ParseError (0, "invalid lam clause")

  and decodeExp (sx : sexpr) : C.core_exp =
    case sx of
      List [Atom "lit", dSx] => C.Lit (decodeConst dSx)
    | List [Atom "var", vSx] => C.Var (expectInt vSx)
    | List [Atom "global", lSx, sSx] =>
        C.Global (decodeLibRef lSx, expectInt sSx)
    | List [Atom "set-var", vSx, rhsSx] =>
        C.SetVar (expectInt vSx, decodeExp rhsSx)
    | List [Atom "set-global", lSx, sSx, rhsSx] =>
        C.SetGlobal (decodeLibRef lSx, expectInt sSx, decodeExp rhsSx)
    | List [Atom "lam", idSx, nmSx, spSx, clsSx] =>
        let
          val name =
            case nmSx of
              Atom "#f" => NONE
            | Str s => SOME s
            | _ => raise ParseError (0, "invalid lam name")
        in
          C.Lam {
            id = expectInt idSx,
            name = name,
            clauses = List.map decodeClause (expectList clsSx),
            span = decodeSpan spSx
          }
        end
    | List [Atom "app", spSx, fSx, argsSx] =>
        C.App (decodeExp fSx, List.map decodeExp (expectList argsSx), decodeSpan spSx)
    | List [Atom "if", cSx, tSx, eSx] =>
        C.If (decodeExp cSx, decodeExp tSx, decodeExp eSx)
    | List (Atom "begin" :: es) =>
        C.Begin (List.map decodeExp es)
    | List [Atom "let", bsSx, bodySx] =>
        C.Let (List.map decodeBinding (expectList bsSx), decodeExp bodySx)
    | List [Atom "letrec*", bsSx, bodySx] =>
        C.LetrecStar (List.map decodeBinding (expectList bsSx), decodeExp bodySx)
    | List [Atom "prim", nmSx, spSx, argsSx] =>
        C.PrimOp (expectStr nmSx, List.map decodeExp (expectList argsSx), decodeSpan spSx)
    | List [Atom "call/cc", spSx, fSx] =>
        C.CallCC (decodeExp fSx, decodeSpan spSx)
    | List (Atom "values" :: es) =>
        C.Values (List.map decodeExp es)
    | List [Atom "call-with-values", spSx, pSx, cSx] =>
        C.CallWithValues (decodeExp pSx, decodeExp cSx, decodeSpan spSx)
    | List [Atom "dynamic-wind", spSx, bSx, tSx, aSx] =>
        C.DynamicWind (decodeExp bSx, decodeExp tSx, decodeExp aSx, decodeSpan spSx)
    | List [Atom "with-exception-handler", spSx, hSx, tSx] =>
        C.WithExnHandler (decodeExp hSx, decodeExp tSx, decodeSpan spSx)
    | List [Atom "raise", spSx, exSx] =>
        C.Raise (decodeExp exSx, decodeSpan spSx)
    | List [Atom "raise-continuable", spSx, exSx] =>
        C.RaiseContinuable (decodeExp exSx, decodeSpan spSx)
    | _ => raise ParseError (0, "invalid core_exp")

  fun decodeGlobal (sx : sexpr) : C.lib_ref * int * string =
    case sx of
      List [lSx, sSx, nSx] => (decodeLibRef lSx, expectInt sSx, expectStr nSx)
    | _ => raise ParseError (0, "invalid global declaration")

  fun decodeProgram (sx : sexpr) : C.program =
    case sx of
      List [Atom "program", gsSx, initSx] =>
        {globals = List.map decodeGlobal (expectList gsSx), init = decodeExp initSx}
    | _ => raise ParseError (0, "expected (program ...)")

  fun parseSingle (s : string) : sexpr =
    Sexpr.parseWith coreCfg s
    handle Sexpr.ParseError (sp, msg) => raise ParseError (spanPos sp, msg)

  fun parse (s : string) : C.program = decodeProgram (parseSingle s)
  fun parseExp (s : string) : C.core_exp = decodeExp (parseSingle s)
  fun parseConst (s : string) : C.const_datum = decodeConst (parseSingle s)
end
