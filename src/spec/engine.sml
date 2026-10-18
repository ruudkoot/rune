(* engine.sml -- depth-first search over the loaded rules with unification.
   Schemas beyond the rule text: the state convention, the exception
   convention (rule 104 exempt), delayed side conditions, the recursive
   premises of rules 17/26, indexed families (rule 46), the iterated side
   conditions and sequences of rules 22/121, fresh names.  The dynamic
   semantics is deterministic (sorted metavariables, PROTO-report 6.13), so
   a dynamic judgement takes its first derivation and drops the choice
   points inside it (solveFirst); the static semantics backtracks.  Every
   primitive failure is recorded with the position of the phrase it
   happened at (lastFailure), for the oracle's error line.  The Programs
   semantics (rules 187-189, run from their text since M4) crosses into the
   static and dynamic semantics with |-STAT and |-DYN: such a premise takes
   its first derivation, a negated premise holds when there is none, and the
   driver's hooks at the crossing implement the readings of Chapter 8 and
   the end of a top-level declaration (settleHook and the others below). *)
structure Engine =
struct
  open Term Rules
  structure B = Builtins

  exception EngineError of string

  datatype deriv = D of {rule : int, label : string, inst : int, key : string, ins : term list, phrase : term, outs : term list, kids : deriv list,
                         binds : (string * term) list}      (* the rule's metavariables and their terms, kept under keepBinds (the replay, replay.sml) *)

  val attempts = ref 0          (* rule applications tried *)
  val applied = ref 0           (* rule applications that completed *)
  val trace = ref false
  val keepDynDeriv = ref true   (* build the kids of dynamic derivations (off in the oracle: a loop of a million steps has none to keep) *)
  val keepProgDeriv = ref false (* keep the kids of the Programs rules 187-189 (the derivations of every topdec), for --derive *)
  val keepBinds = ref false     (* record every rule application's metavariable bindings in its node (--replay: the witnesses of the side conditions) *)

  (* ---- the driver's hooks at the boundary of the Programs semantics ---- *)
  (* settleHook runs on the result of the strdec, sigdec or fundec premise of rules 87-89, the end of the top-level
     declaration: readings E.default and 4.11.records, the delayed side conditions, the warnings of 4.11; false rejects the
     declaration (lastFailure says why) and the elaboration of the topdec fails.  crossingHook sees the first derivation of
     every |-STAT and |-DYN premise (statistics, --derive).  negatedHook runs when a negated premise holds (rule 187: the
     topdec did not elaborate), packetHook when a packet is delivered to a rule of the Programs semantics (rule 188): under
     reading 8.batch the driver stops the program there, under 8.interactive it reports and goes on. *)
  val settleHook : (string * term list * deriv -> bool) ref = ref (fn _ => true)
  val crossingHook : (string * term list * deriv -> unit) ref = ref (fn _ => ())
  val negatedHook : (jcall -> unit) ref = ref (fn _ => ())
  val packetHook : (term -> unit) ref = ref (fn _ => ())
  (* the reduced syntax of 6.1 and 7.1: a phrase entering the dynamic semantics from the Programs rules loses its type
     constraints (fromast.sml, reduce, which the driver installs) *)
  val reduceHook : (term list * term option * term -> term * term option) ref = ref (fn (_, s, t) => (t, s))
  (* a primitive the oracle does not have (an OS-bound one the host is not asked for: Builtins.Unsupported), with the
     position of the application it was reached at: the run ends with an `oracle gap` line (specmain.sml) *)
  exception UnsupportedAt of int * string
  exception SettleFailed
  (* reading 126.rebind in Rune's form (`engine variable`, spec/rune/rune.rs): the patterns of a val rec bind their
     identifiers as variables, so the valbind of rule 126 is evaluated in E + {vid |-> ((), v)} for every vid the patterns
     bind, as rule 26's C + VE gives them status v statically; under the book's form (`engine constructor`) E is as written *)
  val rebind = ref false
  (* reading E.default in the sml97 layer's form (`engine declaration`, HaMLet's bound): an overloaded identifier or
     constant is defaulted at the end of the innermost value declaration it occurs in; under `engine topdec` (reading
     E.topdec of the Rune layer) the driver defaults at the end of the top-level declaration alone (specmain.sml, settle) *)
  val ovlBound = ref ""
  (* reading 8.batch (specmain.sml): the driver elaborates the whole program before any of it runs and hands the
     Programs rules the derivation of each |-STAT topdec premise it already has, keyed by the phrase *)
  val staticMemo : (string * term -> (term list * term option * deriv) option) ref = ref (fn _ => NONE)

  (* ---- the record of the last primitive failure (the oracle's error line) ---- *)
  type failure = {pos : int, rule : int, label : string, inst : int, text : string, reason : string, phrase : term}
  val lastFailure : failure option ref = ref NONE
  val undefinedReason : string option ref = ref NONE     (* the message of the last B.Undefined caught *)
  fun takeReason (dflt : string) : string =
    let val r = (case !undefinedReason of SOME m => m | NONE => (case !SpecUnify.reason of SOME m => m | NONE => dflt))
    in undefinedReason := NONE; SpecUnify.reason := NONE; r end
  fun clearReason () = (undefinedReason := NONE; SpecUnify.reason := NONE)

  (* ---- metavariable environments of a rule application ---- *)
  (* A rule's metavariables are numbered once from its text (rinfo: infoOf), and an application is an array of slots, one
     per metavariable, filled with a fresh variable of the metavariable's sorts when first read (the gate's remedy (b)); a
     name the text does not have (the vector X^(k) of a sequence X1 ... Xn, k when no vector is written) goes to the
     extra list.  The judgement calls and the conclusion of a rule are compiled once (codeOf, below), so that the hot
     path reads a slot by its index and calls an operation's implementation directly; the side conditions keep the
     interpretive inst over the rule text, which finds a slot by its name. *)
  type env = {slots : term option array, info : rinfo, extra : (string * term) list ref}

  fun infoOf (r : rule) : rinfo =
    case !(#info r) of
      SOME i => i
    | NONE =>
        let
          fun callMetas (jc : jcall) =
            List.concat (List.map metasOf (#ins jc)) @ metasOf (#phrase jc) @ List.concat (List.map metasOf (#outs jc))
            @ (case #st jc of SOME (s, s') => metasOf s @ metasOf s' | NONE => [])
          val ms = callMetas (#concl r) @ List.concat (List.map (fn PJ {call, ...} => callMetas call | PFam {call, ...} => callMetas call | PS {cond, ...} => metasOf cond) (#prems r))
          val names = List.foldl (fn (m, acc) => if List.exists (fn x => x = m) acc then acc else acc @ [m]) [] ms
          val names = if List.exists isVector names andalso not (List.exists (fn x => x = "k") names) then names @ ["k"] else names
          val indexed = ListPair.zip (List.tabulate (List.length names, fn i => i), names)
          val info = {names = Vector.fromList names, sorts = Vector.fromList (List.map RsParse.sortsOfMeta names),
                      vectors = List.mapPartial (fn (i, n) => if isVector n then SOME i else NONE) indexed,
                      k = (case List.find (fn (_, n) => n = "k") indexed of SOME (i, _) => i | NONE => ~1)}
        in #info r := SOME info; info end

  fun slotOf (info : rinfo, n : string) : int =
    let val v = #names info val len = Vector.length v
        fun go i = if i >= len then ~1 else if Vector.sub (v, i) = n then i else go (i + 1)
    in go 0 end
  (* the slot of a rule-text occurrence "$name", without allocating the name *)
  fun slotOfMeta (info : rinfo, dn : string) : int =
    let val v = #names info val len = Vector.length v val dl = String.size dn - 1
        fun same (m : string) = String.size m = dl andalso (let fun go i = i >= dl orelse (String.sub (m, i) = String.sub (dn, i + 1) andalso go (i + 1)) in go 0 end)
        fun go i = if i >= len then ~1 else if same (Vector.sub (v, i)) then i else go (i + 1)
    in go 0 end
  fun newEnv (info : rinfo) : env = {slots = Array.array (Vector.length (#names info), NONE), info = info, extra = ref []}
  fun varAt (env : env, i : int) : term =
    case Array.sub (#slots env, i) of
      SOME t => t
    | NONE => let val v = newVar (Vector.sub (#names (#info env), i), Vector.sub (#sorts (#info env), i)) in Array.update (#slots env, i, SOME v); v end
  fun extraFor (env : env, n : string) : term =
    case List.find (fn (m, _) => m = n) (!(#extra env)) of
      SOME (_, t) => t
    | NONE => let val v = newVar (n, RsParse.sortsOfMeta n) in #extra env := (n, v) :: !(#extra env); v end
  fun varFor (env : env, n : string) : term =
    let val i = slotOf (#info env, n) in if i >= 0 then varAt (env, i) else extraFor (env, n) end
  fun lookupEnv (env : env, n : string) : term option =
    let val i = slotOf (#info env, n)
    in if i >= 0 then Array.sub (#slots env, i)
       else (case List.find (fn (m, _) => m = n) (!(#extra env)) of SOME (_, t) => SOME t | NONE => NONE) end
  fun envSet (env : env, n : string, t : term) : unit =
    let val i = slotOf (#info env, n)
    in if i >= 0 then Array.update (#slots env, i, SOME t)
       else #extra env := (n, t) :: List.filter (fn (m, _) => m <> n) (!(#extra env)) end
  (* a copy of the environment without the named metavariables (the locals of a forall, the member of an iteration, the
     skeleton of a recursive premise): what the copy binds afresh stays its own, as a filtered list did *)
  fun envWithout (env : env, names : string list) : env =
    let val slots = Array.tabulate (Array.length (#slots env), fn i => Array.sub (#slots env, i))
        val _ = List.app (fn n => let val i = slotOf (#info env, n) in if i >= 0 then Array.update (slots, i, NONE) else () end) names
    in {slots = slots, info = #info env, extra = ref (List.filter (fn (m, _) => not (List.exists (fn n => n = m) names)) (!(#extra env)))} end
  (* every metavariable the application has bound, by name: the slots that were read and the extras (the replay's witnesses) *)
  fun envBinds (env : env) : (string * term) list =
    List.mapPartial (fn i => case Array.sub (#slots env, i) of SOME t => SOME (Vector.sub (#names (#info env), i), t) | NONE => NONE)
                    (List.tabulate (Array.length (#slots env), fn i => i)) @ List.rev (!(#extra env))
  (* the metavariable of a rule-text occurrence "$name", without allocating the name unless the variable is new *)
  fun isMetaName (n : string) = String.size n > 1 andalso String.sub (n, 0) = #"$"
  fun isOpName (f : string) = String.size f > 0 andalso String.sub (f, 0) = #"@"
  fun varForMeta (env : env, dn : string) : term =
    let val i = slotOfMeta (#info env, dn) in if i >= 0 then varAt (env, i) else extraFor (env, String.extract (dn, 1, NONE)) end

  (* the name of the vector X^(k) that a sequence metavariable X1 / Xn belongs to *)
  fun seqBase (n : string) : string option =
    if String.size n > 1 andalso (String.isSuffix "1" n orelse String.isSuffix "n" n) andalso not (isVector n)
    then SOME (String.substring (n, 0, String.size n - 1)) else NONE
  fun vectorOf (env : env, base : string) : term list option =
    case lookupEnv (env, base ^ "^(k)") of
      SOME v => (case deref v of Con ("tys", xs) => SOME xs | _ => NONE)
    | NONE => NONE

  fun inst (env, t) =
    case t of
      Con (n, []) => if isMetaName n then varForMeta (env, n) else t
    | Con ("@+", [Con ("@+", [a, Con ("@ellipsis", [])]), b]) =>
        (* E1 + ... + En (rules 22, 121): the sum over the vector E^(k) the iterated side condition bound *)
        (case (a, b) of
           (Con (na, []), Con (nb, [])) =>
             (case (seqBase (String.extract (na, 1, NONE)), seqBase (String.extract (nb, 1, NONE))) of
                (SOME ba, SOME bb) =>
                  if ba = bb then
                    (case vectorOf (env, ba) of
                       SOME (e :: es) => List.foldl (fn (x, acc) => Con ("@+", [acc, x])) e es
                     | _ => Con ("@+", [Con ("@+", [inst (env, a), Con ("@ellipsis", [])]), inst (env, b)]))
                  else Con ("@+", [Con ("@+", [inst (env, a), Con ("@ellipsis", [])]), inst (env, b)])
              | _ => Con ("@+", [Con ("@+", [inst (env, a), Con ("@ellipsis", [])]), inst (env, b)]))
         | _ => Con ("@+", [Con ("@+", [inst (env, a), Con ("@ellipsis", [])]), inst (env, b)]))
    | Con ("@set", [a as Con (na, []), Con ("@ellipsis", []), b as Con (nb, [])]) =>
        (* {t1, ..., tn} (rule 78): the elements of the vector t^(k) *)
        (case seqVector (env, na, nb) of SOME xs => Con ("@set", xs) | NONE => Con ("@set", [inst (env, a), Con ("@ellipsis", []), inst (env, b)]))
    | Con ("@map", [a as Con (na, []), v1, Con ("@ellipsis", []), Con ("@ellipsis", []), b as Con (nb, []), vn]) =>
        (* {t1 |-> t, ..., tn |-> t} (rule 78): one entry per element of the vector *)
        (case seqVector (env, na, nb) of
           SOME xs => Con ("@map", List.concat (List.map (fn x => [x, inst (env, v1)]) xs))
         | NONE => Con ("@map", [inst (env, a), inst (env, v1), Con ("@ellipsis", []), Con ("@ellipsis", []), inst (env, b), inst (env, vn)]))
    | Con (f, xs) => Con (f, List.map (fn x => inst (env, x)) xs)
    | Map kvs => mapOf (List.map (fn (k, v) => (inst (env, k), inst (env, v))) (mapList kvs))
    | _ => t
  (* the vector X^(k) that the pair X1, Xn of an ellipsis stands for, once it is bound *)
  and seqVector (env : env, na : string, nb : string) : term list option =
    if isMetaName na andalso isMetaName nb then
      (case (seqBase (String.extract (na, 1, NONE)), seqBase (String.extract (nb, 1, NONE))) of
         (SOME ba, SOME bb) => if ba = bb then vectorOf (env, ba) else NONE
       | _ => NONE)
    else NONE

  (* a vector metavariable X^(k) that is now bound determines k *)
  fun syncVectors (env : env) =
    let
      fun setK (len : int) =
        (case lookupEnv (env, "k") of
           SOME kv => (case deref kv of Var _ => ignore (SpecUnify.unify (kv, ofInt len)) | _ => ())
         | NONE => envSet (env, "k", ofInt len))
      fun sync (v : term) = (case deref v of Con ("tys", xs) => setK (List.length xs) | _ => ())
    in
      List.app (fn i => case Array.sub (#slots env, i) of SOME v => sync v | NONE => ()) (#vectors (#info env));
      List.app (fn (n, v) => if isVector n then sync v else ()) (!(#extra env))
    end

  (* ---- evaluation of the book's operations ---- *)
  fun eval (t : term) : term =
    case t of
      Con ("@pos", [p, x]) => Con ("@pos", [p, eval x])
    | Con (f, xs) =>
        if isOpName f then B.call (String.extract (f, 1, NONE), List.map eval xs)
        else Con (f, List.map eval xs)
    | Map kvs => mapOf (List.map (fn (k, v) => (eval k, eval v)) (mapList kvs))
    | Var _ => derefRaw t
    | _ => t

  exception NotPattern
  fun patternOf (t : term) : term =        (* a term used in unification mode *)
    case t of
      Con ("@pos", [p, x]) => Con ("@pos", [p, patternOf x])
    | Con ("@map", args) => let fun go (k :: v :: rest) = (eval k, patternOf v) :: go rest | go _ = [] in mapOf (go args) end
    | Con ("@set", xs) => setOf (List.map patternOf xs)
    | Con ("@+", [Map ME, x]) => patternOf x
    | Con ("@+", [x, Map ME]) => patternOf x
    | Con ("@Match", []) => B.enMatch
    | Con ("@Bind", []) => B.enBind
    | Con ("@exn", []) => B.basic B.tExn
    | Con (f, xs) => if isOpName f then raise NotPattern else Con (f, List.map patternOf xs)
    | Map kvs => Map (mapMapv (fn (_, v) => patternOf v) kvs)
    | _ => t
  fun isPattern t = (patternOf t; true) handle NotPattern => false

  (* ---- the compiled forms (rules.sml, ct): a judgement call or a conclusion, built once per rule ---- *)
  fun hasEllipsis t = (case t of Con ("@ellipsis", []) => true | Con (_, xs) => List.exists hasEllipsis xs
                               | Map kvs => mapExists (fn (k, v) => hasEllipsis k orelse hasEllipsis v) kvs | _ => false)
  fun groundText t = (case t of Con (n, xs) => not (isMetaName n) andalso not (isOpName n) andalso List.all groundText xs
                              | Map kvs => mapAll (fn (k, v) => groundText k andalso groundText v) kvs | _ => true)
  fun compile (info : rinfo, t : term) : ct =
    if hasEllipsis t then CRaw t
    else if groundText t then CLit t
    else (case t of
            Con (n, []) => if isMetaName n then (let val i = slotOfMeta (info, n) in if i >= 0 then CMeta i else CRaw t end)
                           else if isOpName n then COp (n, B.resolve (String.extract (n, 1, NONE)), []) else CLit t
          | Con (f, xs) => if isOpName f then COp (f, B.resolve (String.extract (f, 1, NONE)), List.map (fn x => compile (info, x)) xs)
                           else CCon (f, List.map (fn x => compile (info, x)) xs)
          | Map kvs => CMap (List.map (fn (k, v) => (compile (info, k), compile (info, v))) (mapList kvs))
          | _ => CLit t)
  (* inst, eval and patternOf over the compiled form, with the same results *)
  fun instC (env : env, c : ct) : term =
    case c of
      CMeta i => varAt (env, i)
    | CLit t => t
    | CCon (f, xs) => Con (f, List.map (fn x => instC (env, x)) xs)
    | COp (f, _, xs) => Con (f, List.map (fn x => instC (env, x)) xs)
    | CMap kvs => mapOf (List.map (fn (k, v) => (instC (env, k), instC (env, v))) kvs)
    | CRaw t => inst (env, t)
  fun evalC (env : env, c : ct) : term =
    case c of
      CMeta i => derefRaw (varAt (env, i))
    | CLit t => t
    | CCon (f, xs) => Con (f, List.map (fn x => evalC (env, x)) xs)
    | COp (_, impl, xs) => impl (List.map (fn x => evalC (env, x)) xs)
    | CMap kvs => mapOf (List.map (fn (k, v) => (evalC (env, k), evalC (env, v))) kvs)
    | CRaw t => eval (inst (env, t))
  fun patC (env : env, c : ct) : term =
    case c of
      CMeta i => varAt (env, i)
    | CLit t => t
    | CCon (f, xs) => Con (f, List.map (fn x => patC (env, x)) xs)
    | COp ("@map", _, args) => let fun go (k :: v :: rest) = (evalC (env, k), patC (env, v)) :: go rest | go _ = [] in mapOf (go args) end
    | COp ("@set", _, xs) => setOf (List.map (fn x => patC (env, x)) xs)
    | COp ("@+", _, [CLit (Map ME), x]) => patC (env, x)
    | COp ("@+", _, [x, CLit (Map ME)]) => patC (env, x)
    | COp ("@Match", _, []) => B.enMatch
    | COp ("@Bind", _, []) => B.enBind
    | COp ("@exn", _, []) => B.basic B.tExn
    | COp _ => raise NotPattern
    | CMap kvs => mapOf (List.map (fn (k, v) => (instC (env, k), patC (env, v))) kvs)
    | CRaw t => patternOf (inst (env, t))
  (* a sequence X1 ... Xn in a conclusion's phrase (open longstrid1 ... longstridn): unifyPhrase's own path *)
  fun seqPhrase (t : term) : bool =
    (case t of
       Con (_, ps) =>
         let fun pair (a, b) =
                   isMetaName a andalso isMetaName b andalso
                   (case (seqBase (String.extract (a, 1, NONE)), seqBase (String.extract (b, 1, NONE))) of
                      (SOME ba, SOME bb) => ba = bb andalso String.isSuffix "1" a andalso String.isSuffix "n" b
                    | _ => false)
             fun pairs (Con (a, []) :: (rest as Con (b, []) :: _)) = pair (a, b) orelse pairs rest
               | pairs (_ :: rest) = pairs rest
               | pairs [] = false
         in pairs ps end
     | _ => false)
  fun codeOf (r : rule, call : jcall) : jcode =
    case !(#code call) of
      SOME c => c
    | NONE =>
        let val info = infoOf r
            val c = {ins = List.map (fn t => compile (info, t)) (#ins call), phrase = compile (info, #phrase call), seq = seqPhrase (#phrase call),
                     outs = List.map (fn t => compile (info, t)) (#outs call),
                     st = (case #st call of SOME (s, s') => SOME (compile (info, s), compile (info, s')) | NONE => NONE)}
        in #code call := SOME c; c end

  (* dynamic values are DAGs of closures: never resolved or printed (the phase is set by main.sml) *)
  val dynamicPhase = Term.dynamicPhase
  fun mismatch (a : term, b : term) : string =
    if !dynamicPhase then takeReason "no match" else takeReason ("type mismatch: " ^ toString (SpecUnify.resolve a) ^ " vs " ^ toString (SpecUnify.resolve b))

  (* ---- delayed side conditions ---- *)
  datatype outcome = Done of bool | Delayed
  val pending : (SpecUnify.mark * env * term * string) list ref = ref []
  fun pendingUndo (m : SpecUnify.mark) = pending := List.filter (fn (m', _, _, _) => m' <= m) (!pending)
  fun undoTo m = (SpecUnify.undo m; pendingUndo m)

  fun tryEval (env, t) : term option =
    SOME (eval (inst (env, t))) handle B.Unknown _ => NONE

  fun unifyNoted (a, b) : bool =
    SpecUnify.unify (a, b) orelse (case !SpecUnify.reason of SOME _ => false | NONE => (SpecUnify.reason := SOME (mismatch (a, b)); false))

  fun evalCondK (env : env, cond : term, kind : kind) : outcome =
    (case cond of
       Con ("@=", [Con ("@lookup", [cls, e, key]), pat]) =>
         (* E(longtyconi) = (ti, VEi), i = 1..n (rule 78): the lookup once per element of the vector longtycon^(k), the
            pattern's vectors t^(k) and VE^(k) collecting the results *)
         (case tryEval (env, key) of
            SOME kv => (case deref kv of Con ("tys", xs) => familyLookup (env, cls, e, xs, pat) | _ => evalCondK1 (env, cond, kind))
          | NONE => evalCondK1 (env, cond, kind))
     | Con ("@=", [l as Con (n, []), _]) =>
         (* phi = {...} (rules 64, 78): a realisation maps a type name to a type function of its arity (5.2) *)
         if isMetaName n andalso RsParse.classOf (String.extract (n, 1, NONE)) = "Realisation" then
           (case evalCondK1 (env, cond, kind) of
              Done true => (case tryEval (env, l) of SOME phiV => (B.checkRealisation phiV; Done true) | NONE => Done true)
            | r => r)
         else evalCondK1 (env, cond, kind)
     | _ => evalCondK1 (env, cond, kind))
    handle B.Undefined m => (undefinedReason := SOME m; Done false)
  and familyLookup (env : env, cls : term, e : term, xs : term list, pat : term) : outcome =
    (case tryEval (env, e) of
       NONE => Delayed
     | SOME ev =>
         let
           val vecs = List.filter isVector (metasOf pat)
           val results : (string * term list ref) list = List.map (fn v => (v, ref [])) vecs
           fun substMeta (t, pairs) =
             (case t of
                Con (m, []) => (case List.find (fn (v, _) => "$" ^ v = m) pairs of SOME (_, x) => x | NONE => t)
              | Con (f, ts) => Con (f, List.map (fn x => substMeta (x, pairs)) ts)
              | Map kvs => mapOf (List.map (fn (k, v) => (substMeta (k, pairs), substMeta (v, pairs))) (mapList kvs))
              | _ => t)
           fun one x =
             let val r = B.call ("lookup", [cls, ev, x])
                 val fresh = List.map (fn v => (v, newVar (baseName v, RsParse.sortsOfMeta (baseName v)))) vecs
                 val ok = SpecUnify.unify (patternOf (inst (env, substMeta (pat, fresh))), r)
             in if ok then List.app (fn (v, x') => (case List.find (fn (w, _) => w = v) results of SOME (_, l) => l := !l @ [x'] | NONE => ())) fresh
                else (undefinedReason := SOME ("type " ^ Pretty.id x ^ " is not a flexible type of the signature"); raise B.Undefined "family")
             end
         in
           (List.app one xs;
            List.app (fn (v, l) => ignore (SpecUnify.unify (varFor (env, v), Con ("tys", !l)))) results;
            syncVectors env;
            Done true)
           handle B.Undefined _ => Done false
         end)
  and evalCondK1 (env : env, cond : term, kind : kind) : outcome =
    (case cond of
       Con ("@=", [l, r]) =>
         (case kind of
            KFun true =>      (* L := R *)
              (case tryEval (env, r) of
                 NONE => Delayed
               | SOME rv => if isPattern (inst (env, l)) then Done (unifyNoted (patternOf (inst (env, l)), rv))
                            else (case tryEval (env, l) of SOME lv => Done (unifyNoted (lv, rv)) | NONE => Delayed))
          | KFun false =>     (* R := L *)
              (case tryEval (env, l) of
                 NONE => Delayed
               | SOME lv => if isPattern (inst (env, r)) then Done (unifyNoted (lv, patternOf (inst (env, r))))
                            else (case tryEval (env, r) of SOME rv => Done (unifyNoted (lv, rv)) | NONE => Delayed))
          | _ =>
         (case (tryEval (env, l), tryEval (env, r)) of
            (SOME lv, SOME rv) => Done (unifyNoted (lv, rv))
          | (NONE, SOME rv) => if isPattern (inst (env, l)) then Done (unifyNoted (patternOf (inst (env, l)), rv)) else Delayed
          | (SOME lv, NONE) => if isPattern (inst (env, r)) then Done (unifyNoted (lv, patternOf (inst (env, r)))) else Delayed
          | (NONE, NONE) => Delayed))
     | _ => evalCond (env, cond))
    handle B.Undefined m => (undefinedReason := SOME m; Done false)
  and evalCond (env : env, cond : term) : outcome =
    (case cond of
       Con ("@=", [l, r]) =>
         (case (tryEval (env, l), tryEval (env, r)) of
            (SOME lv, SOME rv) => Done (unifyNoted (lv, rv))
          | (NONE, SOME rv) => if isPattern (inst (env, l)) then Done (unifyNoted (patternOf (inst (env, l)), rv)) else Delayed
          | (SOME lv, NONE) => if isPattern (inst (env, r)) then Done (unifyNoted (lv, patternOf (inst (env, r)))) else Delayed
          | (NONE, NONE) => Delayed)
     | Con ("@<>", [l, r]) =>
         (case (tryEval (env, l), tryEval (env, r)) of
            (SOME lv, SOME rv) => (case (deref lv, deref rv) of (Var _, _) => Delayed | (_, Var _) => Delayed | _ => Done (not (equal (lv, rv))))
          | _ => Delayed)
     | Con ("@notin", [x, Con ("@Dom", [m])]) =>
         (* membership of a domain is a lookup, not the construction of the set (rules 34, 45, 135: Dom(C), Dom VE, Dom(E)) *)
         (case (tryEval (env, x), tryEval (env, m)) of
            (SOME xv, SOME mv) =>
              (case deref xv of
                 Var _ => Delayed
               | _ => let val kvs = (case deref mv of
                                       Map kvs => kvs
                                     | Con ("Context", [_, _, e]) => let val (_, _, ve) = B.envParts e in B.mapTreeOf ve end
                                     | Con ("Env", [_, _, ve]) => B.mapTreeOf ve
                                     | Con ("row", [m', _]) => B.mapTreeOf m'
                                     | Con ("State", [mem, _]) => B.mapTreeOf mem
                                     | _ => raise B.Undefined "Dom")
                      in Done (not (isSome (mapFind (kvs, xv)))) end)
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
          | Done false => (clearReason (); evalCond (env, b))
          | Delayed => (case evalCond (env, b) of Done true => Done true | _ => Delayed))
     | Con ("@forall", [pat, set, c]) =>
         (case tryEval (env, set) of
            NONE => Delayed
          | SOME sv =>
              let val locals = metasOf pat
                  fun each [] = Done true
                    | each (e :: es) =
                        let val env' = envWithout (env, locals)
                        in if SpecUnify.unify (patternOf (inst (env', pat)), e)
                           then (case evalCond (env', c) of Done true => each es | r => r)
                           else Done false
                        end
              in each (setElems sv) end)
     | Con ("@iterate", [c1, _]) =>
         (* C(longstrid1) = E1 ... C(longstridn) = En (rules 22, 121): the first member, once per element of the
            sequence's vector; the outputs of the members form the vector of their own base name *)
         let
           val metas = metasOf c1
           val inputs = List.mapPartial (fn m => case seqBase m of SOME b => (case vectorOf (env, b) of SOME xs => SOME (m, xs) | NONE => NONE) | NONE => NONE) metas
           val outputs = List.filter (fn m => (case seqBase m of SOME b => not (isSome (vectorOf (env, b))) | NONE => false)) metas
           fun isOutput n = List.exists (fn ov => ov = n) outputs
         in
           case inputs of
             [] => Delayed
           | (m, xs) :: _ =>
               let
                 val results =
                   List.map (fn x =>
                     let val env' = envWithout (env, m :: outputs)
                         val _ = envSet (env', m, x)
                     in case evalCond (env', c1) of
                          Done true => SOME (List.map (fn ov => varFor (env', ov)) outputs)
                        | _ => NONE
                     end) xs
               in
                 if List.all isSome results then
                   (List.app (fn (ov, i) =>
                      let val vs = List.map (fn r => List.nth (valOf r, i)) results
                      in case seqBase ov of SOME b => envSet (env, b ^ "^(k)", Con ("tys", vs)) | NONE => () end)
                      (ListPair.zip (outputs, List.tabulate (List.length outputs, fn i => i)));
                    Done true)
                 else Done false
               end
         end
     | Con ("@maximises", [te]) => (case tryEval (env, te) of SOME tev => (B.maximises tev; Done true) | NONE => Delayed)
     (* t admits equality / t does not admit equality (rules 70, 69): a name of rule 80 still undetermined is settled by the
        condition (reading 80.equality); otherwise the attribute is read (a type function: 4.4 over its body) *)
     | Con ("@admits", [t]) =>
         (case tryEval (env, t) of
            NONE => Delayed
          | SOME tv => if isFree tv then Delayed
                       else if B.isUndetermined tv then (B.settleEq (tv, true); Done true)
                       else Done (B.fcnAdmitsEq tv))
     | Con ("@not", [Con ("@admits", [t])]) =>
         (case tryEval (env, t) of
            NONE => Delayed
          | SOME tv => if isFree tv then Delayed
                       else if B.isUndetermined tv then (B.settleEq (tv, false); Done true)
                       else Done (not (B.fcnAdmitsEq tv)))
     (* X admits equality, if Y does (rule 64); t admits equality, if some ti does (rule 78) *)
     | Con ("@implies", [a, b]) =>
         (case admitsOf (env, a) of
            SOME false => Done true
          | SOME true => evalCond (env, b)
          | NONE => Delayed)
     | Con ("@wellformed", [x]) =>     (* phi(E) well-formed (rule 64): a datatype's name may only be realised by a type name (4.9) *)
         (case tryEval (env, x) of
            NONE => Delayed
          | SOME ev => if B.wellformed ev then Done true
                       else (undefinedReason := SOME ("datatype " ^ (case B.illformedAt ev of SOME n => n | NONE => "?") ^ " can only be identified with another type name"); Done false))
     | Con ("@>=<", [sg, e', e]) =>
         (case (tryEval (env, sg), tryEval (env, e)) of
            (SOME sgv, SOME ev) => Done (SpecUnify.unify (patternOf (inst (env, e')), Modules.sigMatch (sgv, ev)))
          | _ => Delayed)
     | Con ("@funsiginst", [phi, pat, e, e'']) =>
         (case (tryEval (env, phi), tryEval (env, e)) of
            (SOME phiv, SOME ev) =>
              let val (eArg, t', eRes) = Modules.funSigInst (phiv, ev)
              in Done (SpecUnify.unify (patternOf (inst (env, pat)), Con ("tuple", [eArg, Con ("Sig", [t', eRes])])) andalso SpecUnify.unify (patternOf (inst (env, e'')), eArg)) end
          | _ => Delayed)
     | _ => (case tryEval (env, cond) of SOME v => Done (equal (v, B.vBool true)) | NONE => Delayed))
    handle B.Undefined m => (undefinedReason := SOME m; Done false)
  (* the antecedent of an implication, read without settling: X admits equality, some Yi does *)
  and admitsOf (env : env, a : term) : bool option =
    case a of
      Con ("@admits", [Con ("@some", [v])]) =>
        (case tryEval (env, v) of SOME vv => (case deref vv of Con ("tys", xs) => SOME (List.exists B.fcnAdmitsEq xs) | _ => NONE) | NONE => NONE)
    | Con ("@admits", [t]) => (case tryEval (env, t) of SOME tv => if isFree tv then NONE else SOME (B.fcnAdmitsEq tv) | NONE => NONE)
    | _ => (case evalCond (env, a) of Done b => SOME b | Delayed => NONE)

  fun runSide (env : env, cond : term, kind : kind) : outcome =
    (case kind of
       KGen =>
         (case cond of
            Con ("@>", [sigma, pat]) =>
              (case tryEval (env, sigma) of
                 NONE => Delayed
               | SOME sv => Done (unifyNoted (patternOf (inst (env, pat)), B.instantiate sv)))
          | Con ("@in", [x, s]) =>
              (* t in {t1, ..., tn} (rule 78): reading 78.choice, the first ti that admits equality if any does, else t1; the
                 order is the specification's, not the set's *)
              (case inst (env, s) of
                 Con ("@set", xs) =>
                   if List.exists (fn x => case x of Con ("@ellipsis", []) => true | _ => isFree x) xs then Delayed
                   else let val cands = List.map eval xs
                            val pick = (case List.find B.fcnAdmitsEq cands of SOME t => t | NONE => List.hd cands)
                        in Done (unifyNoted (patternOf (inst (env, x)), pick)) end
               | _ => Delayed)
          | _ => Done false)
     | KFresh v =>
         let val x = varFor (env, v)
             val cls = RsParse.classOf v
             val _ = syncVectors env
             val arity = (case lookupEnv (env, "k") of SOME kv => (case deref kv of Int n => IntInf.toInt n | _ => 0) | NONE => 0)
             val tyconName = (case lookupEnv (env, "tycon") of SOME tc => (case deref tc of Str n => n | _ => "t") | NONE => "t")
             val name = (case cls of "Addr" => Atom ("a", fresh ()) | "ExName" => Atom ("en", fresh ()) | "TyName" => newTyName (tyconName, arity, false) | _ => Atom ("x", fresh ()))
             (* rule 80's t: its equality attribute is settled by rule 69 or 70 (reading 80.equality) *)
             val _ = if cls = "TyName" then B.markUndetermined name else ()
             val _ = (case (cls, lookupEnv (env, "vid")) of
                        ("ExName", SOME vid) => (case deref vid of Str n => nameExName (name, n) | _ => ())
                      | _ => ())
         in Done (SpecUnify.unify (x, name) andalso (case evalCond (env, cond) of Done false => false | _ => true)) end
     | _ => evalCondK (env, cond, kind))
    handle B.Undefined m => (undefinedReason := SOME m; Done false)

  (* the value identifiers the patterns of a valbind bind (for reading 126.rebind): every vid of an atomic pattern or a
     layered pattern; the longvid of a constructed pattern and the vid of an infixed construction are constructors *)
  fun recBoundVids (vb : term) : term list =
    let
      fun pat (t, acc) =
        case deref t of
          Con ("atpat/longvid", [v]) => (case deref v of Str _ => v :: acc | _ => acc)
        | Con ("pat/longvid atpat", [_, ap]) => pat (ap, acc)
        | Con ("pat/pat1 vid pat2", [p1, _, p2]) => pat (p2, pat (p1, acc))
        | Con (c, xs) => if String.isPrefix "pat/vid" c then (case xs of v :: rest => List.foldl pat (v :: acc) rest | [] => acc)
                         else List.foldl pat acc xs
        | _ => acc
      fun valbind (t, acc) =
        case deref t of
          Con ("valbind/pat = exp <and valbind>", [p, _, more]) => valbind (more, pat (p, acc))
        | Con ("<>", [x]) => valbind (x, acc)
        | _ => acc
    in List.rev (valbind (vb, [])) end
  fun rebindEnv (e : term, vb : term) : term =
    (case recBoundVids vb of
       [] => e
     | vids => B.plus (e, mapOf (List.map (fn v => (v, Con ("tuple", [Map ME, Con ("v", [])]))) vids)))

  (* ---- the search ---- *)
  (* The rules of a judgement, indexed by the constructor of their conclusion's phrase (the gate's remedy (a)): a call
     tries only the rules whose phrase can match the goal's, in rule order, so the members it starts are those the
     unification of every conclusion would have started, in the same order, and the premise-prefix sharing of runGroup
     is unchanged.  A rule whose phrase is a bare metavariable (rule 65) is in every group; a goal whose phrase is not a
     constructor (never, for a phrase of the grammar) tries every rule.  The tables are keyed by the judgement's key. *)
  type ruleIndex = {all : rule list, byCon : rule list StringMap.map, bare : rule list}
  val ruleTable : ruleIndex StringMap.map ref = ref StringMap.empty
  fun phraseCon (r : rule) : string option =
    (case #phrase (#concl r) of Con (f, _) => if isMetaName f then NONE else SOME f | _ => NONE)
  fun buildIndex (rs : rule list) : ruleIndex =
    let
      val cons = List.foldl (fn (r, acc) => case phraseCon r of SOME c => if List.exists (fn x => x = c) acc then acc else acc @ [c] | NONE => acc) [] rs
      val byCon = List.foldl (fn (c, m) => StringMap.insert (m, c, List.filter (fn r => case phraseCon r of SOME c' => c' = c | NONE => true) rs)) StringMap.empty cons
    in {all = rs, byCon = byCon, bare = List.filter (fn r => not (isSome (phraseCon r))) rs} end
  fun indexFor key =
    case StringMap.find (!ruleTable, key) of
      SOME ix => ix
    | NONE => let val ix = buildIndex (RsParse.rulesFor key) in ruleTable := StringMap.insert (!ruleTable, key, ix); ix end
  fun rulesFor key = #all (indexFor key)
  fun rulesForGoal (key : string, phrase : term) : rule list =
    let val ix = indexFor key
    in case deref phrase of
         Con (g, _) => (case StringMap.find (#byCon ix, g) of SOME rs => rs | NONE => #bare ix)
       | _ => #all ix
    end

  val judgTable : jdecl StringMap.map ref = ref StringMap.empty
  fun judgOf key =
    case StringMap.find (!judgTable, key) of
      SOME j => j
    | NONE => (case RsParse.findJudg key of
                 SOME j => (judgTable := StringMap.insert (!judgTable, key, j); j)
               | NONE => raise EngineError ("no judgement " ^ key))

  (* A member is a rule application in progress: its metavariable environment, the premises still to run,
     the threaded state, the kids of its derivation so far, its delayed side conditions and the position
     of its phrase (or of the nearest enclosing phrase that has one). *)
  type member = {r : rule, env : env, prems : prem list, state : term option, kids : deriv list, delayed : (term * string) list ref,
                 ins : term list, phrase : term, pos : int}

  (* A continuation receives the result of a judgement (outputs, state out, derivation).  The static phase passes
     functions.  The dynamic phase's tail-call schema (D7; `tail rule N` in the spec's execution section) passes frames:
     the group of members that wait for the result of a judgement called in tail position, as data, so that frames
     every result would pass through unchanged can be dropped at the next tail call (stripDead) and a loop runs in
     bounded space. *)
  datatype cont =
      K of term list * term option * deriv -> bool
    | KTail of {group : member list, jc : jdecl, depth : int, next : cont}

  val dynDerivCap = ref 1000        (* --derive dyn: below this depth the derivation is built and no tail call is made *)
  val dynCapped = ref false         (* a tail call was made while deriving: the tree below it is not kept *)
  val dynBase : SpecUnify.mark ref = ref 0   (* the trail mark at the entry of the innermost dynamic judgement (solveFirst) *)
  val tailCalls = ref 0
  val framesPushed = ref 0
  val framesStripped = ref 0
  (* A tail call and a delivery to a frame unwind the stack to the driver of the innermost dynamic judgement (solveFirst),
     which runs them from its own frame: the stack then holds only the nesting of the premises not in tail position.
     What the unwinding abandons is the alternatives of the rule groups passed through, which the dynamic phase does not
     revisit (its first derivation is its only one). *)
  exception TailCall of string * term list * term * term option * int * int * cont
  exception Deliver of member list * jdecl * int * cont * (term list * term option * deriv)

  fun noteFail (m : member, text : string, reason : string) =
    lastFailure := SOME {pos = #pos m, rule = #number (#r m), label = #label (#r m), inst = #inst (#r m), text = text, reason = reason, phrase = #phrase m}

  (* the reason a side condition failed, where the condition's shape says more than the unifier: the duplicate variable of
     rules 39 and 45, the explicit type variable rule 15 could not generalise, the type name rules 4 and 17 let escape *)
  fun explain (env : env, cond : term, text : string) : string =
    let
      fun names (t : term) = String.concatWith ", " (List.map (fn x => toString (SpecUnify.resolve x)) (setElems t))
      fun quoted t = "'" ^ toString t ^ "'"
      fun flexible (ltc : term) = (clearReason (); "type " ^ Pretty.id ltc ^ " is not a flexible type of the signature")
    in
      (case cond of
         Con ("@=", [Con ("@inter", [Con ("@Dom", [a]), Con ("@Dom", [b])]), Map ME]) =>
           (case (tryEval (env, Con ("@Dom", [a])), tryEval (env, Con ("@Dom", [b]))) of
              (SOME da, SOME db) =>
                (case setElems (setInter (da, db)) of
                   x :: _ => (case deref x of
                                Con ("dom", [Str what, k]) => (clearReason (); "duplicate specification of " ^ what ^ " " ^ quoted k)     (* rule 77 *)
                              | _ => "duplicate variable " ^ quoted x ^ " in pattern")
                 | [] => takeReason ("failed: " ^ text))
            | _ => takeReason ("failed: " ^ text))
       | Con ("@notin", [_, Con ("@of", [Str "T", _])]) =>     (* rule 64: t notin T of B *)
           (case lookupEnv (env, "longtycon") of SOME ltc => flexible ltc | NONE => takeReason ("failed: " ^ text))
       | Con ("@=", [Con ("@lookup", [Str "LongTyCon", _, ltc]), Con ("tuple", [Con (tn, []), _])]) =>     (* rule 64: E(longtycon) = (t, VE) *)
           if isMetaName tn andalso RsParse.classOf (String.extract (tn, 1, NONE)) = "TyName" then
             let val r = takeReason ("failed: " ^ text)
             in if String.isPrefix "unbound" r orelse String.isSubstring "flexible" r then r     (* rule 78's family names its own *)
                else (case tryEval (env, ltc) of SOME l => flexible l | NONE => r) end
           else takeReason ("failed: " ^ text)
       | Con ("@=", [Con ("@inter", [Con ("@set", [Con (na, []), Con ("@ellipsis", []), _]), tb as Con ("@of", [Str "T", _])]), Map ME]) =>     (* rule 78 *)
           (case (seqBase (String.extract (na, 1, NONE)), tryEval (env, tb)) of
              (SOME base, SOME tset) =>
                (case (vectorOf (env, base), vectorOf (env, "longtycon")) of
                   (SOME ts, SOME ltcs) =>
                     let fun find ([], _) = takeReason ("failed: " ^ text)
                           | find (t :: rest, l :: ls) = if setMember (t, tset) then flexible l else find (rest, ls)
                           | find _ = takeReason ("failed: " ^ text)
                     in find (ts, ltcs) end
                 | _ => takeReason ("failed: " ^ text))
            | _ => takeReason ("failed: " ^ text))
       | Con ("@implies", [Con ("@admits", [t]), Con ("@admits", [lam])]) =>     (* rule 64: Lambda alpha^(k). tau admits equality, if t does *)
           (case (lookupEnv (env, "longtycon"), tryEval (env, lam)) of
              (SOME ltc, SOME lv) => (clearReason (); "type " ^ Pretty.id ltc ^ " is an equality type but " ^ B.fcnText lv ^ " does not admit equality")
            | _ => takeReason ("failed: " ^ text))
       | Con ("@notin", [v, Con ("@Dom", [_])]) =>
           (case tryEval (env, v) of SOME x => (clearReason (); "duplicate variable " ^ quoted x ^ " in pattern") | NONE => takeReason ("failed: " ^ text))
       | Con ("@=", [Con ("@inter", [u, Con ("@tyvars", [ve])]), Map ME]) =>
           (case (tryEval (env, u), tryEval (env, Con ("@tyvars", [ve]))) of
              (SOME uv, SOME tv) => (clearReason (); "explicit type variable " ^ names (setInter (uv, tv)) ^ " cannot be generalised")
            | _ => takeReason ("failed: " ^ text))
       | Con ("@=", [Con ("@tyvars", [b]), Map ME]) =>     (* rules 87 and 89: tyvars B'' = {} (reading 87.free) *)
           (case tryEval (env, Con ("@tyvars", [b])) of
              SOME tv => (clearReason (); "the declaration contains a type variable that cannot be generalised: " ^ names tv)
            | NONE => takeReason ("failed: " ^ text))
       | Con ("@subset", [Con ("@tynames", [x]), tc]) =>
           (case (tryEval (env, Con ("@tynames", [x])), tryEval (env, tc)) of
              (SOME tn, SOME tcv) => (clearReason (); "local datatype " ^ names (setDiff (tn, tcv)) ^ " escapes its scope")
            | _ => takeReason ("failed: " ^ text))
       | _ => takeReason ("failed: " ^ text))
      handle B.Undefined _ => takeReason ("failed: " ^ text) | B.Unknown _ => takeReason ("failed: " ^ text)
    end

  fun sameCall (a : jcall, b : jcall) =
    #key a = #key b andalso #ins a = #ins b andalso #phrase a = #phrase b andalso #st a = #st b

  fun isDynamic (key : string) = String.isPrefix "dynamic/" key
  fun isPrograms (key : string) = String.isPrefix "programs/" key

  (* ---- the tail-call schema: which members, and whether a frame is needed ---- *)
  (* the sorts a bare output pattern accepts: a metavariable's classes, FAIL; NONE for any other pattern *)
  fun acceptSorts (t : term) : string list option =
    case t of
      Con (n, []) =>
        if String.isPrefix "$" n then (case SpecUnify.sortNames (RsParse.sortsOfMeta (String.extract (n, 1, NONE))) of [] => NONE | ss => SOME ss)
        else if n = "FAIL" then SOME ["FAIL"] else NONE
    | _ => NONE
  (* a member at its last premise, of a declared tail rule, with nothing delayed: its conclusion is the premise's result *)
  fun isTailMember (m : member) : bool =
    #tail (#r m) andalso (case #prems m of [PJ _] => true | _ => false) andalso List.null (!(#delayed m))
  (* a group's frame is dead for the judgement jc when every result jc can give is passed through unchanged: for each
     output sort, the first member in rule order that handles it (by its pattern, or by the exception convention, which
     returns the packet) is a tail member; an output pattern whose sorts are unknown keeps the frame *)
  fun frameDead (group : member list, jc : jdecl) : bool =
    case #outs jc of
      [out] =>
        (case acceptSorts out of
           NONE => false
         | SOME sorts =>
             List.all (fn s =>
               let fun first [] = false
                     | first (m :: ms) =
                         (case #prems m of
                            PJ {call, ...} :: _ =>
                              (case #outs call of
                                 [pat] =>
                                   (case acceptSorts pat of
                                      NONE => false
                                    | SOME ss =>
                                        if List.exists (fn x => x = s) ss then isTailMember m
                                        else if s = "Pack" andalso #packets jc andalso not (#exempt (#r m)) then true
                                        else first ms)
                               | _ => false)
                          | _ => false)
               in first group end) sorts)
    | _ => false
  fun stripDead (k : cont, jc : jdecl) : cont =
    case k of
      KTail {group, next, ...} => if frameDead (group, jc) then (framesStripped := !framesStripped + 1; stripDead (next, jc)) else k
    | _ => k

  (* the output of a rule application *)
  fun finish (m : member, outs : term list, sOut : term option, k : cont) : bool =
    let
      fun retry [] = true
        | retry ((cnd, text) :: rest) =
            (case evalCond (#env m, cnd) of
               Done true => retry rest
             | Done false => (noteFail (m, text, explain (#env m, cnd, text)); false)
             | Delayed => (pending := (SpecUnify.mark (), #env m, cnd, text) :: !pending; retry rest))
      val r = #r m
      val kids = if isPrograms (#key (#concl r)) then (if !keepProgDeriv then #kids m else [])
                 else if !keepDynDeriv orelse not (isDynamic (#key (#concl r))) then #kids m else []
      val d = D {rule = #number r, label = #label r, inst = #inst r, key = #key (#concl r), ins = #ins m, phrase = #phrase m, outs = outs, kids = kids,
                 binds = if !keepBinds then envBinds (#env m) else []}
    in retry (List.rev (!(#delayed m))) andalso (applied := !applied + 1; apply (k, (outs, sOut, d))) end

  and conclude (m : member, k : cont) : bool =
    let
      val r = #r m
      val c = #concl r
      val j = judgOf (#key c)
      val code = codeOf (r, c)
      val outs = List.map (fn t => evalC (#env m, t)) (#outs code)
      val sOut = (case #st code of SOME (_, s') => SOME (evalC (#env m, s')) | NONE => if #state j then #state m else NONE)
    in finish (m, outs, sOut, k) end
    handle B.Unknown _ => false | B.Undefined msg => (noteFail (m, "conclusion", msg); false)

  (* deliver a result to a continuation: a function, or a frame's group of members *)
  and apply (k : cont, r : term list * term option * deriv) : bool =
    case k of
      K f => f r
    | KTail {group, jc, depth, next} => raise Deliver (group, jc, depth, next, r)

  (* run the leading side conditions of a member; NONE when one fails.  Reading 101.state: the premise APPLY(b, v) = v'/p
     of rule 101 runs with the member's state in Builtins.applyState, so that a state primitive reads the memory the
     convention has threaded to it and leaves the memory it made in applyStateOut, which becomes the member's state. *)
  and advanceSides (m : member) : member option =
    case #prems m of
      PS {cond, kind, text, ...} :: rest =>
        (clearReason ();
         (case cond of Con ("@=", [Con ("@APPLY", _), _]) => (B.applyState := #state m; B.applyStateOut := NONE) | _ => ());
         B.lastOvlVars := [];
         case (runSide (#env m, cond, kind) handle B.Unsupported n => raise UnsupportedAt (#pos m, n)) of
           Done true =>
             let val state' = (case (cond, !B.applyStateOut) of (Con ("@=", [Con ("@APPLY", _), _]), SOME s') => (B.applyStateOut := NONE; SOME s') | _ => #state m)
                 (* an overloaded identifier instantiated by a generator (rule 2): recorded with its position for reading E.classes *)
                 val _ = (case (!B.lastOvlVars, deref (#phrase m)) of
                            (vs as _ :: _, Con ("atexp/longvid", [id])) => (case deref id of Str vid => List.app (fn v => B.ovlRecords := (#pos m, vid, v) :: !B.ovlRecords) vs | _ => ())
                          | _ => ())
                 val _ = B.lastOvlVars := []
             in syncVectors (#env m); advanceSides {r = #r m, env = #env m, prems = rest, state = state', kids = #kids m, delayed = #delayed m, ins = #ins m, phrase = #phrase m, pos = #pos m} end
         | Done false => (noteFail (m, text, explain (#env m, cond, text)); NONE)
         | Delayed => ((#delayed m) := (cond, text) :: !(#delayed m);
                       advanceSides {r = #r m, env = #env m, prems = rest, state = #state m, kids = #kids m, delayed = #delayed m, ins = #ins m, phrase = #phrase m, pos = #pos m}))
    | _ => SOME m

  and advance (m : member, state, kid) : member =
    {r = #r m, env = #env m, prems = List.tl (#prems m), state = state, kids = #kids m @ [kid], delayed = #delayed m, ins = #ins m, phrase = #phrase m, pos = #pos m}

  (* unify a rule's conclusion phrase with the goal: a sequence X1 ... Xn of the production (open longstrid1 ... longstridn)
     stands for one argument Con ("seq", xs) of the goal, which binds X1, Xn and the vector X^(k) *)
  and unifyPhrase (env : env, pat : term, goal : term) : bool =
    let
      fun seqPair (p1, pn) =
        (case (p1, pn) of
           (Con (a, []), Con (b, [])) =>
             if String.isPrefix "$" a andalso String.isPrefix "$" b then
               (case (seqBase (String.extract (a, 1, NONE)), seqBase (String.extract (b, 1, NONE))) of
                  (SOME ba, SOME bb) => if ba = bb andalso String.isSuffix "1" a andalso String.isSuffix "n" b then SOME ba else NONE
                | _ => NONE)
             else NONE
         | _ => NONE)
      fun args (p1 :: pn :: ps, x :: xs) =
            (case (seqPair (p1, pn), deref x) of
               (SOME base, Con ("seq", items)) =>
                 not (List.null items) andalso
                 SpecUnify.unify (varFor (env, base ^ "1"), List.hd items) andalso SpecUnify.unify (varFor (env, base ^ "n"), List.last items) andalso
                 (envSet (env, base ^ "^(k)", Con ("tys", items)); true) andalso args (ps, xs)
             | _ => SpecUnify.unify (inst (env, p1), x) andalso args (pn :: ps, xs))
        | args (p :: ps, x :: xs) = SpecUnify.unify (inst (env, p), x) andalso args (ps, xs)
        | args ([], []) = true
        | args _ = false
    in
      case (pat, deref goal) of
        (Con (f, ps), Con (g, xs)) => if String.isPrefix "$" f then SpecUnify.unify (inst (env, pat), goal) else f = g andalso args (ps, xs)
      | _ => SpecUnify.unify (inst (env, pat), goal)
    end
  (* the same over the compiled phrase: a constructor that is not the goal's costs one comparison and no binding *)
  and unifyPhraseC (env : env, code : jcode, pat : term, goal : term) : bool =
    if #seq code then unifyPhrase (env, pat, goal)
    else (case (#phrase code, deref goal) of
            (CCon (f, ps), Con (g, xs)) => f = g andalso unifyArgs (env, ps, xs)
          | (CLit (Con (f, ps)), Con (g, xs)) => f = g andalso List.length ps = List.length xs andalso SpecUnify.unifyList (ps, xs)
          | (c, _) => SpecUnify.unify (instC (env, c), goal))
  and unifyArgs (env, p :: ps, x :: xs) = SpecUnify.unify (instC (env, p), x) andalso unifyArgs (env, ps, xs)
    | unifyArgs (_, [], []) = true
    | unifyArgs _ = false

  and solve (key : string, ins : term list, phrase : term, sIn : term option, depth : int, pos : int, k : cont) : bool =
    (case deref phrase of
       (* a topdec the front end rejected (the restrictions of 2.9 and 3.5 over the AST, fromast.sml), named as a phrase
          of its class so that the Programs rules take it: no derivation, and the front end's message is the failure *)
       Con ("topdec/rejected", [Int p, Str m]) =>
         (lastFailure := SOME {pos = IntInf.toInt p, rule = 0, label = "", inst = 0, text = "", reason = m, phrase = phrase}; false)
     | Con ("dec/val tyvarseq valbind", _) =>
         if !ovlBound = "declaration" andalso key = "static/dec" then
           (* reading E.default, HaMLet's bound: the overloaded identifiers and constants typed inside this value
              declaration (the records since its start) are defaulted when it has elaborated; the binding is on the trail *)
           let val (mo, ms) = (List.length (!B.ovlRecords), List.length (!B.sconRecords))
           in solve1 (key, ins, phrase, sIn, depth, pos,
                      K (fn r => (B.defaultRecordsSince (mo, ms); apply (k, r))))
           end
         else solve1 (key, ins, phrase, sIn, depth, pos, k)
     | _ => solve1 (key, ins, phrase, sIn, depth, pos, k))
  and solve1 (key : string, ins : term list, phrase : term, sIn : term option, depth : int, pos : int, k : cont) : bool =
    let
      val rs = rulesForGoal (key, phrase)
      val pos = (case posOf phrase of SOME p => p | NONE => pos)
      val ins = if !rebind andalso key = "dynamic/valbind"
                then (case (deref phrase, ins) of (Con ("valbind/rec valbind", [vb]), [e]) => [rebindEnv (e, vb)] | _ => ins)
                else ins
      (* start every rule: unify its conclusion with the call (the phrase first: it is what tells the rules apart) *)
      val members =
        List.mapPartial (fn r =>
          let
            val _ = attempts := !attempts + 1
            val env = newEnv (infoOf r)
            val c = #concl r
            val code = codeOf (r, c)
            val m0 = SpecUnify.mark ()
            fun unifyIns ([], []) = true
              | unifyIns (p :: ps, a :: rest) = SpecUnify.unify (patC (env, p), a) andalso unifyIns (ps, rest)
              | unifyIns _ = false
            val ok = unifyPhraseC (env, code, #phrase c, phrase) andalso unifyIns (#ins code, ins) andalso
                     (case (#st code, sIn) of (SOME (s, _), SOME st) => SpecUnify.unify (instC (env, s), st) | _ => true)
          in
            if ok then
              (if !trace then print (String.concat (List.tabulate (Int.min (depth, 80), fn _ => " ")) ^ "try rule " ^ Int.toString (#number r) ^ "." ^ Int.toString (#inst r) ^ " on " ^ Pretty.phrase phrase ^ "\n") else ();
               SOME {r = r, env = env, prems = #prems r, state = sIn, kids = [], delayed = ref [], ins = ins, phrase = phrase, pos = pos})
            else (if !trace andalso (case (#phrase c, deref phrase) of (Con (f, _), Con (g, _)) => f = g | _ => false)
                  then print (String.concat (List.tabulate (Int.min (depth, 80), fn _ => " ")) ^ "rule " ^ Int.toString (#number r) ^ "." ^ Int.toString (#inst r) ^ " does not match " ^ Pretty.phrase phrase ^ " (pattern " ^ toString (#phrase c) ^ ")\n") else ();
                  undoTo m0; NONE)
          end) rs
    in runGroup (members, depth, k) end

  (* the first derivation of a judgement, with the choice points inside it dropped: the dynamic semantics *)
  and solveFirst (key, ins, phrase, sIn, depth, pos) : (term list * term option * deriv) option =
    let
      val mk = SpecUnify.mark ()
      val saved = !dynBase
      val _ = dynBase := mk
      val result = ref NONE
      (* the driver: a tail call or a frame delivery raised inside is run from here, after the stack has unwound *)
      fun run (f : unit -> bool) : bool =
        let
          val again = ref NONE
          val ok = f () handle TailCall (key', ins', phrase', sIn', depth', pos', k') =>
                                 (again := SOME (fn () => solve (key', ins', phrase', sIn', depth', pos', k')); false)
                             | Deliver (group, jc, depth', k', r) =>
                                 (again := SOME (fn () => deliver (group, jc, #env (List.hd group), true, r, depth', k')); false)
        in case !again of NONE => ok | SOME g => run g end
      val ok = run (fn () => solve (key, ins, phrase, sIn, depth, pos, K (fn r => (result := SOME r; true))))
               handle e => (dynBase := saved; raise e)
      val _ = dynBase := saved
    in
      if ok then (SpecUnify.truncate mk; !result) else NONE
    end

  (* members in rule order; those whose next premise is the same judgement call share one derivation of it *)
  and runGroup ([] : member list, depth, k : cont) = false
    | runGroup (members, depth, k) =
        let
          val members = List.mapPartial advanceSides members
        in
          case members of
            [] => false
          | m1 :: rest =>
              (case #prems m1 of
                 [] =>
                   let val mk = SpecUnify.mark ()
                   in conclude (m1, k) orelse (undoTo mk; runGroup (rest, depth, k)) end
               | PFam {call, text} :: _ =>
                   let
                     val mk = SpecUnify.mark ()
                     val env = #env m1
                     val insE = List.map (fn t => eval (inst (env, t))) (#ins call)
                     val phrases = (case eval (inst (env, #phrase call)) of Con ("tys", xs) => xs | t => raise EngineError ("family over " ^ toString t))
                     (* the family's output: a vector metavariable takes the results; a tuple takes them component by component
                        (an or-pattern's (VE, tau) of spec/ext/orpat.rs); any other pattern must equal every result *)
                     fun familyOut (pat : term, results : term list) : bool =
                       (case pat of
                          Con (n, []) => if String.isPrefix "$" n andalso isVector (String.extract (n, 1, NONE))
                                         then SpecUnify.unify (patternOf (inst (env, pat)), Con ("tys", results))
                                         else List.all (fn r => SpecUnify.unify (patternOf (inst (env, pat)), r)) results
                        | Con ("tuple", ps) =>
                            if List.all (fn r => case deref r of Con ("tuple", xs) => List.length xs = List.length ps | _ => false) results
                            then ListPair.all (fn (p, i) => familyOut (p, List.map (fn r => case deref r of Con (_, xs) => List.nth (xs, i) | _ => r) results))
                                              (ps, List.tabulate (List.length ps, fn i => i))
                            else false
                        | _ => List.all (fn r => SpecUnify.unify (patternOf (inst (env, pat)), r)) results)
                     fun iter ([], acc, kids') =
                           (familyOut (List.hd (#outs call), List.rev acc) orelse (noteFail (m1, text, mismatch (patternOf (inst (env, List.hd (#outs call))), Con ("tys", List.rev acc))); false)) andalso
                           runGroup ([{r = #r m1, env = env, prems = List.tl (#prems m1), state = #state m1, kids = kids', delayed = #delayed m1, ins = #ins m1, phrase = #phrase m1, pos = #pos m1}], depth, k)
                       | iter (ph :: phs, acc, kids') =
                           solve (#key call, insE, ph, NONE, depth + 1, #pos m1, K (fn (outs, _, d) => iter (phs, List.hd outs :: acc, kids' @ [d])))
                   in iter (phrases, [], #kids m1) orelse (undoTo mk; runGroup (rest, depth, k)) end
               | PS _ :: _ => raise EngineError "side condition after advanceSides"
               | PJ {call, ...} :: _ =>
                   let
                     val (shared, others) = List.partition (fn m => case #prems m of PJ {call = c', ...} :: _ => sameCall (call, c') | _ => false) members
                   in
                     if !dynamicPhase andalso isDynamic (#key call) andalso List.null others andalso List.exists isTailMember shared
                        andalso (not (!keepDynDeriv) orelse depth >= !dynDerivCap)
                     then runTail (shared, depth, k)
                     else let val mk = SpecUnify.mark ()
                          in runShared (shared, depth, k) orelse (undoTo mk; runGroup (others, depth, k)) end
                   end)
        end

  (* the judgement called by a tail member, in tail position: its result is the member's conclusion.  The group becomes a
     frame of the continuation unless every result passes through it (frameDead), in which case the frames above that are
     dead too are dropped; the trail above the enclosing judgement's entry (the bindings of this search's own
     metavariables, which no failure needs restored: the dynamic phase never backtracks into a completed judgement) is
     dropped; the member's record is not referenced afterwards.  The call is raised to the driver (solveFirst). *)
  and runTail (shared : member list, depth, k : cont) : bool =
    let
      val m1 = List.hd shared
      val (call, text) = (case #prems m1 of PJ {call, text, ...} :: _ => (call, text) | _ => raise EngineError "tail")
      val jc = judgOf (#key call)
      val env = #env m1
      val code = codeOf (#r m1, call)
      val args =
        SOME (List.map (fn t => evalC (env, t)) (#ins code),
              evalC (env, #phrase code),
              (case #st code of SOME (s, _) => SOME (evalC (env, s)) | NONE => if #state jc then #state m1 else NONE))
        handle B.Unknown _ => NONE | B.Undefined msg => (noteFail (m1, text, msg); NONE)
    in
      case args of
        NONE => false
      | SOME (insE, phraseE, sIn') =>
          let
            val _ = tailCalls := !tailCalls + 1
            val _ = if !keepDynDeriv then dynCapped := true else ()
            val k' = if frameDead (shared, jc) then stripDead (k, jc)
                     else (framesPushed := !framesPushed + 1; KTail {group = shared, jc = jc, depth = depth, next = k})
            val _ = SpecUnify.truncate (!dynBase)
          in raise TailCall (#key call, insE, phraseE, sIn', depth + 1, #pos m1, k') end
    end

  and runShared (shared : member list, depth, k : cont) : bool =
    let
      val m1 = List.hd shared
      val (call, recursive, text) = (case #prems m1 of PJ {call, recursive, text, ...} :: _ => (call, recursive, text) | _ => raise EngineError "shared")
      val jc = judgOf (#key call)
      val env = #env m1
      val code = codeOf (#r m1, call)
      (* the recursive premises (rules 17, 26): the input occurrence of the output metavariable is a skeleton *)
      val envIn = (case recursive of
                     SOME (v, _) => let val sk = B.skeleton (evalC (env, #phrase code))
                                        val e = envWithout (env, [v])
                                    in envSet (e, v, sk); e end
                   | NONE => env)
      val insE = List.map (fn t => evalC (envIn, t)) (#ins code)
      val phraseE = evalC (env, #phrase code)
      val sIn' = (case #st code of SOME (s, _) => SOME (evalC (env, s)) | NONE => if #state jc then #state m1 else NONE)
      val dyn = isDynamic (#key call)
      (* |-STAT and |-DYN from a rule of the Programs semantics (187-189): the premise takes its first derivation *)
      val crossing = #sem (#r m1) = "programs" andalso not (isPrograms (#key call))
      (* the strdec, sigdec or fundec premise of rules 87-89: the end of the top-level declaration (settleHook) *)
      val settling = #key (#concl (#r m1)) = "static/topdec" andalso #key call <> "static/topdec"
      (* the members whose premise is negated (rule 187's =/=>) hold when the judgement has no derivation *)
      val (negs, poss) = List.partition (fn m => case #prems m of PJ {call = c, ...} :: _ => #neg c | _ => false) shared
      fun negate () =
        if List.null negs then false
        else let val d = D {rule = 0, label = "=/=>", inst = 0, key = #key call, ins = insE, phrase = phraseE, outs = [], kids = [], binds = []}
                 val _ = (!negatedHook) call
             in runGroup (List.map (fn m => advance (m, #state m, d)) negs, depth, k) end
    in
      if dyn orelse crossing orelse not (List.null negs) then
        let
          val entering = dyn andalso not (!dynamicPhase)      (* into the dynamic semantics from the Programs rules *)
          val _ = if entering then (dynamicPhase := true; dynCapped := false) else ()
          val _ = if crossing andalso not dyn then lastFailure := NONE else ()
          val (phraseE, sIn') = if entering then (!reduceHook) (insE, sIn', phraseE) else (phraseE, sIn')
          val memo = if crossing andalso not dyn then (!staticMemo) (#key call, phraseE) else NONE
          val r = (case memo of
                     SOME r => SOME r
                   | NONE => (solveFirst (#key call, insE, phraseE, sIn', depth + 1, #pos m1) handle SettleFailed => NONE))
                  handle e => (if entering then dynamicPhase := false else (); raise e)
          val _ = if entering then dynamicPhase := false else ()
          val _ = (case r of SOME (outs, _, d) => if crossing then (!crossingHook) (#key call, outs, d) else () | NONE => ())
        in
          case r of
            SOME r' => if List.null poss then false else deliver (poss, jc, envIn, dyn, r', depth, k)
          | NONE => negate ()
        end
      else if settling then
        solve (#key call, insE, phraseE, sIn', depth + 1, #pos m1,
               K (fn (r as (outs, _, d)) => if (!settleHook) (#key call, outs, d) then deliver (shared, jc, envIn, dyn, r, depth, k) else raise SettleFailed))
      else solve (#key call, insE, phraseE, sIn', depth + 1, #pos m1, K (fn r => deliver (shared, jc, envIn, dyn, r, depth, k)))
    end
    handle B.Unknown _ => false
         | B.Undefined msg => ((case shared of m :: _ => noteFail (m, (case #prems m of PJ {text, ...} :: _ => text | _ => "premise"), msg) | [] => ()); false)

  (* the result of a shared judgement call, accepted into the members of its group *)
  and deliver (shared : member list, jc : jdecl, envIn : env, dyn : bool, (outs, sOut, d), depth, k : cont) : bool =
    let
      (* dynamic objects never contain unification variables (and may be huge DAGs: a closure's environment holds the
         closures before it): no walk, neither for a dynamic judgement nor for one of the Programs semantics, whose
         basis carries the dynamic one *)
      val ground = dyn orelse isPrograms (#key jc) orelse List.all SpecUnify.isGround outs
      (* accept the result into one member: its output patterns, its state, its recursion policy *)
      (* the form of a delivered value against a member's output pattern, before any unification: the values of the dynamic
         phase are ground and carry no rows, so a constructor pattern whose head is not the value's cannot match (the seven
         application rules 97-103 share E |- exp => v and are told apart by the operator's value: a closure keeps 102 and
         103, a basic value 101, a constructor 97) *)
      fun headOk (pat : term, v : term) : bool =
        (case pat of
           Con (f, _) => isMetaName f orelse isOpName f orelse (case deref v of Con (g, _) => f = g | _ => false)
         | _ => true)
      fun accept (m : member) : member option =
        let
          val envM = #env m
          val (callM, recM, textM) = (case #prems m of PJ {call, recursive, text, ...} :: _ => (call, recursive, text) | _ => raise EngineError "member")
        in
          if dyn andalso not (List.length (#outs callM) = List.length outs andalso ListPair.all headOk (#outs callM, outs)) then NONE else
          let
          val code = codeOf (#r m, callM)
          val outPats = List.map (fn t => patC (envM, t)) (#outs code)
          val _ = clearReason ()
          val ok = List.length outPats = List.length outs andalso SpecUnify.unifyList (outPats, outs)
        in
          if ok then
            let
              val okRec = (case recM of
                             SOME (v, pol) =>
                               let val sk = varFor (envIn, v) val real = varFor (envM, v)
                               in if pol = "equal" then SpecUnify.unify (sk, real) else Modules.agreeTyNames (sk, real) end
                           | NONE => true)
              val okSt = (case #st code of SOME (_, s') => (case sOut of SOME so => SpecUnify.unify (instC (envM, s'), so) | NONE => true) | NONE => true)
              val state' = (case #st callM of SOME _ => #state m | NONE => if #state jc then sOut else #state m)
            in if okRec andalso okSt then (syncVectors envM; SOME (advance (m, state', d)))
               else (noteFail (m, textM, takeReason ("failed: " ^ textM)); NONE) end
          else
            (if dyn then () else
               (case (outPats, outs) of
                  ([p], [ov]) => noteFail (m, textM, mismatch (p, ov))
                | _ => noteFail (m, textM, mismatch (Con ("tuple", outPats), Con ("tuple", outs))));
             NONE)
        end
        end
      fun isPacket () = #packets jc andalso (case outs of [pk] => isPack pk | _ => false)
      (* the exception convention: a member whose pattern rejects a packet returns the packet (rule 104 exempt); the rule
         is concluded from the premises up to the one that raised, whose derivation is the last kid (D7) *)
      fun abortWith (m : member) =
        let val st = (case (#prems m) of PJ {call = cm, ...} :: _ => (case #st cm of SOME _ => sOut | NONE => if #state jc then sOut else #state m) | _ => sOut)
        in finish (advance (m, st, d), [List.hd outs], st, k) end
      (* a packet delivered to a rule of the Programs semantics (rule 188): the driver's hook sees it *)
      val _ = (case (outs, shared) of
                 (pk :: _, m :: _) => if isPrograms (#key (#concl (#r m))) andalso isPack pk then (!packetHook) pk else ()
               | _ => ())
      fun sequential [] = false
        | sequential (m :: ms) =
            let val mk = SpecUnify.mark ()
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
                let val mk = SpecUnify.mark ()
                in case accept m of
                     SOME m' => collect (ms, m' :: acc)
                   | NONE => (undoTo mk;
                              if isPacket () andalso not (#exempt (#r m)) then
                                (let val mk2 = SpecUnify.mark () in abortWith m orelse (undoTo mk2; collect (ms, acc)) end)
                              else collect (ms, acc))
                end
        in collect (shared, []) end
      else sequential shared
    end
    handle B.Unknown _ => false
         | B.Undefined msg => ((case shared of m :: _ => noteFail (m, (case #prems m of PJ {text, ...} :: _ => text | _ => "premise"), msg) | [] => ()); false)

  (* ---- the pending list at the end of a top-level declaration ---- *)
  fun resolvePending () : (string * string) option =       (* NONE when every delayed condition holds; else (text, reason) *)
    let val ps = !pending
        val _ = pending := []
        fun go [] = NONE
          | go ((_, env, cnd, text) :: rest) =
              (clearReason ();
               case evalCond (env, cnd) of
                 Done true => go rest
               | Done false => SOME (text, explain (env, cnd, text))
               | Delayed => SOME (text, "undetermined: " ^ text))
    in go ps end

  (* ---- derivation statistics ---- *)
  fun stats (d : deriv) : int * int =   (* nodes, depth *)
    let fun go (D {kids, ...}, depth, (n, mx)) = List.foldl (fn (kd, acc) => go (kd, depth + 1, acc)) (n + 1, Int.max (mx, depth)) kids
    in go (d, 1, (0, 0)) end
end
