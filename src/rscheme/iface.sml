(* Scheme library interface codec, fingerprinting, and diagnostic formatting
   for separate compilation (docs/plans/language/scheme.md, M24).

   Encodes and decodes `ScmIface.t` values deterministically via `Pickle`
   (header `"SCI2"`) with source spans stripped so interface bytes and
   fingerprints are path-independent and reproducible across machines and
   snapshots. Serializes Flatt integer `ScmScopes.t` sets, flat phase-indexed
   binding rows, binary `ScmCore` transformer definitions, exported link keys
   (`ScmToMid.exported_proc` and `ScmToMid.exported_global`), eval-reachability,
   origin metadata, and dependency fingerprints. *)
structure ScmIface =
struct
  structure P = Pickle
  structure D = ScmDialect
  structure Sc = ScmScopes
  structure C = ScmCore
  structure Ex = ScmExpand
  structure Lib = ScmLibrary

  exception Bad of string

  type origin_row = string * (Lib.lib_name * string)

  type t = {
    lib : Lib.lib_iface,
    evalReachable : bool,
    depFingerprints : (Lib.lib_name * string) list,
    origins : origin_row list,
    exportedProcs : ScmToMid.exported_proc list,
    exportedGlobals : ScmToMid.exported_global list
  }

  type stdlib_unit = {
    iface : t,
    usages : (string * string) list,
    core : C.program
  }

  type stdlib_meta = {
    iface : t,
    usages : (string * string) list,
    coreHash : string
  }

  type stdlib_header = {
    iface : t,
    usages : (string * string) list,
    coreHash : string,
    coreBytes : string
  }

  type code_meta = {
    procs : ScmToMid.exported_proc list,
    globals : ScmToMid.exported_global list,
    evalReachable : bool
  }

  (* ---- Span stripping for path-independent ScmCore & ScmIface ---- *)

  fun stripCoreSpansExp (e : C.core_exp) : C.core_exp =
    case e of
      C.Lam {id, name, clauses, ...} =>
        C.Lam {
          id = id,
          name = name,
          clauses = List.map (fn (ar, ps, b) => (ar, ps, stripCoreSpansExp b)) clauses,
          span = C.noSpan
        }
    | C.App (f, args, _) =>
        C.App (stripCoreSpansExp f, List.map stripCoreSpansExp args, C.noSpan)
    | C.PrimOp (nm, args, _) =>
        C.PrimOp (nm, List.map stripCoreSpansExp args, C.noSpan)
    | C.CallCC (f, _) =>
        C.CallCC (stripCoreSpansExp f, C.noSpan)
    | C.CallWithValues (p, c, _) =>
        C.CallWithValues (stripCoreSpansExp p, stripCoreSpansExp c, C.noSpan)
    | C.DynamicWind (b, t, a, _) =>
        C.DynamicWind (stripCoreSpansExp b, stripCoreSpansExp t, stripCoreSpansExp a, C.noSpan)
    | C.WithExnHandler (h, t, _) =>
        C.WithExnHandler (stripCoreSpansExp h, stripCoreSpansExp t, C.noSpan)
    | C.Raise (ex, _) =>
        C.Raise (stripCoreSpansExp ex, C.noSpan)
    | C.RaiseContinuable (ex, _) =>
        C.RaiseContinuable (stripCoreSpansExp ex, C.noSpan)
    | other => C.mapChildren stripCoreSpansExp other

  fun stripCoreSpansProg ({globals, init} : C.program) : C.program =
    {globals = globals, init = stripCoreSpansExp init}

  (* ---- Enum and primitive codecs ---- *)

  fun stdCode (s : D.std) : int =
    case s of
      D.Ieee1178 => 0
    | D.R4rs => 1
    | D.R5rs => 2
    | D.R6rs => 3
    | D.R7rsSmall => 4

  fun stdOf (c : int) : D.std =
    case c of
      0 => D.Ieee1178
    | 1 => D.R4rs
    | 2 => D.R5rs
    | 3 => D.R6rs
    | 4 => D.R7rsSmall
    | _ => raise Bad ("unknown Scheme standard code " ^ Int.toString c)

  fun phasingCode (p : D.phasing) : int =
    case p of
      D.Explicit => 0
    | D.Implicit => 1

  fun phasingOf (c : int) : D.phasing =
    case c of
      0 => D.Explicit
    | 1 => D.Implicit
    | _ => raise Bad ("unknown phasing mode code " ^ Int.toString c)

  fun wLibName (w : P.writer, nm : Lib.lib_name) : unit =
    P.list P.string (w, nm)

  fun rLibName (r : P.reader) : Lib.lib_name =
    P.rlist P.rstring r

  fun wVersionOpt (w : P.writer, vOpt : Lib.version option) : unit =
    P.option (P.list P.int) (w, vOpt)

  fun rVersionOpt (r : P.reader) : Lib.version option =
    P.roption (P.rlist P.rint) r

  fun wLibRef (w : P.writer, {libPath, name} : C.lib_ref) : unit =
    (P.list P.string (w, libPath); P.string (w, name))

  fun rLibRef (r : P.reader) : C.lib_ref =
    let val lp = P.rlist P.rstring r in
      {libPath = lp, name = P.rstring r}
    end

  fun wPrimArity (w : P.writer, ar : C.prim_arity) : unit =
    case ar of
      C.PrimExact n => (P.int (w, 0); P.int (w, n))
    | C.PrimRange (lo, hi) => (P.int (w, 1); P.int (w, lo); P.int (w, hi))
    | C.PrimAtLeast n => (P.int (w, 2); P.int (w, n))

  fun rPrimArity (r : P.reader) : C.prim_arity =
    case P.rint r of
      0 => C.PrimExact (P.rint r)
    | 1 =>
        let val lo = P.rint r in
          C.PrimRange (lo, P.rint r)
        end
    | 2 => C.PrimAtLeast (P.rint r)
    | c => raise Bad ("unknown prim_arity tag " ^ Int.toString c)

  fun wArity (w : P.writer, ar : C.arity) : unit =
    case ar of
      C.Fixed n => (P.int (w, 0); P.int (w, n))
    | C.AtLeast n => (P.int (w, 1); P.int (w, n))

  fun rArity (r : P.reader) : C.arity =
    case P.rint r of
      0 => C.Fixed (P.rint r)
    | 1 => C.AtLeast (P.rint r)
    | c => raise Bad ("unknown arity tag " ^ Int.toString c)

  fun wScopes (w : P.writer, scs : Sc.t) : unit =
    P.list P.int (w, Sc.toList scs)

  fun rScopes (r : P.reader) : Sc.t =
    Sc.fromList (P.rlist P.rint r)

  (* ---- Binary ScmCore codec (fast, span-stripped) ---- *)

  val smallIntMin : IntInf.int = IntInf.fromInt ~268435456
  val smallIntMax : IntInf.int = IntInf.fromInt 268435455

  fun wIntInf (w : P.writer, n : IntInf.int) : unit =
    if IntInf.>= (n, smallIntMin) andalso IntInf.<= (n, smallIntMax) then
      (P.byte (w, 0); P.int (w, IntInf.toInt n))
    else
      (P.byte (w, 1); P.string (w, IntInf.toString n))

  fun rIntInf (r : P.reader) : IntInf.int =
    case P.rbyte r of
      0 => IntInf.fromInt (P.rint r)
    | 1 =>
        let val s = P.rstring r in
          case IntInf.fromString s of
            SOME n => n
          | NONE => raise Bad ("corrupt IntInf in binary core: " ^ s)
        end
    | t => raise Bad ("unknown IntInf tag in binary core: " ^ Int.toString t)

  fun wFloat64 (w : P.writer, x : real) : unit =
    P.bytes (w, Byte.bytesToString (PackRealBig.toBytes x))

  fun rFloat64 (r : P.reader) : real =
    PackRealBig.fromBytes (Byte.stringToBytes (P.rbytes (r, 8)))

  fun wVector (f : P.writer * 'a -> unit) (w : P.writer, v : 'a vector) : unit =
    (P.nat (w, Vector.length v); Vector.app (fn x => f (w, x)) v)

  fun rVector (f : P.reader -> 'a) (r : P.reader) : 'a vector =
    let val n = P.rnat r in
      Vector.tabulate (n, fn _ => f r)
    end

  fun wConstDatum (w : P.writer, d : C.const_datum) : unit =
    case d of
      C.CNull => P.byte (w, 0)
    | C.CBool b => (P.byte (w, 1); P.bool (w, b))
    | C.CVoid => P.byte (w, 2)
    | C.CEof => P.byte (w, 3)
    | C.CChar cp => (P.byte (w, 4); P.int (w, cp))
    | C.CSym s => (P.byte (w, 5); P.string (w, s))
    | C.CStr s => (P.byte (w, 6); P.string (w, s))
    | C.CBytes bv => (P.byte (w, 7); P.string (w, Byte.bytesToString bv))
    | C.CInt z => (P.byte (w, 8); wIntInf (w, z))
    | C.CRat (a, b) => (P.byte (w, 9); wIntInf (w, a); wIntInf (w, b))
    | C.CFlo x => (P.byte (w, 10); wFloat64 (w, x))
    | C.CComp (re, im) => (P.byte (w, 11); wConstDatum (w, re); wConstDatum (w, im))
    | C.CPair (a, b) => (P.byte (w, 12); wConstDatum (w, a); wConstDatum (w, b))
    | C.CVec v => (P.byte (w, 13); wVector wConstDatum (w, v))
    | C.CGraph {root, nodes} => (P.byte (w, 14); P.int (w, root); wVector wGraphNode (w, nodes))

  and wGraphNode (w : P.writer, gn : C.graph_node) : unit =
    case gn of
      C.GAtom d => (P.byte (w, 0); wConstDatum (w, d))
    | C.GPair (a, b) => (P.byte (w, 1); P.int (w, a); P.int (w, b))
    | C.GVec v => (P.byte (w, 2); wVector P.int (w, v))

  fun rConstDatum (r : P.reader) : C.const_datum =
    case P.rbyte r of
      0 => C.CNull
    | 1 => C.CBool (P.rbool r)
    | 2 => C.CVoid
    | 3 => C.CEof
    | 4 => C.CChar (P.rint r)
    | 5 => C.CSym (P.rstring r)
    | 6 => C.CStr (P.rstring r)
    | 7 => C.CBytes (Byte.stringToBytes (P.rstring r))
    | 8 => C.CInt (rIntInf r)
    | 9 => let val a = rIntInf r in C.CRat (a, rIntInf r) end
    | 10 => C.CFlo (rFloat64 r)
    | 11 => let val re = rConstDatum r in C.CComp (re, rConstDatum r) end
    | 12 => let val a = rConstDatum r in C.CPair (a, rConstDatum r) end
    | 13 => C.CVec (rVector rConstDatum r)
    | 14 => let val root = P.rint r in C.CGraph {root = root, nodes = rVector rGraphNode r} end
    | t => raise Bad ("unknown const_datum tag " ^ Int.toString t)

  and rGraphNode (r : P.reader) : C.graph_node =
    case P.rbyte r of
      0 => C.GAtom (rConstDatum r)
    | 1 => let val a = P.rint r in C.GPair (a, P.rint r) end
    | 2 => C.GVec (rVector P.rint r)
    | t => raise Bad ("unknown graph_node tag " ^ Int.toString t)

  fun wCoreExp (w : P.writer, e : C.core_exp) : unit =
    case e of
      C.Lit d => (P.byte (w, 0); wConstDatum (w, d))
    | C.Var v => (P.byte (w, 1); P.int (w, v))
    | C.Global (lr, slot) => (P.byte (w, 2); wLibRef (w, lr); P.int (w, slot))
    | C.SetVar (v, rhs) => (P.byte (w, 3); P.int (w, v); wCoreExp (w, rhs))
    | C.SetGlobal (lr, slot, rhs) => (P.byte (w, 4); wLibRef (w, lr); P.int (w, slot); wCoreExp (w, rhs))
    | C.Lam {id, name, clauses, ...} =>
        (P.byte (w, 5);
         P.int (w, id);
         P.option P.string (w, name);
         P.list (fn (w, (ar, ps, b)) => (wArity (w, ar); P.list P.int (w, ps); wCoreExp (w, b))) (w, clauses))
    | C.App (f, args, _) => (P.byte (w, 6); wCoreExp (w, f); P.list wCoreExp (w, args))
    | C.If (c, t, f) => (P.byte (w, 7); wCoreExp (w, c); wCoreExp (w, t); wCoreExp (w, f))
    | C.Begin es => (P.byte (w, 8); P.list wCoreExp (w, es))
    | C.Let (bs, body) =>
        (P.byte (w, 9);
         P.list (fn (w, (v, r)) => (P.int (w, v); wCoreExp (w, r))) (w, bs);
         wCoreExp (w, body))
    | C.LetrecStar (bs, body) =>
        (P.byte (w, 10);
         P.list (fn (w, (v, r)) => (P.int (w, v); wCoreExp (w, r))) (w, bs);
         wCoreExp (w, body))
    | C.PrimOp (nm, args, _) => (P.byte (w, 11); P.string (w, nm); P.list wCoreExp (w, args))
    | C.CallCC (f, _) => (P.byte (w, 12); wCoreExp (w, f))
    | C.Values es => (P.byte (w, 13); P.list wCoreExp (w, es))
    | C.CallWithValues (p, c, _) => (P.byte (w, 14); wCoreExp (w, p); wCoreExp (w, c))
    | C.DynamicWind (b, t, a, _) => (P.byte (w, 15); wCoreExp (w, b); wCoreExp (w, t); wCoreExp (w, a))
    | C.WithExnHandler (h, t, _) => (P.byte (w, 16); wCoreExp (w, h); wCoreExp (w, t))
    | C.Raise (ex, _) => (P.byte (w, 17); wCoreExp (w, ex))
    | C.RaiseContinuable (ex, _) => (P.byte (w, 18); wCoreExp (w, ex))

  fun rCoreExp (r : P.reader) : C.core_exp =
    case P.rbyte r of
      0 => C.Lit (rConstDatum r)
    | 1 => C.Var (P.rint r)
    | 2 => let val lr = rLibRef r in C.Global (lr, P.rint r) end
    | 3 => let val v = P.rint r in C.SetVar (v, rCoreExp r) end
    | 4 => let val lr = rLibRef r val sl = P.rint r in C.SetGlobal (lr, sl, rCoreExp r) end
    | 5 =>
        let
          val id = P.rint r
          val name = P.roption P.rstring r
          val clauses =
            P.rlist (fn r =>
              let val ar = rArity r val ps = P.rlist P.rint r in (ar, ps, rCoreExp r) end) r
        in
          C.Lam {id = id, name = name, clauses = clauses, span = C.noSpan}
        end
    | 6 => let val f = rCoreExp r in C.App (f, P.rlist rCoreExp r, C.noSpan) end
    | 7 => let val c = rCoreExp r val t = rCoreExp r in C.If (c, t, rCoreExp r) end
    | 8 => C.Begin (P.rlist rCoreExp r)
    | 9 =>
        let
          val bs = P.rlist (fn r => let val v = P.rint r in (v, rCoreExp r) end) r
        in
          C.Let (bs, rCoreExp r)
        end
    | 10 =>
        let
          val bs = P.rlist (fn r => let val v = P.rint r in (v, rCoreExp r) end) r
        in
          C.LetrecStar (bs, rCoreExp r)
        end
    | 11 => let val nm = P.rstring r in C.PrimOp (nm, P.rlist rCoreExp r, C.noSpan) end
    | 12 => C.CallCC (rCoreExp r, C.noSpan)
    | 13 => C.Values (P.rlist rCoreExp r)
    | 14 => let val p = rCoreExp r in C.CallWithValues (p, rCoreExp r, C.noSpan) end
    | 15 => let val b = rCoreExp r val t = rCoreExp r in C.DynamicWind (b, t, rCoreExp r, C.noSpan) end
    | 16 => let val h = rCoreExp r in C.WithExnHandler (h, rCoreExp r, C.noSpan) end
    | 17 => C.Raise (rCoreExp r, C.noSpan)
    | 18 => C.RaiseContinuable (rCoreExp r, C.noSpan)
    | t => raise Bad ("unknown core_exp tag " ^ Int.toString t)

  fun wCoreProg (w : P.writer, {globals, init} : C.program) : unit =
    (P.list (fn (w, (lr, slot, nm)) => (wLibRef (w, lr); P.int (w, slot); P.string (w, nm))) (w, globals);
     wCoreExp (w, init))

  fun rCoreProg (r : P.reader) : C.program =
    let
      val globals = P.rlist (fn r => let val lr = rLibRef r val sl = P.rint r in (lr, sl, P.rstring r) end) r
      val init = rCoreExp r
    in
      {globals = globals, init = init}
    end

  fun encodeCore (prog : C.program) : string =
    let val w = P.writer () in
      P.string (w, "SCC1");
      wCoreProg (w, prog);
      P.contents w
    end

  fun decodeCore (bytes : string) : C.program =
    let
      val r = P.reader bytes
      val tag = P.rstring r
      val () = if tag = "SCC1" then () else raise Bad ("bad binary ScmCore header: " ^ tag)
      val prog = rCoreProg r
      val () = if P.atEnd r then () else raise Bad "trailing bytes in binary ScmCore"
    in
      prog
    end
    handle P.Bad msg => raise Bad msg
         | Subscript => raise Bad "truncated binary ScmCore"
         | Overflow => raise Bad "corrupt integer in binary ScmCore"

  fun wTarget (w : P.writer, tgt : Ex.exported_target) : unit =
    case tgt of
      Ex.ExpGlobal (lib, slot, orig) =>
        (P.int (w, 0); wLibRef (w, lib); P.int (w, slot); P.string (w, orig))
    | Ex.ExpPrim (nm, ar) =>
        (P.int (w, 1); P.string (w, nm); wPrimArity (w, ar))
    | Ex.ExpCore kw =>
        (P.int (w, 2); P.string (w, kw))
    | Ex.ExpMacro {id, isVarTrans, transformer, scopesUsed} =>
        (P.int (w, 3);
         P.int (w, id);
         P.bool (w, isVarTrans);
         wCoreProg (w, transformer);
         P.list wScopes (w, scopesUsed))

  fun rTarget (r : P.reader) : Ex.exported_target =
    case P.rint r of
      0 =>
        let
          val lib = rLibRef r
          val slot = P.rint r
          val orig = P.rstring r
        in
          Ex.ExpGlobal (lib, slot, orig)
        end
    | 1 =>
        let
          val nm = P.rstring r
          val ar = rPrimArity r
        in
          Ex.ExpPrim (nm, ar)
        end
    | 2 => Ex.ExpCore (P.rstring r)
    | 3 =>
        let
          val id = P.rint r
          val isVt = P.rbool r
          val prog = rCoreProg r
          val scs = P.rlist rScopes r
        in
          Ex.ExpMacro {
            id = id,
            isVarTrans = isVt,
            transformer = prog,
            scopesUsed = scs
          }
        end
    | c => raise Bad ("unknown exported_target tag " ^ Int.toString c)

  fun wExportedBinding (w : P.writer, {name, phase, scopes, target} : Ex.exported_binding) : unit =
    (P.string (w, name);
     P.int (w, phase);
     wScopes (w, scopes);
     wTarget (w, target))

  fun rExportedBinding (r : P.reader) : Ex.exported_binding =
    let
      val name = P.rstring r
      val phase = P.rint r
      val scopes = rScopes r
      val target = rTarget r
    in
      {name = name, phase = phase, scopes = scopes, target = target}
    end

  fun wGlobalInfo (w : P.writer, {lib, slot, internalName, externalName} : Lib.exported_global_info) : unit =
    (wLibRef (w, lib);
     P.int (w, slot);
     P.string (w, internalName);
     P.string (w, externalName))

  fun rGlobalInfo (r : P.reader) : Lib.exported_global_info =
    let
      val lib = rLibRef r
      val slot = P.rint r
      val intNm = P.rstring r
      val extNm = P.rstring r
    in
      {lib = lib, slot = slot, internalName = intNm, externalName = extNm}
    end

  fun wLinkKey (w : P.writer, {unit, number} : Link.key) : unit =
    (P.string (w, unit); P.int (w, number))

  fun rLinkKey (r : P.reader) : Link.key =
    let val u = P.rstring r in {unit = u, number = P.rint r} end

  fun wExportedProc (w : P.writer, p : ScmToMid.exported_proc) : unit =
    (wLibRef (w, #lib p);
     P.int (w, #slot p);
     wLinkKey (w, #cpsKey p);
     P.option wLinkKey (w, #directKey p);
     wArity (w, #arity p);
     P.bool (w, #contFree p);
     P.bool (w, #total p))

  fun rExportedProc (r : P.reader) : ScmToMid.exported_proc =
    let
      val lib = rLibRef r
      val slot = P.rint r
      val cpsKey = rLinkKey r
      val directKey = P.roption rLinkKey r
      val arity = rArity r
      val contFree = P.rbool r
      val total = P.rbool r
    in
      {lib = lib,
       slot = slot,
       cpsKey = cpsKey,
       directKey = directKey,
       arity = arity,
       contFree = contFree,
       total = total}
    end

  fun wExportedGlobal (w : P.writer, g : ScmToMid.exported_global) : unit =
    (wLibRef (w, #lib g);
     P.int (w, #slot g);
     wLinkKey (w, #key g))

  fun rExportedGlobal (r : P.reader) : ScmToMid.exported_global =
    let
      val lib = rLibRef r
      val slot = P.rint r
      val key = rLinkKey r
    in
      {lib = lib, slot = slot, key = key}
    end

  fun wOriginRow (w : P.writer, (k, (lnm, orig)) : origin_row) : unit =
    (P.string (w, k); wLibName (w, lnm); P.string (w, orig))

  fun rOriginRow (r : P.reader) : origin_row =
    let
      val k = P.rstring r
      val lnm = rLibName r
      val orig = P.rstring r
    in
      (k, (lnm, orig))
    end

  fun wIface (w : P.writer, iface : t) : unit =
    let val lib = #lib iface in
      wLibName (w, #name lib);
      wVersionOpt (w, #version lib);
      P.int (w, stdCode (#std lib));
      P.int (w, phasingCode (#phasing lib));
      P.bool (w, #isR6rs lib);
      P.list (fn (w, (dn, dv)) => (wLibName (w, dn); wVersionOpt (w, dv))) (w, #deps lib);
      P.list (fn (w, (dn, fp)) => (wLibName (w, dn); P.string (w, fp))) (w, #depFingerprints iface);
      P.list wExportedBinding (w, #exports lib);
      P.list wExportedBinding (w, #hiddenExports lib);
      P.list wGlobalInfo (w, #globals lib);
      P.list wOriginRow (w, #origins iface);
      P.bool (w, #evalReachable iface);
      P.list wExportedProc (w, #exportedProcs iface);
      P.list wExportedGlobal (w, #exportedGlobals iface)
    end

  fun rIface (r : P.reader) : t =
    let
      val name = rLibName r
      val version = rVersionOpt r
      val std = stdOf (P.rint r)
      val phasing = phasingOf (P.rint r)
      val isR6rs = P.rbool r
      val deps = P.rlist (fn r => let val dn = rLibName r in (dn, rVersionOpt r) end) r
      val depFps = P.rlist (fn r => let val dn = rLibName r in (dn, P.rstring r) end) r
      val exports = P.rlist rExportedBinding r
      val hiddenExports = P.rlist rExportedBinding r
      val globals = P.rlist rGlobalInfo r
      val origins = P.rlist rOriginRow r
      val evalReachable = P.rbool r
      val exportedProcs = P.rlist rExportedProc r
      val exportedGlobals = P.rlist rExportedGlobal r
      val lib : Lib.lib_iface = {
        name = name,
        version = version,
        std = std,
        phasing = phasing,
        deps = deps,
        exports = exports,
        hiddenExports = hiddenExports,
        globals = globals,
        isR6rs = isR6rs
      }
    in
      {lib = lib,
       evalReachable = evalReachable,
       depFingerprints = depFps,
       origins = origins,
       exportedProcs = exportedProcs,
       exportedGlobals = exportedGlobals}
    end

  fun encode (iface : t) : string =
    let val w = P.writer () in
      P.string (w, "SCI2");
      wIface (w, iface);
      P.contents w
    end

  fun decode (bytes : string) : t =
    let
      val r = P.reader bytes
      val tag = P.rstring r
      val () = if tag = "SCI2" then () else raise Bad ("bad interface header: " ^ tag)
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
      P.string (w, "SCIL2");
      P.list wIface (w, ifaces);
      P.contents w
    end

  fun decodeList (bytes : string) : t list =
    let
      val r = P.reader bytes
      val tag = P.rstring r
      val () = if tag = "SCIL2" then () else raise Bad ("bad interface list header: " ^ tag)
      val ifaces = P.rlist rIface r
      val () = if P.atEnd r then () else raise Bad "trailing bytes in interface list"
    in
      ifaces
    end
    handle P.Bad msg => raise Bad msg
         | Subscript => raise Bad "truncated interface list"
         | Overflow => raise Bad "corrupt integer in interface list"

  fun fingerprint (iface : t) : string =
    P.hash (encode {
      lib = #lib iface,
      evalReachable = #evalReachable iface,
      depFingerprints = #depFingerprints iface,
      origins = #origins iface,
      exportedProcs = [],
      exportedGlobals = []
    })

  (* ---- Standalone codecs for link symbols & exported procs/globals ---- *)

  fun encodeExportedProcs (ps : ScmToMid.exported_proc list) : string =
    let val w = P.writer () in
      P.string (w, "SCEP1");
      P.list wExportedProc (w, ps);
      P.contents w
    end

  fun decodeExportedProcs (bytes : string) : ScmToMid.exported_proc list =
    let
      val r = P.reader bytes
      val tag = P.rstring r
      val () = if tag = "SCEP1" then () else raise Bad ("bad exported_proc header: " ^ tag)
      val ps = P.rlist rExportedProc r
      val () = if P.atEnd r then () else raise Bad "trailing bytes in exported_proc list"
    in
      ps
    end
    handle P.Bad msg => raise Bad msg
         | Subscript => raise Bad "truncated exported_proc list"
         | Overflow => raise Bad "corrupt integer in exported_proc list"

  fun encodeExportedGlobals (gs : ScmToMid.exported_global list) : string =
    let val w = P.writer () in
      P.string (w, "SCEG1");
      P.list wExportedGlobal (w, gs);
      P.contents w
    end

  fun decodeExportedGlobals (bytes : string) : ScmToMid.exported_global list =
    let
      val r = P.reader bytes
      val tag = P.rstring r
      val () = if tag = "SCEG1" then () else raise Bad ("bad exported_global header: " ^ tag)
      val gs = P.rlist rExportedGlobal r
      val () = if P.atEnd r then () else raise Bad "trailing bytes in exported_global list"
    in
      gs
    end
    handle P.Bad msg => raise Bad msg
         | Subscript => raise Bad "truncated exported_global list"
         | Overflow => raise Bad "corrupt integer in exported_global list"

  fun encodeCodeMeta ({procs, globals, evalReachable} : code_meta) : string =
    let val w = P.writer () in
      P.string (w, "SCM1");
      P.list wExportedProc (w, procs);
      P.list wExportedGlobal (w, globals);
      P.bool (w, evalReachable);
      P.contents w
    end

  fun decodeCodeMeta (bytes : string) : code_meta =
    let
      val r = P.reader bytes
      val tag = P.rstring r
      val () = if tag = "SCM1" then () else raise Bad ("bad code_meta header: " ^ tag)
      val procs = P.rlist rExportedProc r
      val globals = P.rlist rExportedGlobal r
      val evalReachable = P.rbool r
      val () = if P.atEnd r then () else raise Bad "trailing bytes in code_meta"
    in
      {procs = procs, globals = globals, evalReachable = evalReachable}
    end
    handle P.Bad msg => raise Bad msg
         | Subscript => raise Bad "truncated code_meta"
         | Overflow => raise Bad "corrupt integer in code_meta"

  fun encodeStdlibUnitBytes ({iface, usages, coreBytes} : {iface : t, usages : (string * string) list, coreBytes : string}) : string =
    let
      val w = P.writer ()
      val coreHash = P.hash coreBytes
    in
      P.string (w, "SCB2");
      wIface (w, iface);
      P.list (fn (w, (k, v)) => (P.string (w, k); P.string (w, v))) (w, usages);
      P.string (w, coreHash);
      P.string (w, coreBytes);
      P.contents w
    end

  fun encodeStdlibUnit ({iface, usages, core} : stdlib_unit) : string =
    encodeStdlibUnitBytes {iface = iface, usages = usages, coreBytes = encodeCore core}

  fun decodeStdlibMeta (bytes : string) : stdlib_meta =
    let
      val r = P.reader bytes
      val tag = P.rstring r
    in
      if tag = "SCB2" then
        let
          val iface = rIface r
          val usages = P.rlist (fn r => let val k = P.rstring r in (k, P.rstring r) end) r
          val coreHash = P.rstring r
        in
          {iface = iface, usages = usages, coreHash = coreHash}
        end
      else if tag = "SCB1" then
        let
          val iface = rIface r
          val usages = P.rlist (fn r => let val k = P.rstring r in (k, P.rstring r) end) r
          val coreBytes = P.rstring r
          val () = if P.atEnd r then () else raise Bad "trailing bytes in stdlib unit"
        in
          {iface = iface, usages = usages, coreHash = P.hash coreBytes}
        end
      else raise Bad ("bad stdlib unit header: " ^ tag)
    end
    handle P.Bad msg => raise Bad msg
         | Subscript => raise Bad "truncated stdlib unit"
         | Overflow => raise Bad "corrupt integer in stdlib unit"

  fun decodeStdlibHeader (bytes : string) : stdlib_header =
    let
      val r = P.reader bytes
      val tag = P.rstring r
    in
      if tag = "SCB2" then
        let
          val iface = rIface r
          val usages = P.rlist (fn r => let val k = P.rstring r in (k, P.rstring r) end) r
          val coreHash = P.rstring r
          val coreBytes = P.rstring r
          val () = if P.atEnd r then () else raise Bad "trailing bytes in stdlib unit"
        in
          {iface = iface, usages = usages, coreHash = coreHash, coreBytes = coreBytes}
        end
      else if tag = "SCB1" then
        let
          val iface = rIface r
          val usages = P.rlist (fn r => let val k = P.rstring r in (k, P.rstring r) end) r
          val coreBytes = P.rstring r
          val () = if P.atEnd r then () else raise Bad "trailing bytes in stdlib unit"
        in
          {iface = iface, usages = usages, coreHash = P.hash coreBytes, coreBytes = coreBytes}
        end
      else raise Bad ("bad stdlib unit header: " ^ tag)
    end
    handle P.Bad msg => raise Bad msg
         | Subscript => raise Bad "truncated stdlib unit"
         | Overflow => raise Bad "corrupt integer in stdlib unit"

  fun decodeStdlibUnit (bytes : string) : stdlib_unit =
    let val {iface, usages, coreHash = _, coreBytes} = decodeStdlibHeader bytes in
      {iface = iface, usages = usages, core = decodeCore coreBytes}
    end

  (* ---- Diagnostic formatting ---- *)

  fun show (iface : t) : string =
    let
      val lib = #lib iface
      val fp = fingerprint iface
      val verStr =
        case #version lib of
          NONE => ""
        | SOME v => " " ^ Lib.versionToString v
      val phStr =
        case #phasing lib of
          D.Explicit => "explicit"
        | D.Implicit => "implicit"
      val head =
        "library " ^ Lib.libNameToString (#name lib) ^ verStr
        ^ " (" ^ D.stdName (#std lib) ^ ", " ^ phStr
        ^ (if #evalReachable iface then ", eval" else "")
        ^ ") " ^ fp ^ "\n"
      fun fmtTarget (Ex.ExpGlobal (lr, slot, orig)) =
            "global " ^ C.libRefToString lr ^ "#" ^ Int.toString slot ^ " (" ^ orig ^ ")"
        | fmtTarget (Ex.ExpPrim (nm, _)) = "prim " ^ nm
        | fmtTarget (Ex.ExpCore kw) = "core " ^ kw
        | fmtTarget (Ex.ExpMacro {id, isVarTrans, ...}) =
            (if isVarTrans then "var-macro#" else "macro#") ^ Int.toString id
      val exps =
        String.concat
          (List.map
             (fn b =>
                "  export " ^ #name b ^ " @phase=" ^ Int.toString (#phase b)
                ^ " scopes=" ^ Sc.toString (#scopes b) ^ " -> " ^ fmtTarget (#target b) ^ "\n")
             (#exports lib))
      val deps =
        String.concat
          (List.map
             (fn (dn, dfp) => "  depends " ^ Lib.libNameToString dn ^ " " ^ dfp ^ "\n")
             (#depFingerprints iface))
    in
      head ^ exps ^ deps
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
