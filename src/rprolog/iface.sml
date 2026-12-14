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
end
