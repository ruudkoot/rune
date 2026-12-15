(* Implements: CL_FASL *)
structure ClFasl :> CL_FASL =
struct
  structure C = ClCore

  exception FaslError of string

  val magic : string = "RLF1"
  val formatVersion : int = 1

  type ltv_record = {
    id : int,
    form : C.cl_exp,
    readOnly : bool
  }

  type macro_record = {
    name : C.sym_ref,
    core : C.cl_lam
  }

  datatype payload =
      CorePayload of C.program
    | CoreTextPayload of string
    | RbuPayload of Word8Vector.vector

  type fasl_unit = {
    version : int,
    sourceFile : string,
    package : string option,
    symbols : C.sym_ref list,
    literals : C.const_datum list,
    loadTimeValues : ltv_record list,
    macros : macro_record list,
    payload : payload
  }

  (* ---- Binary encoder helpers ---- *)

  fun wU8 (buf : ByteBuf.t, n : int) : unit =
    ByteBuf.pushIntByte (buf, n)

  fun wBool (buf : ByteBuf.t, b : bool) : unit =
    wU8 (buf, if b then 1 else 0)

  fun wU32 (buf : ByteBuf.t, n : int) : unit =
    if n < 0 then raise FaslError ("negative u32 length/value: " ^ Int.toString n)
    else ByteBuf.pushU32BE (buf, Word32.fromInt n)

  fun wBytes (buf : ByteBuf.t, bv : Word8Vector.vector) : unit = (
    wU32 (buf, Word8Vector.length bv);
    ByteBuf.pushBytes (buf, bv)
  )

  fun wString (buf : ByteBuf.t, s : string) : unit = (
    wU32 (buf, String.size s);
    ByteBuf.pushString (buf, s)
  )

  fun wIntInf (buf : ByteBuf.t, z : IntInf.int) : unit =
    if z = 0 then
      wU8 (buf, 0)
    else
      let
        val (signTag, mag) =
          if z < 0 then (2, IntInf.~ z) else (1, z)
        val base = IntInf.fromInt 256
        fun split (v, acc) =
          if v = 0 then acc
          else
            let
              val (q, r) = IntInf.quotRem (v, base)
              val b = Word8.fromInt (IntInf.toInt r)
            in
              split (q, b :: acc)
            end
        val bytes = Word8Vector.fromList (split (mag, []))
      in
        wU8 (buf, signTag);
        wBytes (buf, bytes)
      end

  fun wInt (buf : ByteBuf.t, n : int) : unit =
    wIntInf (buf, IntInf.fromInt n)

  fun wOpt (buf : ByteBuf.t, f : ByteBuf.t * 'a -> unit, opt : 'a option) : unit =
    case opt of
      NONE => wU8 (buf, 0)
    | SOME x => (wU8 (buf, 1); f (buf, x))

  fun wList (buf : ByteBuf.t, f : ByteBuf.t * 'a -> unit, xs : 'a list) : unit = (
    wU32 (buf, List.length xs);
    List.app (fn x => f (buf, x)) xs
  )

  fun wVec (buf : ByteBuf.t, f : ByteBuf.t * 'a -> unit, v : 'a vector) : unit = (
    wU32 (buf, Vector.length v);
    Vector.app (fn x => f (buf, x)) v
  )

  fun wSpan (buf : ByteBuf.t, {file, line, col} : C.span) : unit =
    if file = "" andalso line = 0 andalso col = 0 then
      wU8 (buf, 0)
    else (
      wU8 (buf, 1);
      wString (buf, file);
      wInt (buf, line);
      wInt (buf, col)
    )

  fun wSymRef (buf : ByteBuf.t, {pkg, name} : C.sym_ref) : unit = (
    wOpt (buf, wString, pkg);
    wString (buf, name)
  )

  fun wFunName (buf : ByteBuf.t, fnm : C.fun_name) : unit =
    case fnm of
      C.FunSym s => (wU8 (buf, 0); wSymRef (buf, s))
    | C.FunSetf s => (wU8 (buf, 1); wSymRef (buf, s))

  fun wTagLabel (buf : ByteBuf.t, lbl : C.tag_label) : unit =
    case lbl of
      C.TagSym s => (wU8 (buf, 0); wSymRef (buf, s))
    | C.TagInt z => (wU8 (buf, 1); wIntInf (buf, z))

  fun wGraphNode (buf : ByteBuf.t, gn : C.graph_node) : unit =
    case gn of
      C.GAtom d => (wU8 (buf, 0); wConst (buf, d))
    | C.GCons (a, b) => (wU8 (buf, 1); wInt (buf, a); wInt (buf, b))
    | C.GVec v => (wU8 (buf, 2); wVec (buf, wInt, v))

  and wConst (buf : ByteBuf.t, d : C.const_datum) : unit =
    case d of
      C.CNil => wU8 (buf, 0)
    | C.CT => wU8 (buf, 1)
    | C.CChar c => (wU8 (buf, 2); wInt (buf, c))
    | C.CStr s => (wU8 (buf, 3); wString (buf, s))
    | C.CSym sr => (wU8 (buf, 4); wSymRef (buf, sr))
    | C.CFix z => (wU8 (buf, 5); wIntInf (buf, z))
    | C.CRat (p, q) => (wU8 (buf, 6); wIntInf (buf, p); wIntInf (buf, q))
    | C.CSFloat r => (
        wU8 (buf, 7);
        ByteBuf.pushBytes (buf, BinaryFloat.encodeF32 (Binary.BigEndian, r))
      )
    | C.CDFloat r => (
        wU8 (buf, 8);
        ByteBuf.pushBytes (buf, BinaryFloat.encodeF64 (Binary.BigEndian, r))
      )
    | C.CComp (re, im) => (wU8 (buf, 9); wConst (buf, re); wConst (buf, im))
    | C.CCons (a, b) => (wU8 (buf, 10); wConst (buf, a); wConst (buf, b))
    | C.CVec v => (wU8 (buf, 11); wVec (buf, wConst, v))
    | C.CBitVec bv => (
        wU8 (buf, 12);
        wU32 (buf, Vector.length bv);
        Vector.app (fn b => wBool (buf, b)) bv
      )
    | C.CGraph {root, nodes} => (
        wU8 (buf, 13);
        wInt (buf, root);
        wVec (buf, wGraphNode, nodes)
      )
    | C.CPath s => (
        wU8 (buf, 14);
        wString (buf, s)
      )

  fun wOptParam (buf : ByteBuf.t, {var, init, suppliedP} : C.opt_param) : unit = (
    wInt (buf, var);
    wExp (buf, init);
    wOpt (buf, wInt, suppliedP)
  )

  and wKeyParam (buf : ByteBuf.t, {key, var, init, suppliedP} : C.key_param) : unit = (
    wSymRef (buf, key);
    wInt (buf, var);
    wExp (buf, init);
    wOpt (buf, wInt, suppliedP)
  )

  and wAuxParam (buf : ByteBuf.t, {var, init} : C.aux_param) : unit = (
    wInt (buf, var);
    wExp (buf, init)
  )

  and wLambdaSpec (buf : ByteBuf.t, spec : C.lambda_spec) : unit = (
    wList (buf, wInt, #req spec);
    wList (buf, wOptParam, #opt spec);
    wOpt (buf, wInt, #rest spec);
    wList (buf, wKeyParam, #key spec);
    wBool (buf, #allowOtherKeys spec);
    wList (buf, wAuxParam, #aux spec)
  )

  and wLam (buf : ByteBuf.t, {id, name, spec, body, span} : C.cl_lam) : unit = (
    wInt (buf, id);
    wOpt (buf, wFunName, name);
    wSpan (buf, span);
    wLambdaSpec (buf, spec);
    wExp (buf, body)
  )

  and wExp (buf : ByteBuf.t, e : C.cl_exp) : unit =
    case e of
      C.Lit d => (wU8 (buf, 0); wConst (buf, d))
    | C.LexRef v => (wU8 (buf, 1); wInt (buf, v))
    | C.LexSet (v, rhs) => (wU8 (buf, 2); wInt (buf, v); wExp (buf, rhs))
    | C.SpecRef s => (wU8 (buf, 3); wSymRef (buf, s))
    | C.SpecSet (s, rhs) => (wU8 (buf, 4); wSymRef (buf, s); wExp (buf, rhs))
    | C.SpecBind (bs, body) => (
        wU8 (buf, 5);
        wList (buf, fn (b, (s, rhs)) => (wSymRef (b, s); wExp (b, rhs)), bs);
        wExp (buf, body)
      )
    | C.Progv (s, v, body) => (wU8 (buf, 6); wExp (buf, s); wExp (buf, v); wExp (buf, body))
    | C.FunRef f => (wU8 (buf, 7); wFunName (buf, f))
    | C.Lam lam => (wU8 (buf, 8); wLam (buf, lam))
    | C.App (f, args, sp) => (wU8 (buf, 9); wSpan (buf, sp); wExp (buf, f); wList (buf, wExp, args))
    | C.MVCall (f, args, sp) => (wU8 (buf, 10); wSpan (buf, sp); wExp (buf, f); wList (buf, wExp, args))
    | C.MVProg1 (first, rest) => (wU8 (buf, 11); wExp (buf, first); wList (buf, wExp, rest))
    | C.Values es => (wU8 (buf, 12); wList (buf, wExp, es))
    | C.If (c, t, f) => (wU8 (buf, 13); wExp (buf, c); wExp (buf, t); wExp (buf, f))
    | C.Progn es => (wU8 (buf, 14); wList (buf, wExp, es))
    | C.Let (bs, body) => (
        wU8 (buf, 15);
        wList (buf, fn (b, (v, rhs)) => (wInt (b, v); wExp (b, rhs)), bs);
        wExp (buf, body)
      )
    | C.Labels (bs, body) => (
        wU8 (buf, 16);
        wList (buf, fn (b, (v, lam)) => (wInt (b, v); wLam (b, lam)), bs);
        wExp (buf, body)
      )
    | C.Block {id, name, escapes, body, span} => (
        wU8 (buf, 17);
        wInt (buf, id);
        wSymRef (buf, name);
        wBool (buf, escapes);
        wSpan (buf, span);
        wExp (buf, body)
      )
    | C.ReturnFrom {id, value, span} => (
        wU8 (buf, 18);
        wInt (buf, id);
        wSpan (buf, span);
        wExp (buf, value)
      )
    | C.Tagbody {id, escapes, entry, segments, span} => (
        wU8 (buf, 19);
        wInt (buf, id);
        wBool (buf, escapes);
        wSpan (buf, span);
        wExp (buf, entry);
        wList (buf, fn (b, (sid, lbl, segB)) => (wInt (b, sid); wTagLabel (b, lbl); wExp (b, segB)), segments)
      )
    | C.Go {tagbodyId, segId, span} => (
        wU8 (buf, 20);
        wInt (buf, tagbodyId);
        wInt (buf, segId);
        wSpan (buf, span)
      )
    | C.Catch (tag, body, sp) => (wU8 (buf, 21); wSpan (buf, sp); wExp (buf, tag); wExp (buf, body))
    | C.Throw (tag, value, sp) => (wU8 (buf, 22); wSpan (buf, sp); wExp (buf, tag); wExp (buf, value))
    | C.UnwindProtect (prot, clean, sp) => (wU8 (buf, 23); wSpan (buf, sp); wExp (buf, prot); wExp (buf, clean))
    | C.LoadTimeValue {id, form, readOnly, span} => (
        wU8 (buf, 24);
        wInt (buf, id);
        wBool (buf, readOnly);
        wSpan (buf, span);
        wExp (buf, form)
      )
    | C.PrimOp (nm, args, sp) => (wU8 (buf, 25); wString (buf, nm); wSpan (buf, sp); wList (buf, wExp, args))

  fun wProgram (buf : ByteBuf.t, {package, decls, init} : C.program) : unit = (
    wOpt (buf, wString, package);
    wList (buf, wSymRef, decls);
    wExp (buf, init)
  )

  fun encode (u : fasl_unit) : Word8Vector.vector =
    if #version u <> formatVersion then
      raise FaslError ("unsupported FASL version for encode: " ^ Int.toString (#version u))
    else
      let
        val buf = ByteBuf.new 512
      in
        ByteBuf.pushString (buf, magic);
        wU32 (buf, #version u);
        wString (buf, #sourceFile u);
        wOpt (buf, wString, #package u);
        wList (buf, wSymRef, #symbols u);
        wList (buf, wConst, #literals u);
        wList (buf, fn (b, {id, form, readOnly}) => (
          wInt (b, id);
          wExp (b, form);
          wBool (b, readOnly)
        ), #loadTimeValues u);
        wList (buf, fn (b, {name, core}) => (
          wSymRef (b, name);
          wLam (b, core)
        ), #macros u);
        (case #payload u of
           CorePayload prog => (wU8 (buf, 0); wProgram (buf, prog))
         | CoreTextPayload txt => (wU8 (buf, 1); wString (buf, txt))
         | RbuPayload bv => (wU8 (buf, 2); wBytes (buf, bv)));
        ByteBuf.toVector buf
      end

  (* ---- Binary decoder helpers ---- *)

  type reader = {data : Word8Vector.vector, len : int, pos : int ref}

  fun need (r : reader, n : int) : int =
    let
      val p = !(#pos r)
    in
      if n < 0 orelse p + n > #len r then
        raise FaslError ("unexpected end of FASL stream at byte " ^ Int.toString p)
      else (
        #pos r := p + n;
        p
      )
    end

  fun rU8 (r : reader) : int =
    let val p = need (r, 1) in
      Binary.getU8 (#data r, p)
    end

  fun rBool (r : reader) : bool =
    case rU8 r of
      0 => false
    | 1 => true
    | b => raise FaslError ("invalid FASL bool byte: " ^ Int.toString b)

  fun rU32Int (r : reader) : int =
    let
      val p = need (r, 4)
      val w = Binary.getU32BE (#data r, p)
    in
      case Binary.u32ToInt w of
        SOME n => n
      | NONE => raise FaslError "FASL u32 size exceeds SML int range"
    end

  fun rBytes (r : reader) : Word8Vector.vector =
    let
      val n = rU32Int r
      val p = need (r, n)
    in
      Word8Vector.tabulate (n, fn i => Word8Vector.sub (#data r, p + i))
    end

  fun rString (r : reader) : string =
    let
      val n = rU32Int r
      val p = need (r, n)
    in
      CharVector.tabulate (n, fn i => Char.chr (Word8.toInt (Word8Vector.sub (#data r, p + i))))
    end

  fun rIntInf (r : reader) : IntInf.int =
    case rU8 r of
      0 => 0
    | tag =>
        if tag <> 1 andalso tag <> 2 then
          raise FaslError ("invalid FASL int sign tag: " ^ Int.toString tag)
        else
          let
            val n = rU32Int r
            val p = need (r, n)
            val base = IntInf.fromInt 256
            fun loop (i, acc) =
              if i >= n then acc
              else
                let val b = IntInf.fromInt (Word8.toInt (Word8Vector.sub (#data r, p + i))) in
                  loop (i + 1, IntInf.+ (IntInf.* (acc, base), b))
                end
            val mag = loop (0, 0)
          in
            if tag = 2 then IntInf.~ mag else mag
          end

  fun rInt (r : reader) : int =
    let val z = rIntInf r in
      IntInf.toInt z handle Overflow => raise FaslError "FASL integer exceeds SML int range"
    end

  fun rOpt (r : reader, f : reader -> 'a) : 'a option =
    case rU8 r of
      0 => NONE
    | 1 => SOME (f r)
    | b => raise FaslError ("invalid FASL option tag: " ^ Int.toString b)

  fun rList (r : reader, f : reader -> 'a) : 'a list =
    let
      val n = rU32Int r
      val _ = if n > #len r - !(#pos r) andalso n > 1000000 then
                raise FaslError "implausible FASL list length"
              else ()
      fun loop (i, acc) =
        if i >= n then List.rev acc
        else loop (i + 1, f r :: acc)
    in
      loop (0, [])
    end

  fun rVec (r : reader, f : reader -> 'a) : 'a vector =
    Vector.fromList (rList (r, f))

  fun rSpan (r : reader) : C.span =
    case rU8 r of
      0 => C.noSpan
    | 1 =>
        let
          val file = rString r
          val line = rInt r
          val col = rInt r
        in
          {file = file, line = line, col = col}
        end
    | b => raise FaslError ("invalid FASL span tag: " ^ Int.toString b)

  fun rSymRef (r : reader) : C.sym_ref =
    let
      val pkg = rOpt (r, rString)
      val name = rString r
    in
      {pkg = pkg, name = name}
    end

  fun rFunName (r : reader) : C.fun_name =
    case rU8 r of
      0 => C.FunSym (rSymRef r)
    | 1 => C.FunSetf (rSymRef r)
    | b => raise FaslError ("invalid FASL fun_name tag: " ^ Int.toString b)

  fun rTagLabel (r : reader) : C.tag_label =
    case rU8 r of
      0 => C.TagSym (rSymRef r)
    | 1 => C.TagInt (rIntInf r)
    | b => raise FaslError ("invalid FASL tag_label tag: " ^ Int.toString b)

  fun rGraphNode (r : reader) : C.graph_node =
    case rU8 r of
      0 => C.GAtom (rConst r)
    | 1 =>
        let val a = rInt r val b = rInt r in
          C.GCons (a, b)
        end
    | 2 => C.GVec (rVec (r, rInt))
    | b => raise FaslError ("invalid FASL graph_node tag: " ^ Int.toString b)

  and rConst (r : reader) : C.const_datum =
    case rU8 r of
      0 => C.CNil
    | 1 => C.CT
    | 2 => C.CChar (rInt r)
    | 3 => C.CStr (rString r)
    | 4 => C.CSym (rSymRef r)
    | 5 => C.CFix (rIntInf r)
    | 6 =>
        let val p = rIntInf r val q = rIntInf r in
          C.CRat (p, q)
        end
    | 7 =>
        let val pos = need (r, 4) in
          C.CSFloat (BinaryFloat.getF32BE (#data r, pos))
        end
    | 8 =>
        let val pos = need (r, 8) in
          C.CDFloat (BinaryFloat.getF64BE (#data r, pos))
        end
    | 9 =>
        let val re = rConst r val im = rConst r in
          C.CComp (re, im)
        end
    | 10 =>
        let val a = rConst r val b = rConst r in
          C.CCons (a, b)
        end
    | 11 => C.CVec (rVec (r, rConst))
    | 12 =>
        let
          val n = rU32Int r
        in
          C.CBitVec (Vector.tabulate (n, fn _ => rBool r))
        end
    | 13 =>
        let
          val root = rInt r
          val nodes = rVec (r, rGraphNode)
        in
          C.CGraph {root = root, nodes = nodes}
        end
    | 14 => C.CPath (rString r)
    | b => raise FaslError ("invalid FASL const_datum tag: " ^ Int.toString b)

  fun rOptParam (r : reader) : C.opt_param =
    let
      val var = rInt r
      val init = rExp r
      val sp = rOpt (r, rInt)
    in
      {var = var, init = init, suppliedP = sp}
    end

  and rKeyParam (r : reader) : C.key_param =
    let
      val key = rSymRef r
      val var = rInt r
      val init = rExp r
      val sp = rOpt (r, rInt)
    in
      {key = key, var = var, init = init, suppliedP = sp}
    end

  and rAuxParam (r : reader) : C.aux_param =
    let
      val var = rInt r
      val init = rExp r
    in
      {var = var, init = init}
    end

  and rLambdaSpec (r : reader) : C.lambda_spec =
    let
      val req = rList (r, rInt)
      val opt = rList (r, rOptParam)
      val rest = rOpt (r, rInt)
      val key = rList (r, rKeyParam)
      val aok = rBool r
      val aux = rList (r, rAuxParam)
    in
      {req = req, opt = opt, rest = rest, key = key, allowOtherKeys = aok, aux = aux}
    end

  and rLam (r : reader) : C.cl_lam =
    let
      val id = rInt r
      val name = rOpt (r, rFunName)
      val span = rSpan r
      val spec = rLambdaSpec r
      val body = rExp r
    in
      {id = id, name = name, spec = spec, body = body, span = span}
    end

  and rExp (r : reader) : C.cl_exp =
    case rU8 r of
      0 => C.Lit (rConst r)
    | 1 => C.LexRef (rInt r)
    | 2 =>
        let val v = rInt r val rhs = rExp r in
          C.LexSet (v, rhs)
        end
    | 3 => C.SpecRef (rSymRef r)
    | 4 =>
        let val s = rSymRef r val rhs = rExp r in
          C.SpecSet (s, rhs)
        end
    | 5 =>
        let
          val bs = rList (r, fn rr => let val s = rSymRef rr val e = rExp rr in (s, e) end)
          val body = rExp r
        in
          C.SpecBind (bs, body)
        end
    | 6 =>
        let val s = rExp r val v = rExp r val body = rExp r in
          C.Progv (s, v, body)
        end
    | 7 => C.FunRef (rFunName r)
    | 8 => C.Lam (rLam r)
    | 9 =>
        let val sp = rSpan r val f = rExp r val args = rList (r, rExp) in
          C.App (f, args, sp)
        end
    | 10 =>
        let val sp = rSpan r val f = rExp r val args = rList (r, rExp) in
          C.MVCall (f, args, sp)
        end
    | 11 =>
        let val first = rExp r val rest = rList (r, rExp) in
          C.MVProg1 (first, rest)
        end
    | 12 => C.Values (rList (r, rExp))
    | 13 =>
        let val c = rExp r val t = rExp r val f = rExp r in
          C.If (c, t, f)
        end
    | 14 => C.Progn (rList (r, rExp))
    | 15 =>
        let
          val bs = rList (r, fn rr => let val v = rInt rr val e = rExp rr in (v, e) end)
          val body = rExp r
        in
          C.Let (bs, body)
        end
    | 16 =>
        let
          val bs = rList (r, fn rr => let val v = rInt rr val l = rLam rr in (v, l) end)
          val body = rExp r
        in
          C.Labels (bs, body)
        end
    | 17 =>
        let
          val id = rInt r
          val name = rSymRef r
          val escapes = rBool r
          val span = rSpan r
          val body = rExp r
        in
          C.Block {id = id, name = name, escapes = escapes, body = body, span = span}
        end
    | 18 =>
        let
          val id = rInt r
          val span = rSpan r
          val value = rExp r
        in
          C.ReturnFrom {id = id, value = value, span = span}
        end
    | 19 =>
        let
          val id = rInt r
          val escapes = rBool r
          val span = rSpan r
          val entry = rExp r
          val segments = rList (r, fn rr =>
            let val sid = rInt rr val lbl = rTagLabel rr val b = rExp rr in
              (sid, lbl, b)
            end)
        in
          C.Tagbody {id = id, escapes = escapes, entry = entry, segments = segments, span = span}
        end
    | 20 =>
        let
          val tbId = rInt r
          val segId = rInt r
          val span = rSpan r
        in
          C.Go {tagbodyId = tbId, segId = segId, span = span}
        end
    | 21 =>
        let val sp = rSpan r val tag = rExp r val body = rExp r in
          C.Catch (tag, body, sp)
        end
    | 22 =>
        let val sp = rSpan r val tag = rExp r val value = rExp r in
          C.Throw (tag, value, sp)
        end
    | 23 =>
        let val sp = rSpan r val prot = rExp r val clean = rExp r in
          C.UnwindProtect (prot, clean, sp)
        end
    | 24 =>
        let
          val id = rInt r
          val readOnly = rBool r
          val span = rSpan r
          val form = rExp r
        in
          C.LoadTimeValue {id = id, form = form, readOnly = readOnly, span = span}
        end
    | 25 =>
        let
          val nm = rString r
          val sp = rSpan r
          val args = rList (r, rExp)
        in
          C.PrimOp (nm, args, sp)
        end
    | b => raise FaslError ("invalid FASL cl_exp tag: " ^ Int.toString b)

  fun rProgram (r : reader) : C.program =
    let
      val package = rOpt (r, rString)
      val decls = rList (r, rSymRef)
      val init = rExp r
    in
      {package = package, decls = decls, init = init}
    end

  fun decode (bytes : Word8Vector.vector) : fasl_unit =
    let
      val len = Word8Vector.length bytes
      val r : reader = {data = bytes, len = len, pos = ref 0}
      val _ = if len < 8 then raise FaslError "FASL header too short" else ()
      val hdrPos = need (r, 4)
      val hdr = CharVector.tabulate (4, fn i => Char.chr (Word8.toInt (Word8Vector.sub (bytes, hdrPos + i))))
      val _ = if hdr <> magic then raise FaslError ("invalid FASL magic header: " ^ hdr) else ()
      val version = rU32Int r
      val _ = if version <> formatVersion then
                raise FaslError ("unsupported FASL version: " ^ Int.toString version)
              else ()
      val sourceFile = rString r
      val package = rOpt (r, rString)
      val symbols = rList (r, rSymRef)
      val literals = rList (r, rConst)
      val loadTimeValues = rList (r, fn rr =>
        let val id = rInt rr val form = rExp rr val ro = rBool rr in
          {id = id, form = form, readOnly = ro}
        end)
      val macros = rList (r, fn rr =>
        let val name = rSymRef rr val core = rLam rr in
          {name = name, core = core}
        end)
      val payload =
        case rU8 r of
          0 => CorePayload (rProgram r)
        | 1 => CoreTextPayload (rString r)
        | 2 => RbuPayload (rBytes r)
        | b => raise FaslError ("invalid FASL payload tag: " ^ Int.toString b)
      val finalPos = !(#pos r)
      val _ = if finalPos <> len then
                raise FaslError ("trailing bytes after FASL unit at offset " ^ Int.toString finalPos)
              else ()
    in
      {
        version = version,
        sourceFile = sourceFile,
        package = package,
        symbols = symbols,
        literals = literals,
        loadTimeValues = loadTimeValues,
        macros = macros,
        payload = payload
      }
    end

  fun encodeProgram (prog : C.program) : Word8Vector.vector =
    let
      val ltvs =
        List.map (fn (id, form, ro) => {id = id, form = form, readOnly = ro})
                 (C.collectLoadTimeValues (#init prog))
      val unit : fasl_unit = {
        version = formatVersion,
        sourceFile = "",
        package = #package prog,
        symbols = #decls prog,
        literals = [],
        loadTimeValues = ltvs,
        macros = [],
        payload = CorePayload prog
      }
    in
      encode unit
    end

  fun decodeProgram (bytes : Word8Vector.vector) : C.program =
    let val u = decode bytes in
      case #payload u of
        CorePayload prog => prog
      | CoreTextPayload txt =>
          (ClCoreText.fromString txt
           handle ClCoreText.ParseError (pos, msg) =>
             raise FaslError ("corrupt CoreText payload at " ^ Int.toString pos ^ ": " ^ msg))
      | RbuPayload _ =>
          raise FaslError "FASL unit carries compiled .rbu payload rather than ClCore program"
    end

  fun writeFile (path : string, u : fasl_unit) : unit =
    let
      val bytes = encode u
      val os = BinIO.openOut path
        handle IO.Io {name, ...} => raise FaslError ("cannot open FASL file for writing: " ^ name)
    in
      (BinIO.output (os, bytes);
       BinIO.closeOut os)
      handle IO.Io {name, ...} => (
        (BinIO.closeOut os handle _ => ());
        raise FaslError ("I/O error writing FASL file: " ^ name)
      )
    end

  fun readFile (path : string) : fasl_unit =
    let
      val is = BinIO.openIn path
        handle IO.Io {name, ...} => raise FaslError ("cannot open FASL file for reading: " ^ name)
      val bytes =
        (BinIO.inputAll is before BinIO.closeIn is)
        handle IO.Io {name, ...} => (
          (BinIO.closeIn is handle _ => ());
          raise FaslError ("I/O error reading FASL file: " ^ name)
        )
    in
      decode bytes
    end
end
