(* Mid renumbered canonically (the incremental roadmap's M7; D6): every name
   of a program -- each variable, global and join point, which share the
   elaborator's stamps; each type name that is not built in; each type
   variable -- given a number by where it first appears, from a base of its
   kind, and the tables Mid's passes read by those names entered again
   under the new ones: each datatype's constructors (Ty.datatypes, as
   Ty.datatypeOf gives them); a function's name is its label, which comes
   with it.
   The counters the passes take fresh names from are set after the last.

   So two programs that say the same are the same program whatever stamps
   their compiles gave them: the one a compile of the whole makes, and the
   one its units' Mid makes concatenated (M7's oracle: the whole-program
   build from the cache is the bytes of the one from source). *)
structure MidCanon =
struct
  open Mid

  (* above every name a compile makes, and in a host's 31 bits *)
  val base = 268435456

  (* the type name after the last a program was given (program): where
     the expansion (Expand) takes those of the datatypes its copies
     declare *)
  val nextTycon = ref base
  val () = CompilerState.cellRoot ("MidCanon.nextTycon", nextTycon)
  val () = Pass.counter nextTycon

  (* p with each name of each kind renamed by the functions given -- stamp
     for a variable, global or join point, tycon for a type name, tvar for a
     type variable -- called in the order the names appear, binders and uses
     alike, left to right *)
  (* A renaming of types: each node once, which calls tycon and tvar as a
     walk of the type as a tree would call them for the first time (a node
     met again names nothing new) *)
  fun renamer {tycon : int -> int, tvar : int -> int} : Ty.ty -> Ty.ty =
    let
      val done : Ty.ty StampTable.table = StampTable.table 256
      fun ty t =
        case StampTable.find (done, Ty.id t) of
          SOME u => u
        | NONE =>
            let
              val u =
                case Ty.view t of
                  Ty.Gen i => Ty.gen (tvar i)
                | Ty.Var i => Ty.var (tvar i)
                | Ty.Con (s, n, args) => let val s' = tycon s in Ty.con (s', n, List.map ty args) end
                | Ty.Tuple ts => Ty.tuple (List.map ty ts)
                | Ty.Arrow (a, b) => let val a' = ty a in Ty.arrow (a', ty b) end
                | Ty.ExnCon => Ty.exnCon
                | Ty.App (h, args) => let val h' = ty h in Ty.app (h', List.map ty args) end
                | Ty.Forall (vs, b) => let val vs' = List.map tvar vs in Ty.forall (vs', ty b) end
            in StampTable.insert (done, Ty.id t, u); u end
    in ty end

  fun rename {stamp : int -> int, tycon : int -> int, tvar : int -> int} (p : program) : program =
    let
      val ty = renamer {tycon = tycon, tvar = tvar}
      fun tys ts = List.map ty ts
      fun scheme ((vs, t) : scheme) = let val vs' = List.map tvar vs in (vs', ty t) end
      fun atom a =
        case a of
          Var (x, ts) => let val x' = stamp x in Var (x', tys ts) end
        | Global (x, ts) => let val x' = stamp x in Global (x', tys ts) end
        | Const (c, t) => Const (c, ty t)
        | Con0 (tag, t) => Con0 (tag, ty t)
        | Unit => Unit
      fun atoms l = List.map atom l
      (* in the order the step names its parts (Mid.mapRhsWith), as the
         stamps are given *)
      val rhs = mapRhsWith {ty = ty, atom = atom, global = stamp}
      fun params ps = List.map (fn (x, t) => let val x' = stamp x in (x', ty t) end) ps
      fun fundef ({name, label, place, tyvars, params = ps, result, body} : fundef) : fundef =
        let
          val name' = stamp name
          val tyvars' = List.map tvar tyvars
          val ps' = params ps
          val result' = ty result
        in {name = name', label = label, place = place, tyvars = tyvars', params = ps', result = result', body = exp body} end
      and fundefs fs =
        (* the names first, which the bodies call one another by *)
        (List.app (fn (f : fundef) => ignore (stamp (#name f))) fs; List.map fundef fs)
      and exp e =
        case e of
          Let (x, s, r, b) => let val x' = stamp x val s' = scheme s val r' = rhs r in Let (x', s', r', exp b) end
        | Fun (fs, b) => let val fs' = fundefs fs in Fun (fs', exp b) end
        | Join (j, ps, b, sc) => let val j' = stamp j val ps' = params ps val b' = exp b in Join (j', ps', b', exp sc) end
        | JoinRec (j, ps, b, sc) => let val j' = stamp j val ps' = params ps val b' = exp b in JoinRec (j', ps', b', exp sc) end
        | Jump (j, args) => let val j' = stamp j in Jump (j', atoms args) end
        | If (a, t, f) => let val a' = atom a val t' = exp t in If (a', t', exp f) end
        | Handle (b, x, h) => let val b' = exp b val x' = stamp x in Handle (b', x', exp h) end
        | Case (a, arms, d) => let val a' = atom a val (arms', d') = mapCase exp (arms, d) in Case (a', arms', d') end
        | Raise a => Raise (atom a)
        | Return r => Return (rhs r)
        | Mark (pos, b) => Mark (pos, exp b)
      fun def d =
        case d of
          Val (g, s, e) => let val g' = stamp g val s' = scheme s in Val (g', s', exp e) end
        | Funs fs => Funs (fundefs fs)
        | Do (gs, e) => let val gs' = List.map (fn (g, s) => let val g' = stamp g in (g', scheme s) end) gs
                        in Do (gs', exp e) end
    in List.map def p end

  (* a type renamed the same way *)
  fun renameTy (fs : {tycon : int -> int, tvar : int -> int}) (t : Ty.ty) : Ty.ty = renamer fs t

  type datatypeInfo = {params : int list, cons : (int * string * Ty.ty option) list}

  fun builtin s = s < base andalso (s = Ty.arrowStamp orelse s = Ty.lazyArrowStamp orelse List.exists (fn (c : Types.tycon) => #stamp c = s) Types.builtinTycons
                                     orelse isSome (Ty.flatOf s))

  (* What a unit's Mid needs of the compile's tables, which the compile of
     the next unit does not keep: each datatype its types name, and those
     theirs name, by stamp; and the layouts a body fixed of the datatypes
     (Ty.pinned) and those a parameter leaves open (Ty.openTypes). Its
     functions' names are their labels (Mid.fundef). *)
  type unitMid = {mid : program, datatypes : (int * datatypeInfo) list,
                  pins : (int * (int * int option) list) list, opens : int list}

  fun capture (p : program) : unitMid =
    let
      val seen : unit StampTable.table = StampTable.table 64
      val found : (int * datatypeInfo) list ref = ref []
      fun visit s =
        if builtin s orelse isSome (StampTable.find (seen, s)) then ()
        else
          (StampTable.insert (seen, s, ());
           case Ty.datatypeOf s of
             SOME (info as {params, ...}) =>
               let val cons = Ty.consOf info
               in
                 found := (s, {params = params, cons = cons}) :: !found;
                 List.app (fn (_, _, a) => Option.app (ignore o visitTy) a) cons
               end
           | NONE => ())
      (* visit is called again for a node met again, and does nothing *)
      and visitTy t = renameTy {tycon = fn c => (visit c; c), tvar = fn v => v} t
      val _ = rename {stamp = fn x => x, tycon = fn c => (visit c; c), tvar = fn v => v} p
      val found = List.rev (!found)
    in
      {mid = p, datatypes = found,
       pins = List.mapPartial (fn (s, _) => Option.map (fn l => (s, l)) (IntMap.find (!Ty.pinned, s))) found,
       opens = List.mapPartial (fn (s, _) => if Ty.isOpen s then SOME s else NONE) found}
    end

  (* a unit's Mid with its names renamed, its tables' too *)
  fun renameUnit (names as {tycon, tvar, ...}) ({mid, datatypes, pins, opens} : unitMid) : unitMid =
    let val ty = renamer {tycon = tycon, tvar = tvar}
    in
      {mid = rename names mid,
       datatypes = List.map (fn (s, {params, cons}) =>
                               (tycon s, {params = List.map tvar params,
                                          cons = List.map (fn (t, n, a) => (t, n, Option.map ty a)) cons}))
                            datatypes,
       pins = List.map (fn (s, l) => (tycon s, l)) pins, opens = List.map tycon opens}
    end

  (* units' Mid made one program, their tables entered *)
  fun concat (us : unitMid list) : program =
    (List.app (fn {datatypes, ...} => List.app Ty.bindDatatypeDirect datatypes) us;
     List.app (fn {pins, opens, ...} => (List.app Ty.pinLayout pins; List.app Ty.markOpen opens)) us;
     List.concat (List.map #mid us))

  fun program (p : program) : program =
    let
      val stamps : int StampTable.table = StampTable.table 4096
      val nstamps = ref 0
      val tycons : int StampTable.table = StampTable.table 256
      val ntycons = ref 0
      val tvars : int StampTable.table = StampTable.table 256
      val ntvars = ref 0
      fun number (t, n) x =
        case StampTable.find (t, x) of
          SOME y => y
        | NONE => let val y = base + !n in StampTable.insert (t, x, y); n := !n + 1; y end
      (* the exceptions renamed, whose arguments are registered under their
         new names once the types are (Ty.copyExn), so that MidLint checks
         MkExn in the program renamed too *)
      val exns : (int * int) list ref = ref []
      val registering = Pass.linting' 1
      fun stamp x =
        case StampTable.find (stamps, x) of
          SOME y => y
        | NONE =>
            let val y = number (stamps, nstamps) x
            in
              if registering andalso (isSome (StampTable.find (Ty.exnArgs, x)) orelse isSome (StampTable.find (Ty.exnCopies, x)))
              then exns := (x, y) :: !exns else ();
              y
            end
      val tvar = number (tvars, ntvars)
      (* the datatypes met, in the order met, to be entered again *)
      val met : (int * int) list ref = ref []
      fun tycon s =
        if builtin s then s
        else
          case StampTable.find (tycons, s) of
            SOME y => y
          | NONE =>
              let val y = base + !ntycons
              in StampTable.insert (tycons, s, y); ntycons := !ntycons + 1; met := (s, y) :: !met; y end
      val p' = rename {stamp = stamp, tycon = tycon, tvar = tvar} p
      (* after p's, which calls tycon first for what p names *)
      val ty = renamer {tycon = tycon, tvar = tvar}
      val () = List.app (fn (x, y) => Ty.copyExn (x, y, ty)) (List.rev (!exns))
      (* each datatype met entered under its new name, its constructors'
         types renamed too: which may meet more, until none comes. They are
         entered once all are met: entering one makes Ty work out the extra
         parameters of every datatype again (Ty.extras) at the next
         datatypeOf, which was quadratic in the datatypes (performance M3);
         one entered under a name of its own changes no other's. *)
      val entered = ref []
      fun enter () =
        case !met of
          [] => ()
        | (s, y) :: rest =>
            (met := rest;
             case Ty.datatypeOf s of
               SOME (info as {params = ps, ...}) =>
                 let
                   val ps' = List.map tvar ps
                   val cons' = List.map (fn (tag, n, a) => (tag, n, Option.map ty a)) (Ty.consOf info)
                 in entered := (y, {params = ps', cons = cons'}) :: !entered end
             | NONE => ();
             (* its fixed layout, and whether it is open *)
             Option.app (fn l => Ty.pinLayout (y, l)) (IntMap.find (!Ty.pinned, s));
             if Ty.isOpen s then Ty.markOpen y else ();
             enter ())
      val () = enter ()
      val () = List.app Ty.bindDatatypeDirect (List.rev (!entered))
    in
      (* fresh names after the last: the same in every build that says the same *)
      Stamp.counter := base + !nstamps;
      nextTycon := base + !ntycons;
      p'
    end

  (* What midcanon made, checked as a renaming of what it was given
     (linting roadmap, M2), in place of linting it again: p' is p with each
     name of each kind renamed by a bijection -- a stamp for a variable,
     global or join point, a type name that is not built in, a type
     variable -- node for node, and each datatype met entered again under
     its new name, its parameters and constructors renamed, its layout
     fixed and opened as the old one's. So p' keeps what p kept, which
     MidLint checked of p after mid (or after the concatenation of units'
     Mid). It costs about a third of MidLint (E2). *)
  fun checkRenaming (p : program) (p' : program) : unit =
    let
      fun bug m = Error.bug ("midcanon's renaming: " ^ m)
      fun bij (fwd : int StampTable.table, back : int StampTable.table, what) (x : int, y : int) =
        case StampTable.find (fwd, x) of
          SOME y0 =>
            if y0 = y then ()
            else bug (what ^ " " ^ Int.toString x ^ " renamed to " ^ Int.toString y0 ^ " and to " ^ Int.toString y)
        | NONE =>
            (case StampTable.find (back, y) of
               SOME x0 => bug (what ^ " " ^ Int.toString y ^ " is the new name of " ^ Int.toString x0 ^ " and of " ^ Int.toString x)
             | NONE => (StampTable.insert (fwd, x, y); StampTable.insert (back, y, x)))
      val stamp = bij (StampTable.table 4096, StampTable.table 4096, "stamp")
      val tvar = bij (StampTable.table 256, StampTable.table 256, "type variable")
      val tyconF : int StampTable.table = StampTable.table 256
      val tycon0 = bij (tyconF, StampTable.table 256, "type name")
      (* the type names met, whose datatypes are compared after *)
      val met : (int * int) list ref = ref []
      fun tycon (s, s') =
        if builtin s then (if s = s' then () else bug ("the built-in type name " ^ Int.toString s ^ " renamed"))
        else ((if isSome (StampTable.find (tyconF, s)) then () else met := (s, s') :: !met); tycon0 (s, s'))
      fun lists f (a, a') = if List.length a = List.length a' then ListPair.app f (a, a') else bug "a list of another length"
      (* each node of a type once *)
      val tyDone : int StampTable.table = StampTable.table 256
      fun ty (t, t') =
        case StampTable.find (tyDone, Ty.id t) of
          SOME i => if i = Ty.id t' then () else bug ("type " ^ Ty.toString t ^ " renamed two ways")
        | NONE =>
            ((case (Ty.view t, Ty.view t') of
                (Ty.Gen i, Ty.Gen j) => tvar (i, j)
              | (Ty.Var i, Ty.Var j) => tvar (i, j)
              | (Ty.Con (s, n, a), Ty.Con (s', n', a')) =>
                  (tycon (s, s'); if n = n' then () else bug ("type name " ^ n ^ " renamed " ^ n'); tys (a, a'))
              | (Ty.Tuple a, Ty.Tuple a') => tys (a, a')
              | (Ty.Arrow (a, b), Ty.Arrow (a', b')) => (ty (a, a'); ty (b, b'))
              | (Ty.ExnCon, Ty.ExnCon) => ()
              | (Ty.App (h, a), Ty.App (h', a')) => (ty (h, h'); tys (a, a'))
              | (Ty.Forall (vs, b), Ty.Forall (vs', b')) => (lists tvar (vs, vs'); ty (b, b'))
              | _ => bug ("type " ^ Ty.toString t ^ " made " ^ Ty.toString t'));
             StampTable.insert (tyDone, Ty.id t, Ty.id t'))
      and tys (a, a') = lists ty (a, a')
      fun same (a, b) what = if a = b then () else bug what
      fun scheme ((vs, t), (vs', t')) = (lists tvar (vs, vs'); ty (t, t'))
      fun atom (a, a') =
        case (a, a') of
          (Var (x, ts), Var (x', ts')) => (stamp (x, x'); tys (ts, ts'))
        | (Global (x, ts), Global (x', ts')) => (stamp (x, x'); tys (ts, ts'))
        | (Const (c, t), Const (c', t')) => (same (c, c') "a constant changed"; ty (t, t'))
        | (Con0 (tag, t), Con0 (tag', t')) => (same (tag, tag') "a tag changed"; ty (t, t'))
        | (Unit, Unit) => ()
        | _ => bug "an atom of another kind"
      val atoms = lists atom
      fun rhs (r, r') =
        case (r, r') of
          (Atom a, Atom a') => atom (a, a')
        | (App (f, xs), App (f', xs')) => (atom (f, f'); atoms (xs, xs'))
        | (Prim (n, t, xs), Prim (n', t', xs')) => (same (n, n') "a primitive changed"; ty (t, t'); atoms (xs, xs'))
        | (Tuple xs, Tuple xs') => atoms (xs, xs')
        | (Select (i, a), Select (i', a')) => (same (i, i') "a field changed"; atom (a, a'))
        | (Con (tag, t, a), Con (tag', t', a')) => (same (tag, tag') "a tag changed"; ty (t, t'); atom (a, a'))
        | (Decon (tag, t, a), Decon (tag', t', a')) => (same (tag, tag') "a tag changed"; ty (t, t'); atom (a, a'))
        | (ConTag a, ConTag a') => atom (a, a')
        | (NewExn x, NewExn x') => same (x, x') "an exception's name changed"
        | (BuiltinExn i, BuiltinExn i') => same (i, i') "a built-in exception changed"
        | (MkExn (a, b), MkExn (a', b')) => (atom (a, a'); atom (b, b'))
        | (ExnCon a, ExnCon a') => atom (a, a')
        | (ExnArg (t, a), ExnArg (t', a')) => (ty (t, t'); atom (a, a'))
        | (SetGlobal (g, a), SetGlobal (g', a')) => (stamp (g, g'); atom (a, a'))
        | _ => bug "a right-hand side of another kind"
      fun params (ps, ps') = lists (fn ((x, t), (x', t')) => (stamp (x, x'); ty (t, t'))) (ps, ps')
      fun fundef (f : fundef, f' : fundef) =
        (stamp (#name f, #name f'); same (#label f, #label f') "a function's name for traces changed";
         same (#place f, #place f') "a function's place changed"; lists tvar (#tyvars f, #tyvars f'); params (#params f, #params f');
         ty (#result f, #result f'); exp (#body f, #body f'))
      and exp (e, e') =
        case (e, e') of
          (Let (x, s, r, b), Let (x', s', r', b')) => (stamp (x, x'); scheme (s, s'); rhs (r, r'); exp (b, b'))
        | (Fun (fs, b), Fun (fs', b')) => (lists fundef (fs, fs'); exp (b, b'))
        | (Join (j, ps, b, sc), Join (j', ps', b', sc')) => (stamp (j, j'); params (ps, ps'); exp (b, b'); exp (sc, sc'))
        | (JoinRec (j, ps, b, sc), JoinRec (j', ps', b', sc')) => (stamp (j, j'); params (ps, ps'); exp (b, b'); exp (sc, sc'))
        | (Jump (j, xs), Jump (j', xs')) => (stamp (j, j'); atoms (xs, xs'))
        | (If (a, t, f), If (a', t', f')) => (atom (a, a'); exp (t, t'); exp (f, f'))
        | (Handle (b, x, h), Handle (b', x', h')) => (exp (b, b'); stamp (x, x'); exp (h, h'))
        | (Raise a, Raise a') => atom (a, a')
        | (Return r, Return r') => rhs (r, r')
        | (Mark (pos, b), Mark (pos', b')) => (same (pos, pos') "a position changed"; exp (b, b'))
        | (Case (a, arms, d), Case (a', arms', d')) =>
            (atom (a, a');
             lists (fn ((t, e), (t', e')) => (same (t, t') "a case's tag changed"; exp (e, e'))) (arms, arms');
             case (d, d') of
               (SOME e, SOME e') => exp (e, e')
             | (NONE, NONE) => ()
             | _ => bug "a case's default came or went")
        | _ => bug "an expression of another kind"
      fun def (d, d') =
        case (d, d') of
          (Val (g, s, e), Val (g', s', e')) => (stamp (g, g'); scheme (s, s'); exp (e, e'))
        | (Funs fs, Funs fs') => lists fundef (fs, fs')
        | (Do (gs, e), Do (gs', e')) => (lists (fn ((g, s), (g', s')) => (stamp (g, g'); scheme (s, s'))) (gs, gs'); exp (e, e'))
        | _ => bug "a definition of another kind"
      val () = lists def (p, p')
      (* each datatype met, under its new name, which may meet more *)
      fun datatypes () =
        case !met of
          [] => ()
        | (s, s') :: rest =>
            (met := rest;
             case (Ty.datatypeOf s, Ty.datatypeOf s') of
               (SOME (info as {params = ps, ...}), SOME (info' as {params = ps', ...})) =>
                 (lists tvar (ps, ps');
                  lists (fn ((tag, n, a), (tag', n', a')) =>
                           (same (tag, tag') "a constructor's tag changed"; same (n, n') "a constructor's name changed";
                            case (a, a') of
                              (SOME t, SOME t') => ty (t, t')
                            | (NONE, NONE) => ()
                            | _ => bug ("constructor " ^ n ^ "'s argument came or went"))) (Ty.consOf info, Ty.consOf info'))
             | (NONE, NONE) => ()
             | _ => bug ("the datatype of type name " ^ Int.toString s ^ " not entered again as " ^ Int.toString s');
             if IntMap.find (!Ty.pinned, s) = IntMap.find (!Ty.pinned, s') then ()
             else bug ("the layout of type name " ^ Int.toString s ^ " not fixed again for " ^ Int.toString s');
             if Ty.isOpen s = Ty.isOpen s' then () else bug ("type name " ^ Int.toString s ^ " opened otherwise than " ^ Int.toString s');
             datatypes ())
    in
      datatypes ()
    end
end
