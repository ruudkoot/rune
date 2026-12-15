(* Scheme library interface codec, fingerprinting, and diagnostic formatting
   for separate compilation (docs/plans/language/scheme.md, M24).

   Encodes and decodes `ScmIface.t` values deterministically via `Pickle`
   (header `"SCI1"`) with source spans stripped so interface bytes and
   fingerprints are path-independent and reproducible across machines and
   snapshots. Serializes Flatt integer `ScmScopes.t` sets, flat phase-indexed
   binding rows, `ScmCoreText` transformer definitions, exported link keys
   (`ScmToMid.exported_proc` and `ScmToMid.exported_global`), eval-reachability,
   origin metadata, and dependency fingerprints. *)
structure ScmIface =
struct
  structure P = Pickle
  structure D = ScmDialect
  structure Sc = ScmScopes
  structure C = ScmCore
  structure CT = ScmCoreText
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
         P.string (w, CT.show (stripCoreSpansProg transformer));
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
          val txt = P.rstring r
          val prog =
            CT.parse txt
            handle CT.ParseError (_, msg) => raise Bad ("corrupt macro transformer: " ^ msg)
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
      P.string (w, "SCI1");
      wIface (w, iface);
      P.contents w
    end

  fun decode (bytes : string) : t =
    let
      val r = P.reader bytes
      val tag = P.rstring r
      val () = if tag = "SCI1" then () else raise Bad ("bad interface header: " ^ tag)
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
      P.string (w, "SCIL1");
      P.list wIface (w, ifaces);
      P.contents w
    end

  fun decodeList (bytes : string) : t list =
    let
      val r = P.reader bytes
      val tag = P.rstring r
      val () = if tag = "SCIL1" then () else raise Bad ("bad interface list header: " ^ tag)
      val ifaces = P.rlist rIface r
      val () = if P.atEnd r then () else raise Bad "trailing bytes in interface list"
    in
      ifaces
    end
    handle P.Bad msg => raise Bad msg
         | Subscript => raise Bad "truncated interface list"
         | Overflow => raise Bad "corrupt integer in interface list"

  fun fingerprint (iface : t) : string =
    P.hash (encode iface)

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
