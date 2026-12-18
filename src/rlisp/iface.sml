(* Common Lisp compilation unit interface codec, fingerprinting, and
   diagnostic formatting for separate compilation
   (docs/plans/language/lisp.md, D7, D11, M9, M26).

   Encodes and decodes `ClIface.t` values deterministically via `Pickle`
   (header `"CLI1"`) with source spans stripped so interface bytes and
   fingerprints are path-independent and reproducible across machines and
   snapshots. Serializes unit identity, dialect/extension flags, exported
   function `Link.key`s and arities, macro `ClCoreText` transformers,
   dependency fingerprints, and eval-reachability. *)
structure ClIface =
struct
  structure P = Pickle
  structure C = ClCore
  structure CT = ClCoreText
  structure Ex = ClExpand
  structure Lib = ClLibrary
  structure M2M = ClToMid

  exception Bad of string

  type t = {
    unitName : string,
    dialect : Lib.dialect,
    exts : Lib.ext_flags,
    package : string option,
    decls : C.sym_ref list,
    exportedFuns : M2M.exported_fun list,
    macros : Ex.exported_macro list,
    depFingerprints : (string * string) list,
    evalReachable : bool
  }

  type pkg_sym_entry = {
    symRef : C.sym_ref,
    kind : int, (* 0=home-int, 1=home-ext, 2=imported-int, 3=imported-ext *)
    shadowing : bool
  }

  type new_package = {
    name : string,
    nicknames : string list,
    documentation : string option,
    uses : string list,
    symbols : pkg_sym_entry list,
    localNicknames : (string * string) list
  }

  type pkg_patch = {
    pkgName : string,
    addedUses : string list,
    addedSymbols : pkg_sym_entry list,
    addedExports : C.sym_ref list,
    addedLocalNicks : (string * string) list
  }

  type unit_meta = {
    newPackages : new_package list,
    pkgPatches : pkg_patch list,
    specials : C.sym_ref list,
    constants : C.sym_ref list,
    inlines : (C.fun_name * bool) list,
    compilerMacroSrcs : {pkg : string option, src : string} list,
    evalWhenSrcs : {pkg : string option, src : string} list,
    gensymAfter : IntInf.int option
  }

  type stdlib_unit = {
    iface : t,
    meta : unit_meta,
    core : C.program
  }

  val emptyMeta : unit_meta = {
    newPackages = [],
    pkgPatches = [],
    specials = [],
    constants = [],
    inlines = [],
    compilerMacroSrcs = [],
    evalWhenSrcs = [],
    gensymAfter = NONE
  }

  (* ---- Enum and primitive codecs ---- *)

  fun dialectCode (Lib.Ansi : Lib.dialect) : int = 0

  fun dialectOf (0 : int) : Lib.dialect = Lib.Ansi
    | dialectOf c = raise Bad ("unknown Lisp dialect code " ^ Int.toString c)

  fun wExts (w : P.writer, exts : Lib.ext_flags) : unit =
    (P.bool (w, #mop exts);
     P.bool (w, #grayStreams exts);
     P.bool (w, #pln exts);
     P.bool (w, #extensibleSequences exts);
     P.bool (w, #os exts))

  fun rExts (r : P.reader) : Lib.ext_flags =
    let
      val mop = P.rbool r
      val grayStreams = P.rbool r
      val pln = P.rbool r
      val extensibleSequences = P.rbool r
      val os = P.rbool r
    in
      {mop = mop,
       grayStreams = grayStreams,
       pln = pln,
       extensibleSequences = extensibleSequences,
       os = os}
    end

  fun wSymRef (w : P.writer, {pkg, name} : C.sym_ref) : unit =
    (P.option P.string (w, pkg); P.string (w, name))

  fun rSymRef (r : P.reader) : C.sym_ref =
    let val pkg = P.roption P.rstring r in
      {pkg = pkg, name = P.rstring r}
    end

  fun wFunName (w : P.writer, fnm : C.fun_name) : unit =
    case fnm of
      C.FunSym sr => (P.int (w, 0); wSymRef (w, sr))
    | C.FunSetf sr => (P.int (w, 1); wSymRef (w, sr))

  fun rFunName (r : P.reader) : C.fun_name =
    case P.rint r of
      0 => C.FunSym (rSymRef r)
    | 1 => C.FunSetf (rSymRef r)
    | c => raise Bad ("unknown fun_name tag " ^ Int.toString c)

  fun wLinkKey (w : P.writer, {unit, number} : Link.key) : unit =
    (P.string (w, unit); P.int (w, number))

  fun rLinkKey (r : P.reader) : Link.key =
    let val u = P.rstring r in {unit = u, number = P.rint r} end

  fun wExportedFun (w : P.writer, f : M2M.exported_fun) : unit =
    (wFunName (w, #name f);
     wLinkKey (w, #key f);
     P.option P.int (w, #arity f);
     P.bool (w, #touchesMV f))

  fun rExportedFun (r : P.reader) : M2M.exported_fun =
    let
      val name = rFunName r
      val key = rLinkKey r
      val arity = P.roption P.rint r
      val touchesMV = P.rbool r
    in
      {name = name, key = key, arity = arity, touchesMV = touchesMV}
    end

  fun wMacro (w : P.writer, {name, core} : Ex.exported_macro) : unit =
    let
      val dummyProg : C.program = {
        package = NONE,
        decls = [],
        init = C.Lam core
      }
      val stripped = CT.stripSpans dummyProg
    in
      wSymRef (w, name);
      P.string (w, CT.toString stripped)
    end

  fun rMacro (r : P.reader) : Ex.exported_macro =
    let
      val name = rSymRef r
      val txt = P.rstring r
      val prog =
        CT.fromString txt
        handle CT.ParseError (_, msg) => raise Bad ("corrupt macro transformer: " ^ msg)
      val lam =
        case #init prog of
          C.Lam l => l
        | _ => raise Bad "corrupt macro transformer: expected Lam"
    in
      {name = name, core = lam}
    end

  fun wIface (w : P.writer, iface : t) : unit =
    (P.string (w, #unitName iface);
     P.int (w, dialectCode (#dialect iface));
     wExts (w, #exts iface);
     P.option P.string (w, #package iface);
     P.list wSymRef (w, #decls iface);
     P.list wExportedFun (w, #exportedFuns iface);
     P.list wMacro (w, #macros iface);
     P.list (fn (w, (dn, fp)) => (P.string (w, dn); P.string (w, fp))) (w, #depFingerprints iface);
     P.bool (w, #evalReachable iface))

  fun rIface (r : P.reader) : t =
    let
      val unitName = P.rstring r
      val dialect = dialectOf (P.rint r)
      val exts = rExts r
      val package = P.roption P.rstring r
      val decls = P.rlist rSymRef r
      val exportedFuns = P.rlist rExportedFun r
      val macros = P.rlist rMacro r
      val depFingerprints = P.rlist (fn r => let val dn = P.rstring r in (dn, P.rstring r) end) r
      val evalReachable = P.rbool r
    in
      {unitName = unitName,
       dialect = dialect,
       exts = exts,
       package = package,
       decls = decls,
       exportedFuns = exportedFuns,
       macros = macros,
       depFingerprints = depFingerprints,
       evalReachable = evalReachable}
    end

  fun encode (iface : t) : string =
    let val w = P.writer () in
      P.string (w, "CLI1");
      wIface (w, iface);
      P.contents w
    end

  fun decode (bytes : string) : t =
    let
      val r = P.reader bytes
      val tag = P.rstring r
      val () = if tag = "CLI1" then () else raise Bad ("bad interface header: " ^ tag)
      val iface = rIface r
      val () = if P.atEnd r then () else raise Bad "trailing bytes in interface"
    in
      iface
    end
    handle P.Bad msg => raise Bad msg
         | Subscript => raise Bad "truncated interface"
         | Overflow => raise Bad "corrupt integer in interface"

  fun encodeList (ifaces : t list) : string =
    let val w = P.writer () in
      P.string (w, "CLIL1");
      P.list wIface (w, ifaces);
      P.contents w
    end

  (* ---- Binary ClCore & unit metadata codecs (fast, span-stripped) ---- *)

  fun wIntInf (w : P.writer, n : IntInf.int) : unit =
    P.string (w, IntInf.toString n)

  fun rIntInf (r : P.reader) : IntInf.int =
    let val s = P.rstring r in
      case IntInf.fromString s of
        SOME n => n
      | NONE => raise Bad ("corrupt IntInf in binary core: " ^ s)
    end

  fun wFloat32 (w : P.writer, x : real) : unit =
    let val v = BinaryFloat.encodeF32 (Binary.BigEndian, x) in
      P.byte (w, Word8.toInt (Word8Vector.sub (v, 0)));
      P.byte (w, Word8.toInt (Word8Vector.sub (v, 1)));
      P.byte (w, Word8.toInt (Word8Vector.sub (v, 2)));
      P.byte (w, Word8.toInt (Word8Vector.sub (v, 3)))
    end

  fun rFloat32 (r : P.reader) : real =
    let
      val b0 = Word8.fromInt (P.rbyte r)
      val b1 = Word8.fromInt (P.rbyte r)
      val b2 = Word8.fromInt (P.rbyte r)
      val b3 = Word8.fromInt (P.rbyte r)
    in
      BinaryFloat.getF32BE (Word8Vector.fromList [b0, b1, b2, b3], 0)
    end

  fun wFloat64 (w : P.writer, x : real) : unit =
    let val v = BinaryFloat.encodeF64 (Binary.BigEndian, x) in
      P.byte (w, Word8.toInt (Word8Vector.sub (v, 0)));
      P.byte (w, Word8.toInt (Word8Vector.sub (v, 1)));
      P.byte (w, Word8.toInt (Word8Vector.sub (v, 2)));
      P.byte (w, Word8.toInt (Word8Vector.sub (v, 3)));
      P.byte (w, Word8.toInt (Word8Vector.sub (v, 4)));
      P.byte (w, Word8.toInt (Word8Vector.sub (v, 5)));
      P.byte (w, Word8.toInt (Word8Vector.sub (v, 6)));
      P.byte (w, Word8.toInt (Word8Vector.sub (v, 7)))
    end

  fun rFloat64 (r : P.reader) : real =
    let
      val b0 = Word8.fromInt (P.rbyte r)
      val b1 = Word8.fromInt (P.rbyte r)
      val b2 = Word8.fromInt (P.rbyte r)
      val b3 = Word8.fromInt (P.rbyte r)
      val b4 = Word8.fromInt (P.rbyte r)
      val b5 = Word8.fromInt (P.rbyte r)
      val b6 = Word8.fromInt (P.rbyte r)
      val b7 = Word8.fromInt (P.rbyte r)
    in
      BinaryFloat.getF64BE (Word8Vector.fromList [b0, b1, b2, b3, b4, b5, b6, b7], 0)
    end

  fun wVector (f : P.writer * 'a -> unit) (w : P.writer, v : 'a vector) : unit =
    (P.nat (w, Vector.length v); Vector.app (fn x => f (w, x)) v)

  fun rVector (f : P.reader -> 'a) (r : P.reader) : 'a vector =
    let val n = P.rnat r in
      Vector.tabulate (n, fn _ => f r)
    end

  fun wConst (w : P.writer, d : C.const_datum) : unit =
    case d of
      C.CNil => P.byte (w, 0)
    | C.CT => P.byte (w, 1)
    | C.CChar cp => (P.byte (w, 2); P.int (w, cp))
    | C.CStr s => (P.byte (w, 3); P.string (w, s))
    | C.CSym sr => (P.byte (w, 4); wSymRef (w, sr))
    | C.CFix n => (P.byte (w, 5); wIntInf (w, n))
    | C.CRat (a, b) => (P.byte (w, 6); wIntInf (w, a); wIntInf (w, b))
    | C.CSFloat x => (P.byte (w, 7); wFloat32 (w, x))
    | C.CDFloat x => (P.byte (w, 8); wFloat64 (w, x))
    | C.CComp (re, im) => (P.byte (w, 9); wConst (w, re); wConst (w, im))
    | C.CCons (a, b) => (P.byte (w, 10); wConst (w, a); wConst (w, b))
    | C.CVec v => (P.byte (w, 11); wVector wConst (w, v))
    | C.CBitVec v => (P.byte (w, 12); wVector P.bool (w, v))
    | C.CPath p => (P.byte (w, 13); P.string (w, p))
    | C.CGraph {root, nodes} => (P.byte (w, 14); P.int (w, root); wVector wGraphNode (w, nodes))

  and wGraphNode (w : P.writer, gn : C.graph_node) : unit =
    case gn of
      C.GAtom d => (P.byte (w, 0); wConst (w, d))
    | C.GCons (a, b) => (P.byte (w, 1); P.int (w, a); P.int (w, b))
    | C.GVec v => (P.byte (w, 2); wVector P.int (w, v))

  fun rConst (r : P.reader) : C.const_datum =
    case P.rbyte r of
      0 => C.CNil
    | 1 => C.CT
    | 2 => C.CChar (P.rint r)
    | 3 => C.CStr (P.rstring r)
    | 4 => C.CSym (rSymRef r)
    | 5 => C.CFix (rIntInf r)
    | 6 => let val a = rIntInf r in C.CRat (a, rIntInf r) end
    | 7 => C.CSFloat (rFloat32 r)
    | 8 => C.CDFloat (rFloat64 r)
    | 9 => let val re = rConst r in C.CComp (re, rConst r) end
    | 10 => let val a = rConst r in C.CCons (a, rConst r) end
    | 11 => C.CVec (rVector rConst r)
    | 12 => C.CBitVec (rVector P.rbool r)
    | 13 => C.CPath (P.rstring r)
    | 14 => let val root = P.rint r in C.CGraph {root = root, nodes = rVector rGraphNode r} end
    | t => raise Bad ("unknown const_datum tag " ^ Int.toString t)

  and rGraphNode (r : P.reader) : C.graph_node =
    case P.rbyte r of
      0 => C.GAtom (rConst r)
    | 1 => let val a = P.rint r in C.GCons (a, P.rint r) end
    | 2 => C.GVec (rVector P.rint r)
    | t => raise Bad ("unknown graph_node tag " ^ Int.toString t)

  fun wTagLabel (w : P.writer, lbl : C.tag_label) : unit =
    case lbl of
      C.TagSym sr => (P.byte (w, 0); wSymRef (w, sr))
    | C.TagInt n => (P.byte (w, 1); wIntInf (w, n))

  fun rTagLabel (r : P.reader) : C.tag_label =
    case P.rbyte r of
      0 => C.TagSym (rSymRef r)
    | 1 => C.TagInt (rIntInf r)
    | t => raise Bad ("unknown tag_label tag " ^ Int.toString t)

  fun wExp (w : P.writer, e : C.cl_exp) : unit =
    case e of
      C.Lit d => (P.byte (w, 0); wConst (w, d))
    | C.LexRef i => (P.byte (w, 1); P.int (w, i))
    | C.LexSet (i, v) => (P.byte (w, 2); P.int (w, i); wExp (w, v))
    | C.SpecRef sr => (P.byte (w, 3); wSymRef (w, sr))
    | C.SpecSet (sr, v) => (P.byte (w, 4); wSymRef (w, sr); wExp (w, v))
    | C.SpecBind (bs, b) =>
        (P.byte (w, 5);
         P.list (fn (w, (sr, v)) => (wSymRef (w, sr); wExp (w, v))) (w, bs);
         wExp (w, b))
    | C.Progv (s, v, b) => (P.byte (w, 6); wExp (w, s); wExp (w, v); wExp (w, b))
    | C.FunRef fnm => (P.byte (w, 7); wFunName (w, fnm))
    | C.Lam lam => (P.byte (w, 8); wLam (w, lam))
    | C.App (f, args, _) => (P.byte (w, 9); wExp (w, f); P.list wExp (w, args))
    | C.MVCall (f, args, _) => (P.byte (w, 10); wExp (w, f); P.list wExp (w, args))
    | C.MVProg1 (first, rest) => (P.byte (w, 11); wExp (w, first); P.list wExp (w, rest))
    | C.Values es => (P.byte (w, 12); P.list wExp (w, es))
    | C.If (c, t, f) => (P.byte (w, 13); wExp (w, c); wExp (w, t); wExp (w, f))
    | C.Progn es => (P.byte (w, 14); P.list wExp (w, es))
    | C.Let (bs, b) =>
        (P.byte (w, 15);
         P.list (fn (w, (i, v)) => (P.int (w, i); wExp (w, v))) (w, bs);
         wExp (w, b))
    | C.Labels (bs, b) =>
        (P.byte (w, 16);
         P.list (fn (w, (i, l)) => (P.int (w, i); wLam (w, l))) (w, bs);
         wExp (w, b))
    | C.Block {id, name, escapes, body, ...} =>
        (P.byte (w, 17); P.int (w, id); wSymRef (w, name); P.bool (w, escapes); wExp (w, body))
    | C.ReturnFrom {id, value, ...} => (P.byte (w, 18); P.int (w, id); wExp (w, value))
    | C.Tagbody {id, escapes, entry, segments, ...} =>
        (P.byte (w, 19);
         P.int (w, id);
         P.bool (w, escapes);
         wExp (w, entry);
         P.list (fn (w, (sid, lbl, b)) => (P.int (w, sid); wTagLabel (w, lbl); wExp (w, b))) (w, segments))
    | C.Go {tagbodyId, segId, ...} => (P.byte (w, 20); P.int (w, tagbodyId); P.int (w, segId))
    | C.Catch (t, b, _) => (P.byte (w, 21); wExp (w, t); wExp (w, b))
    | C.Throw (t, v, _) => (P.byte (w, 22); wExp (w, t); wExp (w, v))
    | C.UnwindProtect (p, c, _) => (P.byte (w, 23); wExp (w, p); wExp (w, c))
    | C.LoadTimeValue {id, form, readOnly, ...} =>
        (P.byte (w, 24); P.int (w, id); wExp (w, form); P.bool (w, readOnly))
    | C.PrimOp (nm, args, _) => (P.byte (w, 25); P.string (w, nm); P.list wExp (w, args))

  and wLam (w : P.writer, {id, name, spec, body, ...} : C.cl_lam) : unit =
    (P.int (w, id);
     P.option wFunName (w, name);
     P.list P.int (w, #req spec);
     P.list (fn (w, {var, init, suppliedP}) =>
       (P.int (w, var); wExp (w, init); P.option P.int (w, suppliedP))) (w, #opt spec);
     P.option P.int (w, #rest spec);
     P.list (fn (w, {key, var, init, suppliedP}) =>
       (wSymRef (w, key); P.int (w, var); wExp (w, init); P.option P.int (w, suppliedP))) (w, #key spec);
     P.bool (w, #allowOtherKeys spec);
     P.list (fn (w, {var, init}) => (P.int (w, var); wExp (w, init))) (w, #aux spec);
     wExp (w, body))

  fun rExp (r : P.reader) : C.cl_exp =
    case P.rbyte r of
      0 => C.Lit (rConst r)
    | 1 => C.LexRef (P.rint r)
    | 2 => let val i = P.rint r in C.LexSet (i, rExp r) end
    | 3 => C.SpecRef (rSymRef r)
    | 4 => let val sr = rSymRef r in C.SpecSet (sr, rExp r) end
    | 5 =>
        let
          val bs = P.rlist (fn r => let val sr = rSymRef r in (sr, rExp r) end) r
          val b = rExp r
        in
          C.SpecBind (bs, b)
        end
    | 6 => let val s = rExp r val v = rExp r in C.Progv (s, v, rExp r) end
    | 7 => C.FunRef (rFunName r)
    | 8 => C.Lam (rLam r)
    | 9 => let val f = rExp r in C.App (f, P.rlist rExp r, C.noSpan) end
    | 10 => let val f = rExp r in C.MVCall (f, P.rlist rExp r, C.noSpan) end
    | 11 => let val first = rExp r in C.MVProg1 (first, P.rlist rExp r) end
    | 12 => C.Values (P.rlist rExp r)
    | 13 => let val c = rExp r val t = rExp r in C.If (c, t, rExp r) end
    | 14 => C.Progn (P.rlist rExp r)
    | 15 =>
        let
          val bs = P.rlist (fn r => let val i = P.rint r in (i, rExp r) end) r
          val b = rExp r
        in
          C.Let (bs, b)
        end
    | 16 =>
        let
          val bs = P.rlist (fn r => let val i = P.rint r in (i, rLam r) end) r
          val b = rExp r
        in
          C.Labels (bs, b)
        end
    | 17 =>
        let
          val id = P.rint r
          val name = rSymRef r
          val escapes = P.rbool r
          val body = rExp r
        in
          C.Block {id = id, name = name, escapes = escapes, body = body, span = C.noSpan}
        end
    | 18 =>
        let val id = P.rint r in
          C.ReturnFrom {id = id, value = rExp r, span = C.noSpan}
        end
    | 19 =>
        let
          val id = P.rint r
          val escapes = P.rbool r
          val entry = rExp r
          val segs = P.rlist (fn r => let val sid = P.rint r val lbl = rTagLabel r in (sid, lbl, rExp r) end) r
        in
          C.Tagbody {id = id, escapes = escapes, entry = entry, segments = segs, span = C.noSpan}
        end
    | 20 => let val tb = P.rint r in C.Go {tagbodyId = tb, segId = P.rint r, span = C.noSpan} end
    | 21 => let val t = rExp r in C.Catch (t, rExp r, C.noSpan) end
    | 22 => let val t = rExp r in C.Throw (t, rExp r, C.noSpan) end
    | 23 => let val p = rExp r in C.UnwindProtect (p, rExp r, C.noSpan) end
    | 24 =>
        let
          val id = P.rint r
          val form = rExp r
          val ro = P.rbool r
        in
          C.LoadTimeValue {id = id, form = form, readOnly = ro, span = C.noSpan}
        end
    | 25 => let val nm = P.rstring r in C.PrimOp (nm, P.rlist rExp r, C.noSpan) end
    | t => raise Bad ("unknown cl_exp tag " ^ Int.toString t)

  and rLam (r : P.reader) : C.cl_lam =
    let
      val id = P.rint r
      val name = P.roption rFunName r
      val req = P.rlist P.rint r
      val opt = P.rlist (fn r =>
        let val v = P.rint r val init = rExp r val sp = P.roption P.rint r in
          {var = v, init = init, suppliedP = sp}
        end) r
      val rest = P.roption P.rint r
      val key = P.rlist (fn r =>
        let val k = rSymRef r val v = P.rint r val init = rExp r val sp = P.roption P.rint r in
          {key = k, var = v, init = init, suppliedP = sp}
        end) r
      val allowOtherKeys = P.rbool r
      val aux = P.rlist (fn r => let val v = P.rint r in {var = v, init = rExp r} end) r
      val body = rExp r
    in
      {
        id = id,
        name = name,
        spec = {
          req = req,
          opt = opt,
          rest = rest,
          key = key,
          allowOtherKeys = allowOtherKeys,
          aux = aux
        },
        body = body,
        span = C.noSpan
      }
    end

  fun wProgram (w : P.writer, {package, decls, init} : C.program) : unit =
    (P.option P.string (w, package);
     P.list wSymRef (w, decls);
     wExp (w, init))

  fun rProgram (r : P.reader) : C.program =
    let
      val pkg = P.roption P.rstring r
      val decls = P.rlist rSymRef r
      val init = rExp r
    in
      {package = pkg, decls = decls, init = init}
    end

  fun encodeCore (prog : C.program) : string =
    let val w = P.writer () in
      P.string (w, "CLC1");
      wProgram (w, prog);
      P.contents w
    end

  fun decodeCore (bytes : string) : C.program =
    let
      val r = P.reader bytes
      val tag = P.rstring r
      val () = if tag = "CLC1" then () else raise Bad ("bad core header: " ^ tag)
      val prog = rProgram r
      val () = if P.atEnd r then () else raise Bad "trailing bytes in binary core"
    in
      prog
    end
    handle P.Bad msg => raise Bad msg
         | Subscript => raise Bad "truncated binary core"
         | Overflow => raise Bad "corrupt integer in binary core"

  fun wPkgSymEntry (w : P.writer, e : pkg_sym_entry) : unit =
    (wSymRef (w, #symRef e); P.byte (w, #kind e); P.bool (w, #shadowing e))

  fun rPkgSymEntry (r : P.reader) : pkg_sym_entry =
    let
      val sr = rSymRef r
      val k = P.rbyte r
      val sh = P.rbool r
    in
      {symRef = sr, kind = k, shadowing = sh}
    end

  fun wNewPackage (w : P.writer, np : new_package) : unit =
    (P.string (w, #name np);
     P.list P.string (w, #nicknames np);
     P.option P.string (w, #documentation np);
     P.list P.string (w, #uses np);
     P.list wPkgSymEntry (w, #symbols np);
     P.list (fn (w, (a, b)) => (P.string (w, a); P.string (w, b))) (w, #localNicknames np))

  fun rNewPackage (r : P.reader) : new_package =
    let
      val name = P.rstring r
      val nicknames = P.rlist P.rstring r
      val doc = P.roption P.rstring r
      val uses = P.rlist P.rstring r
      val symbols = P.rlist rPkgSymEntry r
      val lns = P.rlist (fn r => let val a = P.rstring r in (a, P.rstring r) end) r
    in
      {name = name, nicknames = nicknames, documentation = doc, uses = uses, symbols = symbols, localNicknames = lns}
    end

  fun wPkgPatch (w : P.writer, pp : pkg_patch) : unit =
    (P.string (w, #pkgName pp);
     P.list P.string (w, #addedUses pp);
     P.list wPkgSymEntry (w, #addedSymbols pp);
     P.list wSymRef (w, #addedExports pp);
     P.list (fn (w, (a, b)) => (P.string (w, a); P.string (w, b))) (w, #addedLocalNicks pp))

  fun rPkgPatch (r : P.reader) : pkg_patch =
    let
      val pkgName = P.rstring r
      val addedUses = P.rlist P.rstring r
      val addedSymbols = P.rlist rPkgSymEntry r
      val addedExports = P.rlist rSymRef r
      val addedLocalNicks = P.rlist (fn r => let val a = P.rstring r in (a, P.rstring r) end) r
    in
      {pkgName = pkgName, addedUses = addedUses, addedSymbols = addedSymbols,
       addedExports = addedExports, addedLocalNicks = addedLocalNicks}
    end

  fun wSrcForm (w : P.writer, {pkg, src} : {pkg : string option, src : string}) : unit =
    (P.option P.string (w, pkg); P.string (w, src))

  fun rSrcForm (r : P.reader) : {pkg : string option, src : string} =
    let val pkg = P.roption P.rstring r in {pkg = pkg, src = P.rstring r} end

  fun wMeta (w : P.writer, m : unit_meta) : unit =
    (P.list wNewPackage (w, #newPackages m);
     P.list wPkgPatch (w, #pkgPatches m);
     P.list wSymRef (w, #specials m);
     P.list wSymRef (w, #constants m);
     P.list (fn (w, (fnm, b)) => (wFunName (w, fnm); P.bool (w, b))) (w, #inlines m);
     P.list wSrcForm (w, #compilerMacroSrcs m);
     P.list wSrcForm (w, #evalWhenSrcs m);
     P.option wIntInf (w, #gensymAfter m))

  fun rMeta (r : P.reader) : unit_meta =
    let
      val newPackages = P.rlist rNewPackage r
      val pkgPatches = P.rlist rPkgPatch r
      val specials = P.rlist rSymRef r
      val constants = P.rlist rSymRef r
      val inlines = P.rlist (fn r => let val fnm = rFunName r in (fnm, P.rbool r) end) r
      val compilerMacroSrcs = P.rlist rSrcForm r
      val evalWhenSrcs = P.rlist rSrcForm r
      val gensymAfter = P.roption rIntInf r
    in
      {
        newPackages = newPackages,
        pkgPatches = pkgPatches,
        specials = specials,
        constants = constants,
        inlines = inlines,
        compilerMacroSrcs = compilerMacroSrcs,
        evalWhenSrcs = evalWhenSrcs,
        gensymAfter = gensymAfter
      }
    end

  fun encodeMeta (m : unit_meta) : string =
    let val w = P.writer () in
      P.string (w, "CLM1");
      wMeta (w, m);
      P.contents w
    end

  fun decodeMeta (bytes : string) : unit_meta =
    let
      val r = P.reader bytes
      val tag = P.rstring r
      val () = if tag = "CLM1" then () else raise Bad ("bad unit_meta header: " ^ tag)
      val m = rMeta r
      val () = if P.atEnd r then () else raise Bad "trailing bytes in unit_meta"
    in
      m
    end
    handle P.Bad msg => raise Bad msg
         | Subscript => raise Bad "truncated unit_meta"
         | Overflow => raise Bad "corrupt integer in unit_meta"

  fun encodeStdlibUnit ({iface, meta, core} : stdlib_unit) : string =
    let val w = P.writer () in
      P.string (w, "CLB1");
      wIface (w, iface);
      wMeta (w, meta);
      wProgram (w, core);
      P.contents w
    end

  fun decodeStdlibUnit (bytes : string) : stdlib_unit =
    let
      val r = P.reader bytes
      val tag = P.rstring r
      val () = if tag = "CLB1" then () else raise Bad ("bad stdlib unit header: " ^ tag)
      val iface = rIface r
      val meta = rMeta r
      val core = rProgram r
      val () = if P.atEnd r then () else raise Bad "trailing bytes in stdlib unit"
    in
      {iface = iface, meta = meta, core = core}
    end
    handle P.Bad msg => raise Bad msg
         | Subscript => raise Bad "truncated stdlib unit"
         | Overflow => raise Bad "corrupt integer in stdlib unit"

  fun decodeList (bytes : string) : t list =
    let
      val r = P.reader bytes
      val tag = P.rstring r
      val () = if tag = "CLIL1" then () else raise Bad ("bad interface list header: " ^ tag)
      val ifaces = P.rlist rIface r
      val () = if P.atEnd r then () else raise Bad "trailing bytes in interface list"
    in
      ifaces
    end
    handle P.Bad msg => raise Bad msg
         | Subscript => raise Bad "truncated interface list"
         | Overflow => raise Bad "corrupt integer in interface list"

  (* ---- Deterministic alpha-canonicalization of ClCore IDs ---- *)

  local
    fun lookupOr (m : int IntMap.map, k : int) : int =
      case IntMap.find (m, k) of SOME v => v | NONE => k
  in
    fun canonCoreWith (nextVar : int ref, nextLam : int ref, nextBlock : int ref,
                       nextTag : int ref, nextSeg : int ref, nextLtv : int ref) =
      let
        fun fresh r = let val n = !r in r := n + 1; n end
        val ltvMap : int IntMap.map ref = ref IntMap.empty
        fun mapLtv id =
          case IntMap.find (!ltvMap, id) of
            SOME v => v
          | NONE => let val v = fresh nextLtv in ltvMap := IntMap.insert (!ltvMap, id, v); v end

        fun goLam (vars : int IntMap.map, blocks : int IntMap.map, tags : int IntMap.map, segs : int IntMap.map)
                  ({id, name, spec, body, span} : C.cl_lam) : C.cl_lam =
          let
            val id' = fresh nextLam
            fun bindOne (v, vs) =
              let val v' = fresh nextVar in (v', IntMap.insert (vs, v, v')) end
            fun mapReq ([], vs, acc) = (List.rev acc, vs)
              | mapReq (v :: rest, vs, acc) =
                  let val (v', vs') = bindOne (v, vs) in mapReq (rest, vs', v' :: acc) end
            val (req', vs1) = mapReq (#req spec, vars, [])
            fun mapOpt ([], vs, acc) = (List.rev acc, vs)
              | mapOpt ({var, init, suppliedP} :: rest, vs, acc) =
                  let
                    val init' = goExp (vs, blocks, tags, segs) init
                    val (var', vs1') = bindOne (var, vs)
                    val (sp', vs2') =
                      case suppliedP of
                        NONE => (NONE, vs1')
                      | SOME spv => let val (s', vs') = bindOne (spv, vs1') in (SOME s', vs') end
                  in
                    mapOpt (rest, vs2', {var = var', init = init', suppliedP = sp'} :: acc)
                  end
            val (opt', vs2) = mapOpt (#opt spec, vs1, [])
            val (rest', vs3) =
              case #rest spec of
                NONE => (NONE, vs2)
              | SOME rv => let val (r', vs') = bindOne (rv, vs2) in (SOME r', vs') end
            fun mapKey ([], vs, acc) = (List.rev acc, vs)
              | mapKey ({key, var, init, suppliedP} :: rest, vs, acc) =
                  let
                    val init' = goExp (vs, blocks, tags, segs) init
                    val (var', vs1') = bindOne (var, vs)
                    val (sp', vs2') =
                      case suppliedP of
                        NONE => (NONE, vs1')
                      | SOME spv => let val (s', vs') = bindOne (spv, vs1') in (SOME s', vs') end
                  in
                    mapKey (rest, vs2', {key = key, var = var', init = init', suppliedP = sp'} :: acc)
                  end
            val (key', vs4) = mapKey (#key spec, vs3, [])
            fun mapAux ([], vs, acc) = (List.rev acc, vs)
              | mapAux ({var, init} :: rest, vs, acc) =
                  let
                    val init' = goExp (vs, blocks, tags, segs) init
                    val (var', vs') = bindOne (var, vs)
                  in
                    mapAux (rest, vs', {var = var', init = init'} :: acc)
                  end
            val (aux', vs5) = mapAux (#aux spec, vs4, [])
            val body' = goExp (vs5, blocks, tags, segs) body
          in
            {id = id',
             name = name,
             spec = {req = req', opt = opt', rest = rest', key = key',
                     allowOtherKeys = #allowOtherKeys spec, aux = aux'},
             body = body',
             span = span}
          end

        and goExp (vars : int IntMap.map, blocks : int IntMap.map, tags : int IntMap.map, segs : int IntMap.map)
                  (e : C.cl_exp) : C.cl_exp =
          let val recE = goExp (vars, blocks, tags, segs) in
            case e of
              C.Lit _ => e
            | C.LexRef i => C.LexRef (lookupOr (vars, i))
            | C.LexSet (i, v) => C.LexSet (lookupOr (vars, i), recE v)
            | C.SpecRef _ => e
            | C.SpecSet (sr, v) => C.SpecSet (sr, recE v)
            | C.SpecBind (bs, b) =>
                C.SpecBind (List.map (fn (sr, v) => (sr, recE v)) bs, recE b)
            | C.Progv (s, v, b) => C.Progv (recE s, recE v, recE b)
            | C.FunRef _ => e
            | C.Lam l => C.Lam (goLam (vars, blocks, tags, segs) l)
            | C.App (f, args, sp) => C.App (recE f, List.map recE args, sp)
            | C.MVCall (f, args, sp) => C.MVCall (recE f, List.map recE args, sp)
            | C.MVProg1 (fst, rst) => C.MVProg1 (recE fst, List.map recE rst)
            | C.Values es => C.Values (List.map recE es)
            | C.If (c, t, f) => C.If (recE c, recE t, recE f)
            | C.Progn es => C.Progn (List.map recE es)
            | C.Let (bs, b) =>
                let
                  val rhsVals = List.map (fn (i, v) => (i, recE v)) bs
                  val (bs', vars') =
                    List.foldl (fn ((i, v'), (acc, vs)) =>
                      let val i' = fresh nextVar in
                        ((i', v') :: acc, IntMap.insert (vs, i, i'))
                      end) ([], vars) rhsVals
                in
                  C.Let (List.rev bs', goExp (vars', blocks, tags, segs) b)
                end
            | C.Labels (bs, b) =>
                let
                  val (pairs, vars') =
                    List.foldl (fn ((i, l), (acc, vs)) =>
                      let val i' = fresh nextVar in
                        ((i', l) :: acc, IntMap.insert (vs, i, i'))
                      end) ([], vars) bs
                  val bs' =
                    List.map (fn (i', l) => (i', goLam (vars', blocks, tags, segs) l)) (List.rev pairs)
                in
                  C.Labels (bs', goExp (vars', blocks, tags, segs) b)
                end
            | C.Block {id, name, escapes, body, span} =>
                let
                  val id' = fresh nextBlock
                  val name' =
                    case #pkg name of
                      NONE => {pkg = NONE, name = "B" ^ Int.toString id'}
                    | SOME _ => name
                  val blocks' = IntMap.insert (blocks, id, id')
                in
                  C.Block {id = id', name = name', escapes = escapes,
                           body = goExp (vars, blocks', tags, segs) body, span = span}
                end
            | C.ReturnFrom {id, value, span} =>
                C.ReturnFrom {id = lookupOr (blocks, id), value = recE value, span = span}
            | C.Tagbody {id, escapes, entry, segments, span} =>
                let
                  val id' = fresh nextTag
                  val tags' = IntMap.insert (tags, id, id')
                  val (segPairs, segs') =
                    List.foldl (fn ((sid, lbl, sb), (acc, sm)) =>
                      let val sid' = fresh nextSeg in
                        ((sid', lbl, sb) :: acc, IntMap.insert (sm, sid, sid'))
                      end) ([], segs) segments
                  val entry' = goExp (vars, blocks, tags', segs') entry
                  val segments' =
                    List.map (fn (sid', lbl, sb) =>
                      let
                        val lbl' =
                          case lbl of
                            C.TagSym {pkg = NONE, ...} =>
                              C.TagSym {pkg = NONE, name = "T" ^ Int.toString sid'}
                          | _ => lbl
                      in
                        (sid', lbl', goExp (vars, blocks, tags', segs') sb)
                      end) (List.rev segPairs)
                in
                  C.Tagbody {id = id', escapes = escapes, entry = entry',
                             segments = segments', span = span}
                end
            | C.Go {tagbodyId, segId, span} =>
                C.Go {tagbodyId = lookupOr (tags, tagbodyId),
                      segId = lookupOr (segs, segId), span = span}
            | C.Catch (t, b, sp) => C.Catch (recE t, recE b, sp)
            | C.Throw (t, v, sp) => C.Throw (recE t, recE v, sp)
            | C.UnwindProtect (p, c, sp) => C.UnwindProtect (recE p, recE c, sp)
            | C.LoadTimeValue {id, form, readOnly, span} =>
                C.LoadTimeValue {id = mapLtv id, form = recE form, readOnly = readOnly, span = span}
            | C.PrimOp (nm, args, sp) => C.PrimOp (nm, List.map recE args, sp)
          end
      in
        {goLam = goLam (IntMap.empty, IntMap.empty, IntMap.empty, IntMap.empty),
         goExp = goExp (IntMap.empty, IntMap.empty, IntMap.empty, IntMap.empty)}
      end

    fun canonCore ({package, decls, init} : C.program) : C.program =
      let
        val {goExp, ...} = canonCoreWith (ref 1, ref 1, ref 1, ref 1, ref 1, ref 1)
      in
        {package = package, decls = decls, init = goExp init}
      end

    fun canonLam (lam : C.cl_lam) : C.cl_lam =
      let
        val {goLam, ...} = canonCoreWith (ref 1, ref 1, ref 1, ref 1, ref 1, ref 1)
      in
        goLam lam
      end
  end

  fun fingerprint (iface : t) : string =
    P.hash (encode iface)

  fun show (iface : t) : string =
    let
      val fp = fingerprint iface
      val head =
        "unit " ^ #unitName iface
        ^ " (" ^ Lib.dialectName (#dialect iface)
        ^ ", ext=" ^ Lib.canonicalExtString (#exts iface)
        ^ (if #evalReachable iface then ", eval" else "")
        ^ ") " ^ fp ^ "\n"
      val funs =
        String.concat
          (List.map
             (fn f =>
                "  defun " ^ C.funNameToString (#name f)
                ^ " key=" ^ #unit (#key f) ^ "#" ^ Int.toString (#number (#key f)) ^ "\n")
             (#exportedFuns iface))
      val macs =
        String.concat
          (List.map
             (fn m => "  defmacro " ^ C.symRefToString (#name m) ^ "\n")
             (#macros iface))
      val deps =
        String.concat
          (List.map
             (fn (dn, dfp) => "  depends " ^ dn ^ " " ^ dfp ^ "\n")
             (#depFingerprints iface))
    in
      head ^ funs ^ macs ^ deps
    end

  fun showUsages (unitName : string, usages : (string * string) list) : string =
    let
      val head = "unit " ^ unitName ^ "\n"
      val body =
        String.concat (List.map (fn (k, v) => "  " ^ k ^ " = " ^ v ^ "\n") usages)
    in
      head ^ body
    end
end
