(* engine.sml -- depth-first search over the loaded rules with unification.
   Schemas beyond the rule text: the state convention, the exception
   convention (rule 104 exempt), delayed side conditions, the recursive
   premises of rules 17/26, indexed families (rule 46), fresh names. *)
structure Engine =
struct
  open Term Rules
  structure B = Builtins

  exception EngineError of string

  datatype deriv = D of {rule : int, inst : int, key : string, ins : term list, phrase : term, outs : term list, kids : deriv list}

  val attempts = ref 0          (* rule applications tried *)
  val applied = ref 0           (* rule applications that completed *)
  val trace = ref false

  (* ---- metavariable environments of a rule application ---- *)
  type env = (string * term) list ref
  fun varFor (env : env, n : string) : term =
    case List.find (fn (m, _) => m = n) (!env) of
      SOME (_, t) => t
    | NONE => let val v = newVar (n, RsParse.sortsOfMeta n) in env := (n, v) :: !env; v end
  fun inst (env, t) =
    case t of
      Con (n, []) => if String.isPrefix "$" n then varFor (env, String.extract (n, 1, NONE)) else t
    | Con (f, xs) => Con (f, List.map (fn x => inst (env, x)) xs)
    | Map kvs => Map (List.map (fn (k, v) => (inst (env, k), inst (env, v))) kvs)
    | _ => t

  (* a vector metavariable X^(k) that is now bound determines k *)
  fun syncVectors (env : env) =
    List.app (fn (n, v) =>
      if isVector n then
        (case deref v of
           Con ("tys", xs) => (case List.find (fn (m, _) => m = "k") (!env) of
                                 SOME (_, kv) => (case deref kv of Var _ => ignore (Unify.unify (kv, Int (List.length xs))) | _ => ())
                               | NONE => env := ("k", Int (List.length xs)) :: !env)
         | _ => ())
      else ()) (!env)

  (* ---- evaluation of the book's operations ---- *)
  fun eval (t : term) : term =
    case t of
      Con (f, xs) =>
        if String.isPrefix "@" f then B.call (String.extract (f, 1, NONE), List.map eval xs)
        else Con (f, List.map eval xs)
    | Map kvs => Map (List.map (fn (k, v) => (eval k, eval v)) kvs)
    | Var _ => deref t
    | _ => t

  exception NotPattern
  fun patternOf (t : term) : term =        (* a term used in unification mode *)
    case t of
      Con ("@map", args) => let fun go (k :: v :: rest) = (eval k, patternOf v) :: go rest | go _ = [] in mapOf (go args) end
    | Con ("@set", xs) => setOf (List.map patternOf xs)
    | Con ("@+", [Map [], x]) => patternOf x
    | Con ("@+", [x, Map []]) => patternOf x
    | Con ("@Match", []) => B.enMatch
    | Con ("@Bind", []) => B.enBind
    | Con ("@exn", []) => B.basic B.tExn
    | Con (f, xs) => if String.isPrefix "@" f then raise NotPattern else Con (f, List.map patternOf xs)
    | Map kvs => Map (List.map (fn (k, v) => (k, patternOf v)) kvs)
    | _ => t
  fun isPattern t = (patternOf t; true) handle NotPattern => false

  (* ---- delayed side conditions ---- *)
  datatype outcome = Done of bool | Delayed
  val pending : (Unify.mark * env * term) list ref = ref []
  fun pendingUndo (m : Unify.mark) = pending := List.filter (fn (m', _, _) => m' <= m) (!pending)
  fun undoTo m = (Unify.undo m; pendingUndo m)

  fun tryEval (env, t) : term option =
    SOME (eval (inst (env, t))) handle B.Unknown _ => NONE

  fun evalCondK (env : env, cond : term, kind : kind) : outcome =
    (case cond of
       Con ("@=", [l, r]) =>
         (case kind of
            KFun true =>      (* L := R *)
              (case tryEval (env, r) of
                 NONE => Delayed
               | SOME rv => if isPattern (inst (env, l)) then Done (Unify.unify (patternOf (inst (env, l)), rv))
                            else (case tryEval (env, l) of SOME lv => Done (Unify.unify (lv, rv)) | NONE => Delayed))
          | KFun false =>     (* R := L *)
              (case tryEval (env, l) of
                 NONE => Delayed
               | SOME lv => if isPattern (inst (env, r)) then Done (Unify.unify (lv, patternOf (inst (env, r))))
                            else (case tryEval (env, r) of SOME rv => Done (Unify.unify (lv, rv)) | NONE => Delayed))
          | _ =>
         (case (tryEval (env, l), tryEval (env, r)) of
            (SOME lv, SOME rv) => Done (Unify.unify (lv, rv))
          | (NONE, SOME rv) => if isPattern (inst (env, l)) then Done (Unify.unify (patternOf (inst (env, l)), rv)) else Delayed
          | (SOME lv, NONE) => if isPattern (inst (env, r)) then Done (Unify.unify (lv, patternOf (inst (env, r)))) else Delayed
          | (NONE, NONE) => Delayed))
     | _ => evalCond (env, cond))
    handle B.Undefined _ => Done false
  and evalCond (env : env, cond : term) : outcome =
    (case cond of
       Con ("@=", [l, r]) =>
         (case (tryEval (env, l), tryEval (env, r)) of
            (SOME lv, SOME rv) => Done (Unify.unify (lv, rv))
          | (NONE, SOME rv) => if isPattern (inst (env, l)) then Done (Unify.unify (patternOf (inst (env, l)), rv)) else Delayed
          | (SOME lv, NONE) => if isPattern (inst (env, r)) then Done (Unify.unify (lv, patternOf (inst (env, r)))) else Delayed
          | (NONE, NONE) => Delayed)
     | Con ("@<>", [l, r]) =>
         (case (tryEval (env, l), tryEval (env, r)) of
            (SOME lv, SOME rv) => (case (deref lv, deref rv) of (Var _, _) => Delayed | (_, Var _) => Delayed | _ => Done (not (equal (lv, rv))))
          | _ => Delayed)
     | Con ("@notin", [x, Con ("@prod", [s])]) =>
         (case (tryEval (env, x), tryEval (env, s)) of
            (SOME xv, SOME sv) => Done (case deref xv of Con ("tuple", [a, _]) => not (setMember (deref a, sv)) | _ => true)
          | _ => Delayed)
     | Con ("@notin", [x, s]) =>
         (case (tryEval (env, x), tryEval (env, s)) of
            (SOME xv, SOME sv) => (case deref xv of Var _ => Delayed | _ => Done (not (setMember (xv, sv))))
          | _ => Delayed)
     | Con ("@subset", [a, b]) =>
         (case (tryEval (env, a), tryEval (env, b)) of (SOME av, SOME bv) => Done (setSubset (av, bv)) | _ => Delayed)
     | Con ("@or", [a, b]) =>
         (case evalCond (env, a) of
            Done true => Done true
          | Done false => evalCond (env, b)
          | Delayed => (case evalCond (env, b) of Done true => Done true | _ => Delayed))
     | Con ("@forall", [pat, set, c]) =>
         (case tryEval (env, set) of
            NONE => Delayed
          | SOME sv =>
              let val locals = metasOf pat
                  fun each [] = Done true
                    | each (e :: es) =
                        let val env' = ref (List.filter (fn (n, _) => not (List.exists (fn l => l = n) locals)) (!env))
                        in if Unify.unify (patternOf (inst (env', pat)), e)
                           then (case evalCond (env', c) of Done true => each es | r => r)
                           else Done false
                        end
              in each (setElems sv) end)
     | Con ("@maximises", [te]) => (case tryEval (env, te) of SOME tev => (B.maximises tev; Done true) | NONE => Delayed)
     | Con ("@>=<", [sg, e', e]) =>
         (case (tryEval (env, sg), tryEval (env, e)) of
            (SOME sgv, SOME ev) => Done (Unify.unify (patternOf (inst (env, e')), Modules.sigMatch (sgv, ev)))
          | _ => Delayed)
     | Con ("@funsiginst", [phi, pat, e, e'']) =>
         (case (tryEval (env, phi), tryEval (env, e)) of
            (SOME phiv, SOME ev) =>
              let val (eArg, t', eRes) = Modules.funSigInst (phiv, ev)
              in Done (Unify.unify (patternOf (inst (env, pat)), Con ("tuple", [eArg, Con ("Sig", [t', eRes])])) andalso Unify.unify (patternOf (inst (env, e'')), eArg)) end
          | _ => Delayed)
     | _ => (case tryEval (env, cond) of SOME v => Done (equal (v, B.vBool true)) | NONE => Delayed))
    handle B.Undefined _ => Done false

  fun runSide (env : env, cond : term, kind : kind) : outcome =
    (case kind of
       KGen =>
         (case cond of
            Con ("@>", [sigma, pat]) =>
              (case tryEval (env, sigma) of
                 NONE => Delayed
               | SOME sv => Done (Unify.unify (patternOf (inst (env, pat)), B.instantiate sv)))
          | _ => Done false)
     | KFresh v =>
         let val x = varFor (env, v)
             val cls = RsParse.classOf v
             val _ = syncVectors env
             val arity = (case List.find (fn (m, _) => m = "k") (!env) of SOME (_, kv) => (case deref kv of Int n => n | _ => 0) | NONE => 0)
             val tyconName = (case List.find (fn (m, _) => m = "tycon") (!env) of SOME (_, tc) => (case deref tc of Str n => n | _ => "t") | NONE => "t")
             val name = (case cls of "Addr" => Atom ("a", fresh ()) | "ExName" => Atom ("en", fresh ()) | "TyName" => newTyName (tyconName, arity, false) | _ => Atom ("x", fresh ()))
         in Done (Unify.unify (x, name) andalso (case evalCond (env, cond) of Done false => false | _ => true)) end
     | _ => evalCondK (env, cond, kind))
    handle B.Undefined _ => Done false

  (* ---- the search ---- *)
  val ruleTable : (string * rule list) list ref = ref []
  fun rulesFor key =
    case List.find (fn (k, _) => k = key) (!ruleTable) of
      SOME (_, rs) => rs
    | NONE => let val rs = RsParse.rulesFor key in ruleTable := (key, rs) :: !ruleTable; rs end

  fun judgOf key = case RsParse.findJudg key of SOME j => j | NONE => raise EngineError ("no judgement " ^ key)

  (* A member is a rule application in progress: its metavariable environment, the premises still to run,
     the threaded state, the kids of its derivation so far and its delayed side conditions. *)
  type member = {r : rule, env : env, prems : prem list, state : term option, kids : deriv list, delayed : term list ref,
                 ins : term list, phrase : term}

  fun sameCall (a : jcall, b : jcall) =
    #key a = #key b andalso #ins a = #ins b andalso #phrase a = #phrase b andalso #st a = #st b

  (* the output of a rule application *)
  fun finish (m : member, outs : term list, sOut : term option, k) : bool =
    let
      fun retry [] = true
        | retry (cnd :: rest) =
            (case evalCond (#env m, cnd) of
               Done true => retry rest
             | Done false => false
             | Delayed => (pending := (Unify.mark (), #env m, cnd) :: !pending; retry rest))
      val r = #r m
      val d = D {rule = #number r, inst = #inst r, key = #key (#concl r), ins = #ins m, phrase = #phrase m, outs = outs, kids = #kids m}
    in retry (List.rev (!(#delayed m))) andalso (applied := !applied + 1; k (outs, sOut, d)) end

  fun conclude (m : member, k) : bool =
    let
      val r = #r m
      val c = #concl r
      val j = judgOf (#key c)
      val outs = List.map (fn t => eval (inst (#env m, t))) (#outs c)
      val sOut = (case #st c of SOME (_, s') => SOME (eval (inst (#env m, s'))) | NONE => if #state j then #state m else NONE)
    in finish (m, outs, sOut, k) end
    handle B.Unknown _ => false | B.Undefined _ => false

  (* run the leading side conditions of a member; NONE when one fails *)
  fun advanceSides (m : member) : member option =
    case #prems m of
      PS {cond, kind, ...} :: rest =>
        (case runSide (#env m, cond, kind) of
           Done true => (syncVectors (#env m); advanceSides {r = #r m, env = #env m, prems = rest, state = #state m, kids = #kids m, delayed = #delayed m, ins = #ins m, phrase = #phrase m})
         | Done false => NONE
         | Delayed => ((#delayed m) := cond :: !(#delayed m);
                       advanceSides {r = #r m, env = #env m, prems = rest, state = #state m, kids = #kids m, delayed = #delayed m, ins = #ins m, phrase = #phrase m}))
    | _ => SOME m

  fun advance (m : member, state, kid) : member =
    {r = #r m, env = #env m, prems = List.tl (#prems m), state = state, kids = #kids m @ [kid], delayed = #delayed m, ins = #ins m, phrase = #phrase m}

  fun solve (key : string, ins : term list, phrase : term, sIn : term option, depth : int,
             k : term list * term option * deriv -> bool) : bool =
    let
      val rs = rulesFor key
      (* start every rule: unify its conclusion with the call *)
      val members =
        List.mapPartial (fn r =>
          let
            val _ = attempts := !attempts + 1
            val env : env = ref []
            val c = #concl r
            val m0 = Unify.mark ()
            fun unifyIns ([], []) = true
              | unifyIns (p :: ps, a :: rest) = Unify.unify (patternOf (inst (env, p)), a) andalso unifyIns (ps, rest)
              | unifyIns _ = false
            val ok = unifyIns (#ins c, ins) andalso Unify.unify (inst (env, #phrase c), phrase) andalso
                     (case (#st c, sIn) of (SOME (s, _), SOME st) => Unify.unify (inst (env, s), st) | _ => true)
          in
            if ok then
              (if !trace then print (String.concat (List.tabulate (depth, fn _ => " ")) ^ "try rule " ^ Int.toString (#number r) ^ "." ^ Int.toString (#inst r) ^ " on " ^ Pretty.phrase phrase ^ "\n") else ();
               SOME {r = r, env = env, prems = #prems r, state = sIn, kids = [], delayed = ref [], ins = ins, phrase = phrase})
            else (undoTo m0; NONE)
          end) rs
    in runGroup (members, depth, k) end

  (* members in rule order; those whose next premise is the same judgement call share one derivation of it *)
  and runGroup ([] : member list, depth, k) = false
    | runGroup (members, depth, k) =
        let
          val members = List.mapPartial advanceSides members
        in
          case members of
            [] => false
          | m1 :: rest =>
              (case #prems m1 of
                 [] =>
                   let val mk = Unify.mark ()
                   in conclude (m1, k) orelse (undoTo mk; runGroup (rest, depth, k)) end
               | PFam {call, ...} :: _ =>
                   let
                     val mk = Unify.mark ()
                     val env = #env m1
                     val insE = List.map (fn t => eval (inst (env, t))) (#ins call)
                     val phrases = (case eval (inst (env, #phrase call)) of Con ("tys", xs) => xs | t => raise EngineError ("family over " ^ toString t))
                     fun iter ([], acc, kids') =
                           Unify.unify (patternOf (inst (env, List.hd (#outs call))), Con ("tys", List.rev acc)) andalso
                           runGroup ([{r = #r m1, env = env, prems = List.tl (#prems m1), state = #state m1, kids = kids', delayed = #delayed m1, ins = #ins m1, phrase = #phrase m1}], depth, k)
                       | iter (ph :: phs, acc, kids') =
                           solve (#key call, insE, ph, NONE, depth + 1, fn (outs, _, d) => iter (phs, List.hd outs :: acc, kids' @ [d]))
                   in iter (phrases, [], #kids m1) orelse (undoTo mk; runGroup (rest, depth, k)) end
               | PJ {call, ...} :: _ =>
                   let
                     val (shared, others) = List.partition (fn m => case #prems m of PJ {call = c', ...} :: _ => sameCall (call, c') | _ => false) members
                     val mk = Unify.mark ()
                   in runShared (shared, depth, k) orelse (undoTo mk; runGroup (others, depth, k)) end)
        end

  and runShared (shared : member list, depth, k) : bool =
    let
      val m1 = List.hd shared
      val (call, recursive) = (case #prems m1 of PJ {call, recursive, ...} :: _ => (call, recursive) | _ => raise EngineError "shared")
      val jc = judgOf (#key call)
      val env = #env m1
      (* the recursive premises (rules 17, 26): the input occurrence of the output metavariable is a skeleton *)
      val envIn = (case recursive of
                     SOME (v, _) => let val sk = B.skeleton (eval (inst (env, #phrase call)))
                                    in ref ((v, sk) :: List.filter (fn (n, _) => n <> v) (!env)) end
                   | NONE => env)
      val insE = List.map (fn t => eval (inst (envIn, t))) (#ins call)
      val phraseE = eval (inst (env, #phrase call))
      val sIn' = (case #st call of SOME (s, _) => SOME (eval (inst (env, s))) | NONE => if #state jc then #state m1 else NONE)
    in
      solve (#key call, insE, phraseE, sIn', depth + 1, fn (outs, sOut, d) =>
        let
          (* dynamic objects never contain unification variables (and may be huge DAGs): no walk *)
          val ground = String.isPrefix "dynamic/" (#key call) orelse List.all Unify.isGround outs
          (* accept the result into one member: its output patterns, its state, its recursion policy *)
          fun accept (m : member) : member option =
            let
              val envM = #env m
              val (callM, recM) = (case #prems m of PJ {call, recursive, ...} :: _ => (call, recursive) | _ => raise EngineError "member")
              val outPats = List.map (fn t => patternOf (inst (envM, t))) (#outs callM)
              val ok = List.length outPats = List.length outs andalso Unify.unifyList (outPats, outs)
            in
              if ok then
                let
                  val okRec = (case recM of
                                 SOME (v, pol) =>
                                   let val sk = varFor (envIn, v) val real = varFor (envM, v)
                                   in if pol = "equal" then Unify.unify (sk, real) else Modules.agreeTyNames (sk, real) end
                               | NONE => true)
                  val okSt = (case #st callM of SOME (_, s') => (case sOut of SOME so => Unify.unify (inst (envM, s'), so) | NONE => true) | NONE => true)
                  val state' = (case #st callM of SOME _ => #state m | NONE => if #state jc then sOut else #state m)
                in if okRec andalso okSt then (syncVectors envM; SOME (advance (m, state', d))) else NONE end
              else NONE
            end
          fun isPacket () = #packets jc andalso (case outs of [pk] => isPack pk | _ => false)
          (* the exception convention: a member whose pattern rejects a packet returns the packet (rule 104 exempt) *)
          fun abortWith (m : member) =
            finish (m, [List.hd outs], (case (#prems m) of PJ {call = cm, ...} :: _ => (case #st cm of SOME _ => sOut | NONE => if #state jc then sOut else #state m) | _ => sOut), k)
          fun sequential [] = false
            | sequential (m :: ms) =
                let val mk = Unify.mark ()
                in (case accept m of
                      SOME m' => runGroup ([m'], depth, k)
                    | NONE => isPacket () andalso not (#exempt (#r m)) andalso abortWith m)
                   orelse (undoTo mk; sequential ms)
                end
        in
          if ground then
            (* all members keep their bindings (the result is ground, so they do not interfere); packets abort in order *)
            let
              fun collect ([], acc) = runGroup (List.rev acc, depth, k)
                | collect (m :: ms, acc) =
                    let val mk = Unify.mark ()
                    in case accept m of
                         SOME m' => collect (ms, m' :: acc)
                       | NONE => (undoTo mk;
                                  if isPacket () andalso not (#exempt (#r m)) then
                                    (let val mk2 = Unify.mark () in abortWith m orelse (undoTo mk2; collect (ms, acc)) end)
                                  else collect (ms, acc))
                    end
            in collect (shared, []) end
          else sequential shared
        end)
    end
    handle B.Unknown _ => false | B.Undefined _ => false

  (* ---- the pending list at the end of a top-level declaration ---- *)
  fun resolvePending () : bool =
    let val ps = !pending
        val _ = pending := []
    in List.all (fn (_, env, cnd) => case evalCond (env, cnd) of Done true => true | Done false => false | Delayed => false) ps end

  (* ---- derivation statistics ---- *)
  fun stats (d : deriv) : int * int =   (* nodes, depth *)
    let fun go (D {kids, ...}, depth, (n, mx)) = List.foldl (fn (kd, acc) => go (kd, depth + 1, acc)) (n + 1, Int.max (mx, depth)) kids
    in go (d, 1, (0, 0)) end
end
