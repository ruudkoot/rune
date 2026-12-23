(* Prolog module interface codec, fingerprinting, and diagnostic formatting
   for separate compilation (docs/plans/language/prolog.md, M15).

   Encodes and decodes `PlModule.iface` values deterministically via `Pickle`
   with source spans stripped so interface bytes and fingerprints are
   path-independent and reproducible across machines and snapshots. *)
structure RprologIface =
struct
  structure P = Pickle
  structure M = PlModule
  structure O = PlOp

  exception Bad of string

  fun fixityCode (f : O.fixity) : int =
    case f of
      O.FX => 0
    | O.FY => 1
    | O.XF => 2
    | O.YF => 3
    | O.XFX => 4
    | O.XFY => 5
    | O.YFX => 6

  fun fixityOf (c : int) : O.fixity =
    case c of
      0 => O.FX
    | 1 => O.FY
    | 2 => O.XF
    | 3 => O.YF
    | 4 => O.XFX
    | 5 => O.XFY
    | 6 => O.YFX
    | _ => raise Bad ("unknown operator fixity code " ^ Int.toString c)

  fun modeCode (m : M.module_mode) : int =
    case m of
      M.Iso13211_2 => 0
    | M.Quintus => 1

  fun modeOf (c : int) : M.module_mode =
    case c of
      0 => M.Iso13211_2
    | 1 => M.Quintus
    | _ => raise Bad ("unknown module mode code " ^ Int.toString c)

  fun wMetaArg (w : P.writer, a : M.meta_arg) : unit =
    case a of
      M.MetaGoal n => (P.int (w, 0); P.int (w, n))
    | M.MetaColon => P.int (w, 1)
    | M.MetaDcg => P.int (w, 2)
    | M.MetaExistential => P.int (w, 3)
    | M.MetaNormal => P.int (w, 4)

  fun rMetaArg (r : P.reader) : M.meta_arg =
    case P.rint r of
      0 => M.MetaGoal (P.rint r)
    | 1 => M.MetaColon
    | 2 => M.MetaDcg
    | 3 => M.MetaExistential
    | 4 => M.MetaNormal
    | c => raise Bad ("unknown meta_arg tag " ^ Int.toString c)

  fun wPi (w : P.writer, {name, arity} : M.pi) : unit =
    (P.string (w, name); P.int (w, arity))

  fun rPi (r : P.reader) : M.pi =
    let val name = P.rstring r in {name = name, arity = P.rint r} end

  fun wQualPi (w : P.writer, {module, name, arity} : M.qual_pi) : unit =
    (P.string (w, module); P.string (w, name); P.int (w, arity))

  fun rQualPi (r : P.reader) : M.qual_pi =
    let
      val module = P.rstring r
      val name = P.rstring r
    in
      {module = module, name = name, arity = P.rint r}
    end

  fun wOpEntry (w : P.writer, {priority, fixity, name} : O.entry) : unit =
    (P.int (w, priority); P.int (w, fixityCode fixity); P.string (w, name))

  fun rOpEntry (r : P.reader) : O.entry =
    let
      val prio = P.rint r
      val fix = fixityOf (P.rint r)
      val name = P.rstring r
    in
      {priority = prio, fixity = fix, name = name}
    end

  fun wMetaSpec (w : P.writer, {name, arity, args, ...} : M.meta_spec) : unit =
    (P.string (w, name); P.int (w, arity); P.list wMetaArg (w, args))

  fun rMetaSpec (r : P.reader) : M.meta_spec =
    let
      val name = P.rstring r
      val arity = P.rint r
      val args = P.rlist rMetaArg r
    in
      {name = name, arity = arity, args = args, span = PlSource.noSpan}
    end

  fun wIface (w : P.writer, iface : M.iface) : unit =
    (P.string (w, #name iface);
     P.int (w, modeCode (#mode iface));
     P.list (fn (w, (p, q)) => (wPi (w, p); wQualPi (w, q))) (w, #exportedPreds iface);
     P.list wOpEntry (w, #exportedOps iface);
     P.list wMetaSpec (w, #exportedMeta iface);
     P.list P.string (w, #dependencies iface))

  fun rIface (r : P.reader) : M.iface =
    let
      val name = P.rstring r
      val mode = modeOf (P.rint r)
      val preds = P.rlist (fn r => let val p = rPi r in (p, rQualPi r) end) r
      val ops = P.rlist rOpEntry r
      val metas = P.rlist rMetaSpec r
      val deps = P.rlist P.rstring r
    in
      {name = name,
       mode = mode,
       exportedPreds = preds,
       exportedOps = ops,
       exportedMeta = metas,
       dependencies = deps}
    end

  fun encode (iface : M.iface) : string =
    let val w = P.writer () in
      P.string (w, "PLI1");
      wIface (w, iface);
      P.contents w
    end

  fun decode (bytes : string) : M.iface =
    let
      val r = P.reader bytes
      val tag = P.rstring r
      val () = if tag = "PLI1" then () else raise Bad ("bad interface header: " ^ tag)
      val iface = rIface r
      val () = if P.atEnd r then () else raise Bad "trailing bytes in interface"
    in
      iface
    end
    handle P.Bad msg => raise Bad msg
         | Subscript => raise Bad "truncated interface"
         | Overflow => raise Bad "corrupt integer in interface"

  fun encodeList (ifaces : M.iface list) : string =
    let val w = P.writer () in
      P.string (w, "PLIL1");
      P.list wIface (w, ifaces);
      P.contents w
    end

  fun decodeList (bytes : string) : M.iface list =
    let
      val r = P.reader bytes
      val tag = P.rstring r
      val () = if tag = "PLIL1" then () else raise Bad ("bad interface list header: " ^ tag)
      val ifaces = P.rlist rIface r
      val () = if P.atEnd r then () else raise Bad "trailing bytes in interface list"
    in
      ifaces
    end
    handle P.Bad msg => raise Bad msg
         | Subscript => raise Bad "truncated interface list"
         | Overflow => raise Bad "corrupt integer in interface list"

  fun fingerprint (iface : M.iface) : string =
    P.hash (encode iface)

  fun metaArgToString (a : M.meta_arg) : string =
    case a of
      M.MetaGoal n => Int.toString n
    | M.MetaColon => ":"
    | M.MetaDcg => "//"
    | M.MetaExistential => "^"
    | M.MetaNormal => "?"

  fun show (iface : M.iface) : string =
    let
      val fp = fingerprint iface
      val modeStr =
        case #mode iface of
          M.Iso13211_2 => "iso"
        | M.Quintus => "quintus"
      val head = "module " ^ #name iface ^ " (" ^ modeStr ^ ") " ^ fp ^ "\n"
      val preds =
        String.concat
          (List.map
             (fn ({name, arity}, orig : M.qual_pi) =>
                let
                  val localS = name ^ "/" ^ Int.toString arity
                  val origS = #module orig ^ ":" ^ #name orig ^ "/" ^ Int.toString (#arity orig)
                in
                  "  export " ^ localS
                  ^ (if #module orig = #name iface andalso #name orig = name then "" else " = " ^ origS)
                  ^ "\n"
                end)
             (#exportedPreds iface))
      val ops =
        String.concat
          (List.map
             (fn {priority, fixity, name} =>
                "  op " ^ Int.toString priority ^ " " ^ O.fixityToString fixity ^ " " ^ name ^ "\n")
             (#exportedOps iface))
      val metas =
        String.concat
          (List.map
             (fn {name, args, ...} =>
                "  meta_predicate " ^ name ^ "(" ^ String.concatWith ", " (List.map metaArgToString args) ^ ")\n")
             (#exportedMeta iface))
      val deps =
        String.concat (List.map (fn d => "  depends " ^ d ^ "\n") (#dependencies iface))
    in
      head ^ preds ^ ops ^ metas ^ deps
    end

  fun showUsages (unitName : string, usages : (string * string) list) : string =
    let
      val head = "unit " ^ unitName ^ "\n"
      val body =
        String.concat (List.map (fn (k, v) => "  " ^ k ^ " = " ^ v ^ "\n") usages)
    in
      head ^ body
    end

  (* Encode/decode a list of `Wam.pi` values deterministically for unit metadata. *)
  fun encodePiList (pis : Wam.pi list) : string =
    let val w = P.writer () in
      P.string (w, "PLPI1");
      P.list (fn (w, {module, name, arity} : Wam.pi) =>
                (P.string (w, module); P.string (w, name); P.int (w, arity)))
             (w, pis);
      P.contents w
    end

  fun decodePiList (bytes : string) : Wam.pi list =
    let
      val r = P.reader bytes
      val tag = P.rstring r
      val () = if tag = "PLPI1" then () else raise Bad ("bad PI list header: " ^ tag)
      val pis = P.rlist (fn r =>
                  let
                    val module = P.rstring r
                    val name = P.rstring r
                    val arity = P.rint r
                  in
                    {module = module, name = name, arity = arity}
                  end) r
      val () = if P.atEnd r then () else raise Bad "trailing bytes in PI list"
    in
      pis
    end
    handle P.Bad msg => raise Bad msg
         | Subscript => raise Bad "truncated PI list"
         | Overflow => raise Bad "corrupt integer in PI list"

  (* Encode/decode `WamToMid.exported_proc` metadata for compiled units. *)
  fun detCode (d : Wam.det) : int =
    case d of
      Wam.Det => 0
    | Wam.Semidet => 1
    | Wam.Multi => 2
    | Wam.Nondet => 3

  fun detOf (c : int) : Wam.det =
    case c of
      0 => Wam.Det
    | 1 => Wam.Semidet
    | 2 => Wam.Multi
    | 3 => Wam.Nondet
    | _ => raise Bad ("unknown det code " ^ Int.toString c)

  fun wLinkKey (w : P.writer, {unit, number} : Link.key) : unit =
    (P.string (w, unit); P.int (w, number))

  fun rLinkKey (r : P.reader) : Link.key =
    let val u = P.rstring r in {unit = u, number = P.rint r} end

  fun encodeExportedProcs (ps : WamToMid.exported_proc list) : string =
    let val w = P.writer () in
      P.string (w, "PLEP1");
      P.list (fn (w, {pi = {module, name, arity}, cpsKey, directKey, det}) =>
                (P.string (w, module);
                 P.string (w, name);
                 P.int (w, arity);
                 wLinkKey (w, cpsKey);
                 (case directKey of
                    NONE => P.int (w, 0)
                  | SOME dk => (P.int (w, 1); wLinkKey (w, dk)));
                 P.int (w, detCode det)))
             (w, ps);
      P.contents w
    end

  fun decodeExportedProcs (bytes : string) : WamToMid.exported_proc list =
    let
      val r = P.reader bytes
      val tag = P.rstring r
      val () = if tag = "PLEP1" then () else raise Bad ("bad exported_proc header: " ^ tag)
      val ps =
        P.rlist (fn r =>
          let
            val module = P.rstring r
            val name = P.rstring r
            val arity = P.rint r
            val cpsKey = rLinkKey r
            val directKey =
              case P.rint r of
                0 => NONE
              | 1 => SOME (rLinkKey r)
              | c => raise Bad ("bad directKey tag " ^ Int.toString c)
            val det = detOf (P.rint r)
          in
            {pi = {module = module, name = name, arity = arity},
             cpsKey = cpsKey,
             directKey = directKey,
             det = det}
          end) r
      val () = if P.atEnd r then () else raise Bad "trailing bytes in exported_proc list"
    in
      ps
    end
    handle P.Bad msg => raise Bad msg
         | Subscript => raise Bad "truncated exported_proc list"
         | Overflow => raise Bad "corrupt integer in exported_proc list"

  (* ---- Binary WAM-lite program codec (fast, deterministic) ---- *)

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
          | NONE => raise Bad ("corrupt IntInf in binary WAM: " ^ s)
        end
    | t => raise Bad ("unknown IntInf tag in binary WAM: " ^ Int.toString t)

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

  fun wWamPi (w : P.writer, {module, name, arity} : Wam.pi) : unit =
    (P.string (w, module); P.string (w, name); P.int (w, arity))

  fun rWamPi (r : P.reader) : Wam.pi =
    let
      val module = P.rstring r
      val name = P.rstring r
    in
      {module = module, name = name, arity = P.rint r}
    end

  fun wInstr (w : P.writer, ins : Wam.instr) : unit =
    case ins of
      Wam.GetVar (d, s) => (P.byte (w, 0); P.int (w, d); P.int (w, s))
    | Wam.GetVal (r1, r2) => (P.byte (w, 1); P.int (w, r1); P.int (w, r2))
    | Wam.GetAtom (a, r) => (P.byte (w, 2); P.int (w, a); P.int (w, r))
    | Wam.GetInt (z, r) => (P.byte (w, 3); wIntInf (w, z); P.int (w, r))
    | Wam.GetFloat (f, r) => (P.byte (w, 4); wFloat64 (w, f); P.int (w, r))
    | Wam.GetString (s, r) => (P.byte (w, 5); P.string (w, s); P.int (w, r))
    | Wam.GetRat (p, q, r) => (P.byte (w, 6); wIntInf (w, p); wIntInf (w, q); P.int (w, r))
    | Wam.GetList (s, h, t) => (P.byte (w, 7); P.int (w, s); P.int (w, h); P.int (w, t))
    | Wam.GetStr (fid, ar, s, args) =>
        (P.byte (w, 8); P.int (w, fid); P.int (w, ar); P.int (w, s); P.list P.int (w, args))
    | Wam.PutVar r => (P.byte (w, 9); P.int (w, r))
    | Wam.PutAtom (r, a) => (P.byte (w, 10); P.int (w, r); P.int (w, a))
    | Wam.PutInt (r, z) => (P.byte (w, 11); P.int (w, r); wIntInf (w, z))
    | Wam.PutFloat (r, f) => (P.byte (w, 12); P.int (w, r); wFloat64 (w, f))
    | Wam.PutString (r, s) => (P.byte (w, 13); P.int (w, r); P.string (w, s))
    | Wam.PutRat (r, p, q) => (P.byte (w, 14); P.int (w, r); wIntInf (w, p); wIntInf (w, q))
    | Wam.PutList (d, h, t) => (P.byte (w, 15); P.int (w, d); P.int (w, h); P.int (w, t))
    | Wam.PutStr (d, fid, args) =>
        (P.byte (w, 16); P.int (w, d); P.int (w, fid); P.list P.int (w, args))
    | Wam.PutDict (d, t, kvs) =>
        (P.byte (w, 17); P.int (w, d); P.int (w, t);
         P.list (fn (w, (k, v)) => (P.int (w, k); P.int (w, v))) (w, kvs))
    | Wam.SwitchOnTerm {arg, l_var, l_atom, l_int, l_float, l_list, l_str, l_other} =>
        (P.byte (w, 18); P.int (w, arg);
         P.option P.int (w, l_var); P.option P.int (w, l_atom);
         P.option P.int (w, l_int); P.option P.int (w, l_float);
         P.option P.int (w, l_list); P.option P.int (w, l_str);
         P.option P.int (w, l_other))
    | Wam.SwitchOnConst {arg, atoms, ints, default} =>
        (P.byte (w, 19); P.int (w, arg);
         P.list (fn (w, (a, l)) => (P.int (w, a); P.int (w, l))) (w, atoms);
         P.list (fn (w, (z, l)) => (wIntInf (w, z); P.int (w, l))) (w, ints);
         P.option P.int (w, default))
    | Wam.SwitchOnStruct {arg, table, default} =>
        (P.byte (w, 20); P.int (w, arg);
         P.list (fn (w, (f, l)) => (P.int (w, f); P.int (w, l))) (w, table);
         P.option P.int (w, default))
    | Wam.Try (b, a) => (P.byte (w, 21); P.int (w, b); P.int (w, a))
    | Wam.Retry (b, a) => (P.byte (w, 22); P.int (w, b); P.int (w, a))
    | Wam.Trust b => (P.byte (w, 23); P.int (w, b))
    | Wam.Jump t => (P.byte (w, 24); P.int (w, t))
    | Wam.GetLevel r => (P.byte (w, 25); P.int (w, r))
    | Wam.Cut r => (P.byte (w, 26); P.int (w, r))
    | Wam.NeckCut => P.byte (w, 27)
    | Wam.Call (pi, args, c) =>
        (P.byte (w, 28); wWamPi (w, pi); P.list P.int (w, args); P.int (w, c))
    | Wam.Execute (pi, args) =>
        (P.byte (w, 29); wWamPi (w, pi); P.list P.int (w, args))
    | Wam.Proceed => P.byte (w, 30)
    | Wam.Fail => P.byte (w, 31)
    | Wam.DirectCall (pi, args, res) =>
        (P.byte (w, 32); wWamPi (w, pi); P.list P.int (w, args); P.option P.int (w, res))
    | Wam.BranchBool (r, t, f) =>
        (P.byte (w, 33); P.int (w, r); P.int (w, t); P.int (w, f))
    | Wam.Catch (b, br, h) => (P.byte (w, 34); P.int (w, b); P.int (w, br); P.int (w, h))
    | Wam.Throw r => (P.byte (w, 35); P.int (w, r))
    | Wam.Reset (b, br, cr, a) =>
        (P.byte (w, 36); P.int (w, b); P.int (w, br); P.int (w, cr); P.int (w, a))
    | Wam.Shift r => (P.byte (w, 37); P.int (w, r))
    | Wam.Builtin (nm, args, dst) =>
        (P.byte (w, 38); P.string (w, nm); P.list P.int (w, args); P.option P.int (w, dst))
    | Wam.Span (file, line, col) =>
        (P.byte (w, 39); P.string (w, file); P.int (w, line); P.int (w, col))

  fun rInstr (r : P.reader) : Wam.instr =
    case P.rbyte r of
      0 => let val d = P.rint r in Wam.GetVar (d, P.rint r) end
    | 1 => let val r1 = P.rint r in Wam.GetVal (r1, P.rint r) end
    | 2 => let val a = P.rint r in Wam.GetAtom (a, P.rint r) end
    | 3 => let val z = rIntInf r in Wam.GetInt (z, P.rint r) end
    | 4 => let val f = rFloat64 r in Wam.GetFloat (f, P.rint r) end
    | 5 => let val s = P.rstring r in Wam.GetString (s, P.rint r) end
    | 6 => let val p = rIntInf r val q = rIntInf r in Wam.GetRat (p, q, P.rint r) end
    | 7 => let val s = P.rint r val h = P.rint r in Wam.GetList (s, h, P.rint r) end
    | 8 =>
        let val fid = P.rint r val ar = P.rint r val s = P.rint r in
          Wam.GetStr (fid, ar, s, P.rlist P.rint r)
        end
    | 9 => Wam.PutVar (P.rint r)
    | 10 => let val reg = P.rint r in Wam.PutAtom (reg, P.rint r) end
    | 11 => let val reg = P.rint r in Wam.PutInt (reg, rIntInf r) end
    | 12 => let val reg = P.rint r in Wam.PutFloat (reg, rFloat64 r) end
    | 13 => let val reg = P.rint r in Wam.PutString (reg, P.rstring r) end
    | 14 => let val reg = P.rint r val p = rIntInf r in Wam.PutRat (reg, p, rIntInf r) end
    | 15 => let val d = P.rint r val h = P.rint r in Wam.PutList (d, h, P.rint r) end
    | 16 => let val d = P.rint r val fid = P.rint r in Wam.PutStr (d, fid, P.rlist P.rint r) end
    | 17 =>
        let
          val d = P.rint r
          val t = P.rint r
          val kvs = P.rlist (fn r => let val k = P.rint r in (k, P.rint r) end) r
        in
          Wam.PutDict (d, t, kvs)
        end
    | 18 =>
        let
          val arg = P.rint r
          val l_var = P.roption P.rint r
          val l_atom = P.roption P.rint r
          val l_int = P.roption P.rint r
          val l_float = P.roption P.rint r
          val l_list = P.roption P.rint r
          val l_str = P.roption P.rint r
          val l_other = P.roption P.rint r
        in
          Wam.SwitchOnTerm {
            arg = arg, l_var = l_var, l_atom = l_atom, l_int = l_int,
            l_float = l_float, l_list = l_list, l_str = l_str, l_other = l_other
          }
        end
    | 19 =>
        let
          val arg = P.rint r
          val atoms = P.rlist (fn r => let val a = P.rint r in (a, P.rint r) end) r
          val ints = P.rlist (fn r => let val z = rIntInf r in (z, P.rint r) end) r
          val default = P.roption P.rint r
        in
          Wam.SwitchOnConst {arg = arg, atoms = atoms, ints = ints, default = default}
        end
    | 20 =>
        let
          val arg = P.rint r
          val table = P.rlist (fn r => let val f = P.rint r in (f, P.rint r) end) r
          val default = P.roption P.rint r
        in
          Wam.SwitchOnStruct {arg = arg, table = table, default = default}
        end
    | 21 => let val b = P.rint r in Wam.Try (b, P.rint r) end
    | 22 => let val b = P.rint r in Wam.Retry (b, P.rint r) end
    | 23 => Wam.Trust (P.rint r)
    | 24 => Wam.Jump (P.rint r)
    | 25 => Wam.GetLevel (P.rint r)
    | 26 => Wam.Cut (P.rint r)
    | 27 => Wam.NeckCut
    | 28 =>
        let val pi = rWamPi r val args = P.rlist P.rint r in
          Wam.Call (pi, args, P.rint r)
        end
    | 29 => let val pi = rWamPi r in Wam.Execute (pi, P.rlist P.rint r) end
    | 30 => Wam.Proceed
    | 31 => Wam.Fail
    | 32 =>
        let val pi = rWamPi r val args = P.rlist P.rint r in
          Wam.DirectCall (pi, args, P.roption P.rint r)
        end
    | 33 => let val reg = P.rint r val t = P.rint r in Wam.BranchBool (reg, t, P.rint r) end
    | 34 => let val b = P.rint r val br = P.rint r in Wam.Catch (b, br, P.rint r) end
    | 35 => Wam.Throw (P.rint r)
    | 36 =>
        let val b = P.rint r val br = P.rint r val cr = P.rint r in
          Wam.Reset (b, br, cr, P.rint r)
        end
    | 37 => Wam.Shift (P.rint r)
    | 38 =>
        let val nm = P.rstring r val args = P.rlist P.rint r in
          Wam.Builtin (nm, args, P.roption P.rint r)
        end
    | 39 =>
        let val file = P.rstring r val line = P.rint r in
          Wam.Span (file, line, P.rint r)
        end
    | t => raise Bad ("unknown WAM instr tag " ^ Int.toString t)

  fun wBlock (w : P.writer, {label, instrs} : Wam.block) : unit =
    (P.int (w, label); P.list wInstr (w, instrs))

  fun rBlock (r : P.reader) : Wam.block =
    let val label = P.rint r in {label = label, instrs = P.rlist rInstr r} end

  fun wProc (w : P.writer, p : Wam.proc) : unit =
    (wWamPi (w, #pi p);
     P.byte (w, detCode (#det p));
     P.bool (w, #shift_free p);
     P.bool (w, #dynamic p);
     P.int (w, #arity p);
     P.int (w, #nregs p);
     P.int (w, #entry p);
     P.list wBlock (w, #blocks p))

  fun rProc (r : P.reader) : Wam.proc =
    let
      val pi = rWamPi r
      val det = detOf (P.rbyte r)
      val sf = P.rbool r
      val dyn = P.rbool r
      val ar = P.rint r
      val nr = P.rint r
      val entry = P.rint r
      val blocks = P.rlist rBlock r
    in
      {pi = pi, det = det, shift_free = sf, dynamic = dyn,
       arity = ar, nregs = nr, entry = entry, blocks = blocks}
    end

  fun encodeWam ({atoms, functors, procs, init} : Wam.program) : string =
    let val w = P.writer () in
      P.string (w, "PLW2");
      wVector P.string (w, atoms);
      wVector (fn (w, (a, ar)) => (P.int (w, a); P.int (w, ar))) (w, functors);
      P.list wProc (w, procs);
      P.list wWamPi (w, init);
      P.contents w
    end

  fun decodeWam (bytes : string) : Wam.program =
    let
      val r = P.reader bytes
      val tag = P.rstring r
      val () = if tag = "PLW2" then () else raise Bad ("bad binary WAM header: " ^ tag)
      val atoms = rVector P.rstring r
      val functors = rVector (fn r => let val a = P.rint r in (a, P.rint r) end) r
      val procs = P.rlist rProc r
      val init = P.rlist rWamPi r
      val () = if P.atEnd r then () else raise Bad "trailing bytes in binary WAM"
    in
      {atoms = atoms, functors = functors, procs = procs, init = init}
    end
    handle P.Bad msg => raise Bad msg
         | Subscript => raise Bad "truncated binary WAM"
         | Overflow => raise Bad "corrupt integer in binary WAM"

  type stdlib_meta = {
    unitId : string,
    iface : M.iface,
    defPis : Wam.pi list,
    exportedProcs : WamToMid.exported_proc list,
    target : string,
    optTag : string,
    enableDirect : bool,
    codeHash : string
  }

  fun encodeStdlibMeta (sm : stdlib_meta) : string =
    let val w = P.writer () in
      P.string (w, "PLB2");
      P.string (w, #unitId sm);
      P.string (w, encode (#iface sm));
      P.string (w, encodePiList (#defPis sm));
      P.string (w, encodeExportedProcs (#exportedProcs sm));
      P.string (w, #target sm);
      P.string (w, #optTag sm);
      P.bool (w, #enableDirect sm);
      P.string (w, #codeHash sm);
      P.contents w
    end

  fun decodeStdlibMeta (bytes : string) : stdlib_meta =
    let
      val r = P.reader bytes
      val tag = P.rstring r
      val () = if tag = "PLB2" then () else raise Bad ("bad stdlib meta header: " ^ tag)
      val unitId = P.rstring r
      val iface = decode (P.rstring r)
      val defPis = decodePiList (P.rstring r)
      val exportedProcs = decodeExportedProcs (P.rstring r)
      val target = P.rstring r
      val optTag = P.rstring r
      val enableDirect = P.rbool r
      val codeHash = P.rstring r
      val () = if P.atEnd r then () else raise Bad "trailing bytes in stdlib meta"
    in
      {unitId = unitId,
       iface = iface,
       defPis = defPis,
       exportedProcs = exportedProcs,
       target = target,
       optTag = optTag,
       enableDirect = enableDirect,
       codeHash = codeHash}
    end
    handle P.Bad msg => raise Bad msg
         | Subscript => raise Bad "truncated stdlib meta"
         | Overflow => raise Bad "corrupt integer in stdlib meta"

  fun encodeRbuBundle (rbuBytes : string, exps : WamToMid.exported_proc list) : string =
    let val w = P.writer () in
      P.string (w, "PLRB2");
      P.string (w, rbuBytes);
      P.string (w, encodeExportedProcs exps);
      P.contents w
    end

  fun decodeRbuBundle (bytes : string) : string * WamToMid.exported_proc list =
    let
      val r = P.reader bytes
      val tag = P.rstring r
      val () = if tag = "PLRB2" then () else raise Bad ("bad rbu bundle header: " ^ tag)
      val rbu = P.rstring r
      val exps = decodeExportedProcs (P.rstring r)
      val () = if P.atEnd r then () else raise Bad "trailing bytes in rbu bundle"
    in
      (rbu, exps)
    end
    handle P.Bad msg => raise Bad msg
         | Subscript => raise Bad "truncated rbu bundle"
         | Overflow => raise Bad "corrupt integer in rbu bundle"
end
