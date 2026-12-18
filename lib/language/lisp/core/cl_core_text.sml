(* Implements: CL_CORE_TEXT *)
structure ClCoreText :> CL_CORE_TEXT =
struct
  structure C = ClCore

  exception ParseError of int * string

  (* ---- Span stripping ---- *)

  fun stripSpansLam ({id, name, spec, body, ...} : C.cl_lam) : C.cl_lam =
    {
      id = id,
      name = name,
      spec = {
        req = #req spec,
        opt = List.map (fn {var, init, suppliedP} =>
                {var = var, init = stripSpansExp init, suppliedP = suppliedP}) (#opt spec),
        rest = #rest spec,
        key = List.map (fn {key, var, init, suppliedP} =>
                {key = key, var = var, init = stripSpansExp init, suppliedP = suppliedP}) (#key spec),
        allowOtherKeys = #allowOtherKeys spec,
        aux = List.map (fn {var, init} =>
                {var = var, init = stripSpansExp init}) (#aux spec)
      },
      body = stripSpansExp body,
      span = C.noSpan
    }

  and stripSpansExp (e : C.cl_exp) : C.cl_exp =
    case e of
      C.Lit _ => e
    | C.LexRef _ => e
    | C.LexSet (v, rhs) => C.LexSet (v, stripSpansExp rhs)
    | C.SpecRef _ => e
    | C.SpecSet (s, rhs) => C.SpecSet (s, stripSpansExp rhs)
    | C.SpecBind (bs, body) =>
        C.SpecBind (List.map (fn (s, rhs) => (s, stripSpansExp rhs)) bs, stripSpansExp body)
    | C.Progv (s, v, body) =>
        C.Progv (stripSpansExp s, stripSpansExp v, stripSpansExp body)
    | C.FunRef _ => e
    | C.Lam lam => C.Lam (stripSpansLam lam)
    | C.App (f, args, _) =>
        C.App (stripSpansExp f, List.map stripSpansExp args, C.noSpan)
    | C.MVCall (f, args, _) =>
        C.MVCall (stripSpansExp f, List.map stripSpansExp args, C.noSpan)
    | C.MVProg1 (first, rest) =>
        C.MVProg1 (stripSpansExp first, List.map stripSpansExp rest)
    | C.Values es => C.Values (List.map stripSpansExp es)
    | C.If (c, t, f) => C.If (stripSpansExp c, stripSpansExp t, stripSpansExp f)
    | C.Progn es => C.Progn (List.map stripSpansExp es)
    | C.Let (bs, body) =>
        C.Let (List.map (fn (v, rhs) => (v, stripSpansExp rhs)) bs, stripSpansExp body)
    | C.Labels (bs, body) =>
        C.Labels (List.map (fn (v, lam) => (v, stripSpansLam lam)) bs, stripSpansExp body)
    | C.Block {id, name, escapes, body, ...} =>
        C.Block {id = id, name = name, escapes = escapes, body = stripSpansExp body, span = C.noSpan}
    | C.ReturnFrom {id, value, ...} =>
        C.ReturnFrom {id = id, value = stripSpansExp value, span = C.noSpan}
    | C.Tagbody {id, escapes, entry, segments, ...} =>
        C.Tagbody {
          id = id,
          escapes = escapes,
          entry = stripSpansExp entry,
          segments = List.map (fn (sid, lbl, b) => (sid, lbl, stripSpansExp b)) segments,
          span = C.noSpan
        }
    | C.Go {tagbodyId, segId, ...} =>
        C.Go {tagbodyId = tagbodyId, segId = segId, span = C.noSpan}
    | C.Catch (tag, body, _) =>
        C.Catch (stripSpansExp tag, stripSpansExp body, C.noSpan)
    | C.Throw (tag, value, _) =>
        C.Throw (stripSpansExp tag, stripSpansExp value, C.noSpan)
    | C.UnwindProtect (prot, clean, _) =>
        C.UnwindProtect (stripSpansExp prot, stripSpansExp clean, C.noSpan)
    | C.LoadTimeValue {id, form, readOnly, ...} =>
        C.LoadTimeValue {id = id, form = stripSpansExp form, readOnly = readOnly, span = C.noSpan}
    | C.PrimOp (nm, args, _) =>
        C.PrimOp (nm, List.map stripSpansExp args, C.noSpan)

  fun stripSpans ({package, decls, init} : C.program) : C.program =
    {package = package, decls = decls, init = stripSpansExp init}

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

  fun pushBool (buf : CharBuf.t, b : bool) : unit =
    CharBuf.pushString (buf, if b then "#t" else "#f")

  fun pushOpt (buf : CharBuf.t, f : CharBuf.t * 'a -> unit, opt : 'a option) : unit =
    case opt of
      NONE => CharBuf.pushString (buf, "#f")
    | SOME x => f (buf, x)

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

  fun pushSymRef (buf : CharBuf.t, {pkg, name} : C.sym_ref) : unit = (
    CharBuf.pushString (buf, "(sym ");
    pushOpt (buf, pushEscapedString, pkg);
    CharBuf.pushChar (buf, #" ");
    pushEscapedString (buf, name);
    CharBuf.pushChar (buf, #")")
  )

  fun pushFunName (buf : CharBuf.t, fnm : C.fun_name) : unit =
    case fnm of
      C.FunSym s => (
        CharBuf.pushString (buf, "(fsym ");
        pushSymRef (buf, s);
        CharBuf.pushChar (buf, #")")
      )
    | C.FunSetf s => (
        CharBuf.pushString (buf, "(fsetf ");
        pushSymRef (buf, s);
        CharBuf.pushChar (buf, #")")
      )

  fun pushTagLabel (buf : CharBuf.t, lbl : C.tag_label) : unit =
    case lbl of
      C.TagSym s => (
        CharBuf.pushString (buf, "(tsym ");
        pushSymRef (buf, s);
        CharBuf.pushChar (buf, #")")
      )
    | C.TagInt z => (
        CharBuf.pushString (buf, "(tint ");
        pushIntInf (buf, z);
        CharBuf.pushChar (buf, #")")
      )

  fun pushGraphNode (buf : CharBuf.t, gn : C.graph_node) : unit =
    case gn of
      C.GAtom d => (
        CharBuf.pushString (buf, "(gatom ");
        pushConst (buf, d);
        CharBuf.pushChar (buf, #")")
      )
    | C.GCons (a, b) => (
        CharBuf.pushString (buf, "(gcons ");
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
      C.CNil => CharBuf.pushString (buf, "nil")
    | C.CT => CharBuf.pushString (buf, "t")
    | C.CChar c => (
        CharBuf.pushString (buf, "(char ");
        pushInt (buf, c);
        CharBuf.pushChar (buf, #")")
      )
    | C.CStr s => (
        CharBuf.pushString (buf, "(str ");
        pushEscapedString (buf, s);
        CharBuf.pushChar (buf, #")")
      )
    | C.CSym sr => pushSymRef (buf, sr)
    | C.CFix z => (
        CharBuf.pushString (buf, "(fix ");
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
    | C.CSFloat r =>
        let
          val rounded = BinaryFloat.getF32BE (BinaryFloat.encodeF32 (Binary.BigEndian, r), 0)
        in
          CharBuf.pushString (buf, "(sfloat ");
          pushReal (buf, rounded);
          CharBuf.pushChar (buf, #")")
        end
    | C.CDFloat r => (
        CharBuf.pushString (buf, "(dfloat ");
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
    | C.CCons (a, b) => (
        CharBuf.pushString (buf, "(cons ");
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
    | C.CBitVec bv => (
        CharBuf.pushString (buf, "(bitvec \"");
        Vector.app (fn b => CharBuf.pushChar (buf, if b then #"1" else #"0")) bv;
        CharBuf.pushString (buf, "\")")
      )
    | C.CPath s => (
        CharBuf.pushString (buf, "(path ");
        pushEscapedString (buf, s);
        CharBuf.pushChar (buf, #")")
      )
    | C.CGraph {root, nodes} => (
        CharBuf.pushString (buf, "(graph ");
        pushInt (buf, root);
        Vector.app (fn gn => (CharBuf.pushChar (buf, #" "); pushGraphNode (buf, gn))) nodes;
        CharBuf.pushChar (buf, #")")
      )

  fun pushOptParam (buf : CharBuf.t, {var, init, suppliedP} : C.opt_param) : unit = (
    CharBuf.pushChar (buf, #"(");
    pushInt (buf, var);
    CharBuf.pushChar (buf, #" ");
    pushExp (buf, init);
    CharBuf.pushChar (buf, #" ");
    pushOpt (buf, pushInt, suppliedP);
    CharBuf.pushChar (buf, #")")
  )

  and pushKeyParam (buf : CharBuf.t, {key, var, init, suppliedP} : C.key_param) : unit = (
    CharBuf.pushChar (buf, #"(");
    pushSymRef (buf, key);
    CharBuf.pushChar (buf, #" ");
    pushInt (buf, var);
    CharBuf.pushChar (buf, #" ");
    pushExp (buf, init);
    CharBuf.pushChar (buf, #" ");
    pushOpt (buf, pushInt, suppliedP);
    CharBuf.pushChar (buf, #")")
  )

  and pushAuxParam (buf : CharBuf.t, {var, init} : C.aux_param) : unit = (
    CharBuf.pushChar (buf, #"(");
    pushInt (buf, var);
    CharBuf.pushChar (buf, #" ");
    pushExp (buf, init);
    CharBuf.pushChar (buf, #")")
  )

  and pushLambdaSpec (buf : CharBuf.t, spec : C.lambda_spec) : unit = (
    CharBuf.pushString (buf, "(spec ");
    pushList (buf, pushInt, #req spec);
    CharBuf.pushChar (buf, #" ");
    pushList (buf, pushOptParam, #opt spec);
    CharBuf.pushChar (buf, #" ");
    pushOpt (buf, pushInt, #rest spec);
    CharBuf.pushChar (buf, #" ");
    pushList (buf, pushKeyParam, #key spec);
    CharBuf.pushChar (buf, #" ");
    pushBool (buf, #allowOtherKeys spec);
    CharBuf.pushChar (buf, #" ");
    pushList (buf, pushAuxParam, #aux spec);
    CharBuf.pushChar (buf, #")")
  )

  and pushLam (buf : CharBuf.t, {id, name, spec, body, span} : C.cl_lam) : unit = (
    CharBuf.pushString (buf, "(lam ");
    pushInt (buf, id);
    CharBuf.pushChar (buf, #" ");
    pushOpt (buf, pushFunName, name);
    CharBuf.pushChar (buf, #" ");
    pushSpan (buf, span);
    CharBuf.pushChar (buf, #" ");
    pushLambdaSpec (buf, spec);
    CharBuf.pushChar (buf, #" ");
    pushExp (buf, body);
    CharBuf.pushChar (buf, #")")
  )

  and pushLexBind (buf : CharBuf.t, (v, rhs) : int * C.cl_exp) : unit = (
    CharBuf.pushChar (buf, #"(");
    pushInt (buf, v);
    CharBuf.pushChar (buf, #" ");
    pushExp (buf, rhs);
    CharBuf.pushChar (buf, #")")
  )

  and pushSpecBind (buf : CharBuf.t, (s, rhs) : C.sym_ref * C.cl_exp) : unit = (
    CharBuf.pushChar (buf, #"(");
    pushSymRef (buf, s);
    CharBuf.pushChar (buf, #" ");
    pushExp (buf, rhs);
    CharBuf.pushChar (buf, #")")
  )

  and pushLabelBind (buf : CharBuf.t, (v, lam) : int * C.cl_lam) : unit = (
    CharBuf.pushChar (buf, #"(");
    pushInt (buf, v);
    CharBuf.pushChar (buf, #" ");
    pushLam (buf, lam);
    CharBuf.pushChar (buf, #")")
  )

  and pushTagSeg (buf : CharBuf.t, (sid, lbl, b) : int * C.tag_label * C.cl_exp) : unit = (
    CharBuf.pushChar (buf, #"(");
    pushInt (buf, sid);
    CharBuf.pushChar (buf, #" ");
    pushTagLabel (buf, lbl);
    CharBuf.pushChar (buf, #" ");
    pushExp (buf, b);
    CharBuf.pushChar (buf, #")")
  )

  and pushExp (buf : CharBuf.t, e : C.cl_exp) : unit =
    case e of
      C.Lit d => (
        CharBuf.pushString (buf, "(lit ");
        pushConst (buf, d);
        CharBuf.pushChar (buf, #")")
      )
    | C.LexRef v => (
        CharBuf.pushString (buf, "(lex-ref ");
        pushInt (buf, v);
        CharBuf.pushChar (buf, #")")
      )
    | C.LexSet (v, rhs) => (
        CharBuf.pushString (buf, "(lex-set ");
        pushInt (buf, v);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, rhs);
        CharBuf.pushChar (buf, #")")
      )
    | C.SpecRef s => (
        CharBuf.pushString (buf, "(spec-ref ");
        pushSymRef (buf, s);
        CharBuf.pushChar (buf, #")")
      )
    | C.SpecSet (s, rhs) => (
        CharBuf.pushString (buf, "(spec-set ");
        pushSymRef (buf, s);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, rhs);
        CharBuf.pushChar (buf, #")")
      )
    | C.SpecBind (bs, body) => (
        CharBuf.pushString (buf, "(spec-bind ");
        pushList (buf, pushSpecBind, bs);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, body);
        CharBuf.pushChar (buf, #")")
      )
    | C.Progv (s, v, body) => (
        CharBuf.pushString (buf, "(progv ");
        pushExp (buf, s);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, v);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, body);
        CharBuf.pushChar (buf, #")")
      )
    | C.FunRef f => (
        CharBuf.pushString (buf, "(fun-ref ");
        pushFunName (buf, f);
        CharBuf.pushChar (buf, #")")
      )
    | C.Lam lam => pushLam (buf, lam)
    | C.App (f, args, sp) => (
        CharBuf.pushString (buf, "(app ");
        pushSpan (buf, sp);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, f);
        CharBuf.pushChar (buf, #" ");
        pushList (buf, pushExp, args);
        CharBuf.pushChar (buf, #")")
      )
    | C.MVCall (f, args, sp) => (
        CharBuf.pushString (buf, "(mv-call ");
        pushSpan (buf, sp);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, f);
        CharBuf.pushChar (buf, #" ");
        pushList (buf, pushExp, args);
        CharBuf.pushChar (buf, #")")
      )
    | C.MVProg1 (first, rest) => (
        CharBuf.pushString (buf, "(mv-prog1 ");
        pushExp (buf, first);
        CharBuf.pushChar (buf, #" ");
        pushList (buf, pushExp, rest);
        CharBuf.pushChar (buf, #")")
      )
    | C.Values es => (
        CharBuf.pushString (buf, "(values");
        List.app (fn x => (CharBuf.pushChar (buf, #" "); pushExp (buf, x))) es;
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
    | C.Progn es => (
        CharBuf.pushString (buf, "(progn");
        List.app (fn x => (CharBuf.pushChar (buf, #" "); pushExp (buf, x))) es;
        CharBuf.pushChar (buf, #")")
      )
    | C.Let (bs, body) => (
        CharBuf.pushString (buf, "(let ");
        pushList (buf, pushLexBind, bs);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, body);
        CharBuf.pushChar (buf, #")")
      )
    | C.Labels (bs, body) => (
        CharBuf.pushString (buf, "(labels ");
        pushList (buf, pushLabelBind, bs);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, body);
        CharBuf.pushChar (buf, #")")
      )
    | C.Block {id, name, escapes, body, span} => (
        CharBuf.pushString (buf, "(block ");
        pushInt (buf, id);
        CharBuf.pushChar (buf, #" ");
        pushSymRef (buf, name);
        CharBuf.pushChar (buf, #" ");
        pushBool (buf, escapes);
        CharBuf.pushChar (buf, #" ");
        pushSpan (buf, span);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, body);
        CharBuf.pushChar (buf, #")")
      )
    | C.ReturnFrom {id, value, span} => (
        CharBuf.pushString (buf, "(return-from ");
        pushInt (buf, id);
        CharBuf.pushChar (buf, #" ");
        pushSpan (buf, span);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, value);
        CharBuf.pushChar (buf, #")")
      )
    | C.Tagbody {id, escapes, entry, segments, span} => (
        CharBuf.pushString (buf, "(tagbody ");
        pushInt (buf, id);
        CharBuf.pushChar (buf, #" ");
        pushBool (buf, escapes);
        CharBuf.pushChar (buf, #" ");
        pushSpan (buf, span);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, entry);
        CharBuf.pushChar (buf, #" ");
        pushList (buf, pushTagSeg, segments);
        CharBuf.pushChar (buf, #")")
      )
    | C.Go {tagbodyId, segId, span} => (
        CharBuf.pushString (buf, "(go ");
        pushInt (buf, tagbodyId);
        CharBuf.pushChar (buf, #" ");
        pushInt (buf, segId);
        CharBuf.pushChar (buf, #" ");
        pushSpan (buf, span);
        CharBuf.pushChar (buf, #")")
      )
    | C.Catch (tag, body, sp) => (
        CharBuf.pushString (buf, "(catch ");
        pushSpan (buf, sp);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, tag);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, body);
        CharBuf.pushChar (buf, #")")
      )
    | C.Throw (tag, value, sp) => (
        CharBuf.pushString (buf, "(throw ");
        pushSpan (buf, sp);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, tag);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, value);
        CharBuf.pushChar (buf, #")")
      )
    | C.UnwindProtect (prot, clean, sp) => (
        CharBuf.pushString (buf, "(unwind-protect ");
        pushSpan (buf, sp);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, prot);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, clean);
        CharBuf.pushChar (buf, #")")
      )
    | C.LoadTimeValue {id, form, readOnly, span} => (
        CharBuf.pushString (buf, "(load-time-value ");
        pushInt (buf, id);
        CharBuf.pushChar (buf, #" ");
        pushBool (buf, readOnly);
        CharBuf.pushChar (buf, #" ");
        pushSpan (buf, span);
        CharBuf.pushChar (buf, #" ");
        pushExp (buf, form);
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

  fun constToString (d : C.const_datum) : string =
    let val buf = CharBuf.new 64 in
      pushConst (buf, d);
      CharBuf.toString buf
    end

  fun expToString (e : C.cl_exp) : string =
    let val buf = CharBuf.new 128 in
      pushExp (buf, e);
      CharBuf.toString buf
    end

  fun toString ({package, decls, init} : C.program) : string =
    let val buf = CharBuf.new 256 in
      CharBuf.pushString (buf, "(cl-program ");
      pushOpt (buf, pushEscapedString, package);
      CharBuf.pushChar (buf, #" ");
      pushList (buf, pushSymRef, decls);
      CharBuf.pushChar (buf, #" ");
      pushExp (buf, init);
      CharBuf.pushChar (buf, #")");
      CharBuf.toString buf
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
            if c = #"\"" then (SStr (startPos, CharBuf.toString buf), i + 1)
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

  fun expectBool (SAtom (_, "#t")) = true
    | expectBool (SAtom (_, "#f")) = false
    | expectBool sx = raise ParseError (sexprPos sx, "expected boolean (#t or #f)")

  fun expectStr (SStr (_, s)) = s
    | expectStr sx = raise ParseError (sexprPos sx, "expected string literal")

  fun expectOpt (f : sexpr -> 'a) (sx : sexpr) : 'a option =
    case sx of
      SAtom (_, "#f") => NONE
    | _ => SOME (f sx)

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

  fun decodeSymRef (sx : sexpr) : C.sym_ref =
    case sx of
      SList (_, [SAtom (_, "sym"), pkgSx, nameSx]) =>
        {pkg = expectOpt expectStr pkgSx, name = expectStr nameSx}
    | _ => raise ParseError (sexprPos sx, "invalid sym_ref")

  fun decodeFunName (sx : sexpr) : C.fun_name =
    case sx of
      SList (_, [SAtom (_, "fsym"), sSx]) => C.FunSym (decodeSymRef sSx)
    | SList (_, [SAtom (_, "fsetf"), sSx]) => C.FunSetf (decodeSymRef sSx)
    | _ => raise ParseError (sexprPos sx, "invalid fun_name")

  fun decodeTagLabel (sx : sexpr) : C.tag_label =
    case sx of
      SList (_, [SAtom (_, "tsym"), sSx]) => C.TagSym (decodeSymRef sSx)
    | SList (_, [SAtom (_, "tint"), zSx]) => C.TagInt (expectIntInf zSx)
    | _ => raise ParseError (sexprPos sx, "invalid tag_label")

  fun decodeGraphNode (sx : sexpr) : C.graph_node =
    case sx of
      SList (_, [SAtom (_, "gatom"), dSx]) => C.GAtom (decodeConst dSx)
    | SList (_, [SAtom (_, "gcons"), aSx, bSx]) => C.GCons (expectInt aSx, expectInt bSx)
    | SList (_, SAtom (_, "gvec") :: xs) => C.GVec (Vector.fromList (List.map expectInt xs))
    | _ => raise ParseError (sexprPos sx, "invalid graph node")

  and decodeConst (sx : sexpr) : C.const_datum =
    case sx of
      SAtom (_, "nil") => C.CNil
    | SAtom (_, "t") => C.CT
    | SList (_, [SAtom (_, "char"), cSx]) => C.CChar (expectInt cSx)
    | SList (_, [SAtom (_, "str"), sSx]) => C.CStr (expectStr sSx)
    | SList (_, [SAtom (_, "sym"), _, _]) => C.CSym (decodeSymRef sx)
    | SList (_, [SAtom (_, "fix"), zSx]) => C.CFix (expectIntInf zSx)
    | SList (_, [SAtom (_, "rat"), pSx, qSx]) => C.CRat (expectIntInf pSx, expectIntInf qSx)
    | SList (_, [SAtom (_, "sfloat"), SAtom (p, rStr)]) =>
        let val r = parseReal (p, rStr) in
          C.CSFloat (BinaryFloat.getF32BE (BinaryFloat.encodeF32 (Binary.BigEndian, r), 0))
        end
    | SList (_, [SAtom (_, "dfloat"), SAtom (p, rStr)]) => C.CDFloat (parseReal (p, rStr))
    | SList (_, [SAtom (_, "comp"), reSx, imSx]) => C.CComp (decodeConst reSx, decodeConst imSx)
    | SList (_, [SAtom (_, "cons"), aSx, bSx]) => C.CCons (decodeConst aSx, decodeConst bSx)
    | SList (_, SAtom (_, "vec") :: xs) => C.CVec (Vector.fromList (List.map decodeConst xs))
    | SList (_, [SAtom (_, "bitvec"), bSx]) =>
        let
          val str = expectStr bSx
          val n = String.size str
          fun bitAt i =
            case String.sub (str, i) of
              #"0" => false
            | #"1" => true
            | _ => raise ParseError (sexprPos bSx, "invalid bit in bitvec")
        in
          C.CBitVec (Vector.tabulate (n, bitAt))
        end
    | SList (_, [SAtom (_, "path"), SStr (_, s)]) => C.CPath s
    | SList (_, SAtom (_, "graph") :: rSx :: nodesSx) =>
        C.CGraph {root = expectInt rSx, nodes = Vector.fromList (List.map decodeGraphNode nodesSx)}
    | _ => raise ParseError (sexprPos sx, "invalid const_datum")

  fun decodeOptParam (sx : sexpr) : C.opt_param =
    case sx of
      SList (_, [vSx, initSx, spSx]) =>
        {var = expectInt vSx, init = decodeExp initSx, suppliedP = expectOpt expectInt spSx}
    | _ => raise ParseError (sexprPos sx, "invalid &optional param")

  and decodeKeyParam (sx : sexpr) : C.key_param =
    case sx of
      SList (_, [kSx, vSx, initSx, spSx]) =>
        {key = decodeSymRef kSx, var = expectInt vSx, init = decodeExp initSx, suppliedP = expectOpt expectInt spSx}
    | _ => raise ParseError (sexprPos sx, "invalid &key param")

  and decodeAuxParam (sx : sexpr) : C.aux_param =
    case sx of
      SList (_, [vSx, initSx]) => {var = expectInt vSx, init = decodeExp initSx}
    | _ => raise ParseError (sexprPos sx, "invalid &aux param")

  and decodeLambdaSpec (sx : sexpr) : C.lambda_spec =
    case sx of
      SList (_, [SAtom (_, "spec"), reqSx, optSx, restSx, keySx, aokSx, auxSx]) => {
        req = List.map expectInt (expectList reqSx),
        opt = List.map decodeOptParam (expectList optSx),
        rest = expectOpt expectInt restSx,
        key = List.map decodeKeyParam (expectList keySx),
        allowOtherKeys = expectBool aokSx,
        aux = List.map decodeAuxParam (expectList auxSx)
      }
    | _ => raise ParseError (sexprPos sx, "invalid lambda_spec")

  and decodeLam (sx : sexpr) : C.cl_lam =
    case sx of
      SList (_, [SAtom (_, "lam"), idSx, nmSx, spSx, specSx, bodySx]) => {
        id = expectInt idSx,
        name = expectOpt decodeFunName nmSx,
        spec = decodeLambdaSpec specSx,
        body = decodeExp bodySx,
        span = decodeSpan spSx
      }
    | _ => raise ParseError (sexprPos sx, "invalid lam")

  and decodeLexBind (sx : sexpr) : int * C.cl_exp =
    case sx of
      SList (_, [vSx, rhsSx]) => (expectInt vSx, decodeExp rhsSx)
    | _ => raise ParseError (sexprPos sx, "invalid let binding")

  and decodeSpecBind (sx : sexpr) : C.sym_ref * C.cl_exp =
    case sx of
      SList (_, [sSx, rhsSx]) => (decodeSymRef sSx, decodeExp rhsSx)
    | _ => raise ParseError (sexprPos sx, "invalid spec-bind entry")

  and decodeLabelBind (sx : sexpr) : int * C.cl_lam =
    case sx of
      SList (_, [vSx, lamSx]) => (expectInt vSx, decodeLam lamSx)
    | _ => raise ParseError (sexprPos sx, "invalid labels binding")

  and decodeTagSeg (sx : sexpr) : int * C.tag_label * C.cl_exp =
    case sx of
      SList (_, [sidSx, lblSx, bSx]) => (expectInt sidSx, decodeTagLabel lblSx, decodeExp bSx)
    | _ => raise ParseError (sexprPos sx, "invalid tagbody segment")

  and decodeExp (sx : sexpr) : C.cl_exp =
    case sx of
      SList (_, [SAtom (_, "lit"), dSx]) => C.Lit (decodeConst dSx)
    | SList (_, [SAtom (_, "lex-ref"), vSx]) => C.LexRef (expectInt vSx)
    | SList (_, [SAtom (_, "lex-set"), vSx, rhsSx]) => C.LexSet (expectInt vSx, decodeExp rhsSx)
    | SList (_, [SAtom (_, "spec-ref"), sSx]) => C.SpecRef (decodeSymRef sSx)
    | SList (_, [SAtom (_, "spec-set"), sSx, rhsSx]) => C.SpecSet (decodeSymRef sSx, decodeExp rhsSx)
    | SList (_, [SAtom (_, "spec-bind"), bsSx, bodySx]) =>
        C.SpecBind (List.map decodeSpecBind (expectList bsSx), decodeExp bodySx)
    | SList (_, [SAtom (_, "progv"), sSx, vSx, bodySx]) =>
        C.Progv (decodeExp sSx, decodeExp vSx, decodeExp bodySx)
    | SList (_, [SAtom (_, "fun-ref"), fnSx]) => C.FunRef (decodeFunName fnSx)
    | SList (_, SAtom (_, "lam") :: _) => C.Lam (decodeLam sx)
    | SList (_, [SAtom (_, "app"), spSx, fSx, argsSx]) =>
        C.App (decodeExp fSx, List.map decodeExp (expectList argsSx), decodeSpan spSx)
    | SList (_, [SAtom (_, "mv-call"), spSx, fSx, argsSx]) =>
        C.MVCall (decodeExp fSx, List.map decodeExp (expectList argsSx), decodeSpan spSx)
    | SList (_, [SAtom (_, "mv-prog1"), firstSx, restSx]) =>
        C.MVProg1 (decodeExp firstSx, List.map decodeExp (expectList restSx))
    | SList (_, SAtom (_, "values") :: es) => C.Values (List.map decodeExp es)
    | SList (_, [SAtom (_, "if"), cSx, tSx, eSx]) =>
        C.If (decodeExp cSx, decodeExp tSx, decodeExp eSx)
    | SList (_, SAtom (_, "progn") :: es) => C.Progn (List.map decodeExp es)
    | SList (_, [SAtom (_, "let"), bsSx, bodySx]) =>
        C.Let (List.map decodeLexBind (expectList bsSx), decodeExp bodySx)
    | SList (_, [SAtom (_, "labels"), bsSx, bodySx]) =>
        C.Labels (List.map decodeLabelBind (expectList bsSx), decodeExp bodySx)
    | SList (_, [SAtom (_, "block"), idSx, nmSx, escSx, spSx, bodySx]) =>
        C.Block {
          id = expectInt idSx,
          name = decodeSymRef nmSx,
          escapes = expectBool escSx,
          body = decodeExp bodySx,
          span = decodeSpan spSx
        }
    | SList (_, [SAtom (_, "return-from"), idSx, spSx, valSx]) =>
        C.ReturnFrom {id = expectInt idSx, value = decodeExp valSx, span = decodeSpan spSx}
    | SList (_, [SAtom (_, "tagbody"), idSx, escSx, spSx, entrySx, segsSx]) =>
        C.Tagbody {
          id = expectInt idSx,
          escapes = expectBool escSx,
          entry = decodeExp entrySx,
          segments = List.map decodeTagSeg (expectList segsSx),
          span = decodeSpan spSx
        }
    | SList (_, [SAtom (_, "go"), tbIdSx, segIdSx, spSx]) =>
        C.Go {tagbodyId = expectInt tbIdSx, segId = expectInt segIdSx, span = decodeSpan spSx}
    | SList (_, [SAtom (_, "catch"), spSx, tagSx, bodySx]) =>
        C.Catch (decodeExp tagSx, decodeExp bodySx, decodeSpan spSx)
    | SList (_, [SAtom (_, "throw"), spSx, tagSx, valSx]) =>
        C.Throw (decodeExp tagSx, decodeExp valSx, decodeSpan spSx)
    | SList (_, [SAtom (_, "unwind-protect"), spSx, protSx, cleanSx]) =>
        C.UnwindProtect (decodeExp protSx, decodeExp cleanSx, decodeSpan spSx)
    | SList (_, [SAtom (_, "load-time-value"), idSx, roSx, spSx, formSx]) =>
        C.LoadTimeValue {
          id = expectInt idSx,
          readOnly = expectBool roSx,
          form = decodeExp formSx,
          span = decodeSpan spSx
        }
    | SList (_, [SAtom (_, "prim"), nmSx, spSx, argsSx]) =>
        C.PrimOp (expectStr nmSx, List.map decodeExp (expectList argsSx), decodeSpan spSx)
    | _ => raise ParseError (sexprPos sx, "invalid cl_exp")

  fun decodeProgram (sx : sexpr) : C.program =
    case sx of
      SList (_, [SAtom (_, "cl-program"), pkgSx, declsSx, initSx]) => {
        package = expectOpt expectStr pkgSx,
        decls = List.map decodeSymRef (expectList declsSx),
        init = decodeExp initSx
      }
    | _ => raise ParseError (sexprPos sx, "expected (cl-program ...)")

  fun parseSingle (s : string) : sexpr =
    case parseSexprs s of
      [sx] => sx
    | [] => raise ParseError (0, "empty input")
    | _ :: second :: _ => raise ParseError (sexprPos second, "trailing tokens after top-level form")

  fun fromString (s : string) : C.program = decodeProgram (parseSingle s)
  fun expFromString (s : string) : C.cl_exp = decodeExp (parseSingle s)
  fun constFromString (s : string) : C.const_datum = decodeConst (parseSingle s)
end
