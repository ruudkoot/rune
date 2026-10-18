(* replay.sml -- the derivation replay (judge 4 of docs/plans/specification.md, Testing runespec; D8's "the engine's
   derivation trees for the nucleus programs replayed as proofs in HOL4"): a program's static derivation, as the
   engine built it, written as a HOL4 proof script DIR/Replay_<program>Script.sml over the generated theories
   SpecPrelude, SpecObj and SpecRules (prover.sml): one theorem per top-level declaration, `topdec_k :
   elab_topdec B topdec B'`, built forward, one step per derivation node:
     a node of rule N with the bindings b   =>   MATCH_MP (SPECL [the clause's variables under b] rule_N) (LIST_CONJ premises)
   where a judgement premise is the kid's theorem fitted to the premise (`fit`: both sides evaluated by EVAL, so
   that the operations the rule computes, plus, Clos, tynames, meet the values the engine printed, which the
   sorted maps and sets of the preludes make syntactically the same), a side condition is discharged by EVAL
   (`by_eval`), and a generator sigma > tau (reading 2.instantiate) by the witness the tree carries: the
   instantiation of the scheme, computed here by matching the scheme's body against the type (`gen`).
   The values are the engine's, resolved after the whole program ran (`--replay` keeps every node's bindings:
   engine.sml keepBinds), printed as the terms of SpecObj: positions dropped (deref), a free type variable as
   the type variable '?N of its number, a type name as TyName stamp arity equality, a closed row as its sorted
   association list; every environment value is a constant env_k of the script (hash-consed), so that the
   prelude's environment of 150 entries is parsed once.
   `runespec SPECS... PROG.sml --replay hol --out DIR`.  What the replay does not do: the dynamic semantics
   (no theorem about evaluation), the Modules rules whose witnesses are the engine's readings (54.names,
   5.6.match: rule 54's Phi, rule 63's renaming), and the indexed family of rule 46 (a type annotation with a
   type constructor applied to arguments). *)
structure Replay =
struct
  open Term Rules PIR
  structure P = RsParse
  structure E = Engine
  structure Pr = Prover

  exception Fail of string
  fun fail s = raise Fail s

  (* ---------- the values ---------- *)
  val envTable : term list ref = ref []                    (* the environment values met, each once *)
  val envDefs : string list ref = ref []                   (* their definitions, in the order of first use *)
  fun resolve (t : term) : term = SpecUnify.resolve t

  fun envName (i : int) = "env_" ^ Int.toString i
  (* the translation of a ground term at a class: prover.sml's tr, with the environments hash-consed *)
  fun value (h : Pr.hty, t : term) : exp =
    let val t = resolve t
        fun walk (h : Pr.hty, t : term) : term =    (* replace every Env value by a marker that tr prints as the constant *)
          case t of
            Con ("Env", [se, te, ve]) => Con ("@envconst", [Int (IntInf.fromInt (envIndex (h, t)))])
          | Con (f, xs) => Con (f, List.map (fn x => walk (Pr.HU, x)) xs)
          | Map kvs => Map (mapMapv (fn (_, v) => walk (Pr.HU, v)) kvs)
          | _ => t
        and envIndex (h : Pr.hty, t : term) : int =
          let fun find ([], _) = NONE | find (x :: rest, i) = if equal (x, t) then SOME i else find (rest, i + 1)
          in case find (!envTable, 0) of
               SOME i => i
             | NONE =>
                 let val hEnv = (case h of Pr.HC "DEnv" => Pr.HC "DEnv" | _ => Pr.HC "Env")
                     (* the components first, so that inner environments get their constants before this one *)
                     val inner = (case t of Con ("Env", xs) => Con ("Env", List.map (fn x => walk (Pr.HU, x)) xs) | _ => t)
                     val body = PIR.exp (HOL, false, Pr.tr (hEnv, inner))
                     val i = List.length (!envTable)
                 in envTable := !envTable @ [t];
                    envDefs := !envDefs @ ["Definition " ^ envName i ^ "_def:\n  " ^ envName i ^ " = " ^ body ^ "\nEnd\n"];
                    i end
          end
    in Pr.tr (h, walk (h, t)) end

  (* ---------- the witness of sigma > tau: the instantiation of the scheme's bound variables ---------- *)
  fun matchTy (pat : term, t : term, acc : (string * term) list) : (string * term) list =
    case (resolve pat, resolve t) of
      (Con ("tyvar", [Str a]), t') =>
        (case List.find (fn (b, _) => b = a) acc of SOME _ => acc | NONE => (a, t') :: acc)
    | (Con ("rec", [r1]), Con ("rec", [r2])) =>
        let val (f1, _) = flatRow r1 val (f2, _) = flatRow r2
        in List.foldl (fn ((k, v), acc) => case List.find (fn (k', _) => equal (k, k')) f2 of SOME (_, v') => matchTy (v, v', acc) | NONE => acc) acc f1 end
    | (Con (f, xs), Con (g, ys)) => if List.length xs = List.length ys then ListPair.foldl (fn (x, y, acc) => matchTy (x, y, acc)) acc (xs, ys) else acc
    | (Map m1, Map m2) => mapFoldl (fn ((k, v), acc) => case mapFind (m2, k) of SOME v' => matchTy (v, v', acc) | NONE => acc) acc m1
    | _ => acc
  fun witness (sigma : term, tau : term) : exp =
    case resolve sigma of
      Con ("forall", [Con ("tyvars", vs), body]) =>
        let val sub = matchTy (body, tau, [])
        in L (List.map (fn v => case resolve v of
                                  Con ("tyvar", [Str a]) => (case List.find (fn (b, _) => b = a) sub of SOME (_, t) => value (Pr.HC "Type", t) | NONE => K ("Type_rec", [L []]))
                                | _ => K ("Type_rec", [L []])) vs) end
    | _ => L []

  (* ---------- the script ---------- *)
  fun quote (e : exp) : string = "``" ^ PIR.exp (HOL, true, e) ^ "``"
  fun quoteTyped (e : exp, t : ty) : string = (case e of Ann _ => "``" ^ PIR.exp (HOL, false, e) ^ "``" | _ => "``(" ^ PIR.exp (HOL, false, e) ^ " : " ^ PIR.ty (HOL, t) ^ ")``")

  (* a clause's premise instantiated: the variables replaced by their terms *)
  fun subst (env : (string * exp) list, e : exp) : exp =
    let fun go e =
          case e of
            V x => (case List.find (fn (y, _) => y = x) env of SOME (_, t) => t | NONE => e)
          | K (c, es) => K (c, List.map go es) | A (f, es) => A (f, List.map go es)
          | T es => T (List.map go es) | L es => L (List.map go es) | Cons (a, b) => Cons (go a, go b) | SomeE a => SomeE (go a)
          | Case (s, alts) => Case (go s, List.map (fn (q, b) => (q, go b)) alts)
          | If (c, a, b) => If (go c, go a, go b) | Let (x, a, b) => Let (x, go a, go b) | Lam (ps, b) => Lam (ps, go b)
          | Eq (a, b) => Eq (go a, go b) | Ne (a, b) => Ne (go a, go b) | And (a, b) => And (go a, go b) | Or (a, b) => Or (go a, go b)
          | Not a => Not (go a) | Imp (a, b) => Imp (go a, go b) | All (q, l, b) => All (q, go l, go b) | Ex (vs, b) => Ex (vs, go b)
          | Ann (a, t) => Ann (go a, t)
          | _ => e
    in go e end

  val relNames : string list ref = ref []
  fun isRel (f : string) = List.exists (fn r => r = f) (!relNames)

  val out : string list ref = ref []
  fun emit s = out := s :: !out
  val counter = ref 0
  fun fresh () = (counter := !counter + 1; "n" ^ Int.toString (!counter))
  val nodes = ref 0

  fun ruleOf (label : string, inst : int) : rule =
    (case List.find (fn r => #label r = label andalso #inst r = inst) (!P.rules) of SOME r => r | NONE => fail ("no rule " ^ label ^ "." ^ Int.toString inst))

  (* the proof of a node: the SML name of its theorem *)
  fun node (d : E.deriv) : string =
    let
      val E.D {label, inst, key, binds, kids, ...} = d
      val _ = if label = "=/=>" then fail "a negated premise" else ()
      val r = ruleOf (label, inst)
      val clause = (case Pr.clausesOfRule r of c :: _ => c | [] => fail "no clause")
      val sem = #sem r
      val _ = nodes := !nodes + 1
      (* the clause's variables under the node's bindings *)
      val bound = List.map (fn (m, t) => (Pr.varName m, (m, t))) binds
      fun instOf (v : string, ty : ty) : exp =
        case List.find (fn (w, _) => w = v) bound of
          SOME (_, (m, t)) => (Pr.curSem := sem; value (Pr.htyOfMeta (sem, m), t))
        | NONE => fail ("rule " ^ label ^ ": no binding for the variable " ^ v)
      (* every instantiation carries its type: a value alone may be polymorphic (Dom [] of an empty binding) where the rule's is not *)
      val env = List.map (fn (v, ty) => (v, Ann (instOf (v, ty), ty))) (#vars clause)
      (* the premises: a judgement premise takes the next kid, a side condition is evaluated *)
      val kidNames = ref (List.map node kids)
      fun nextKid () = (case !kidNames of k :: rest => (kidNames := rest; k) | [] => fail ("rule " ^ label ^ ": a premise without a derivation"))
      fun premise (e : exp) : string =
        case e of
          A (f, args) =>
            if isRel f then
              (if String.isSuffix "_list" f then fail "an indexed family of premises (rule 46)" else "fit " ^ quote (subst (env, e)) ^ " " ^ nextKid ())
            else if f = "generalises" then
              let val sigma = (case args of [V s, _] => (case List.find (fn (w, _) => w = s) bound of SOME (_, (_, t)) => t | NONE => fail "sigma") | _ => fail "generalises")
              in "gen " ^ quote (subst (env, e)) ^ " " ^ quoteTyped (witnessOf (sigma, args), TList (TName "semtype")) end
            else "by_eval " ^ quote (subst (env, e))
        | _ => "by_eval " ^ quote (subst (env, e))
      and witnessOf (sigma : term, args : exp list) : exp =
        (* the type the scheme is instantiated to is the second argument's term: found through the bindings *)
        let fun termOf (e : exp) : term option =
              case e of
                V s => (case List.find (fn (w, _) => w = s) bound of SOME (_, (_, t)) => SOME (resolve t) | NONE => NONE)
              | _ => NONE
            val tauTerm = (case args of
                             [_, V s] => termOf (V s)
                           | [_, K ("Type_con", [V taus, V t])] =>
                               (case (termOf (V taus), termOf (V t)) of (SOME ts, SOME tn) => SOME (Con ("con", [ts, tn])) | _ => NONE)
                           | [_, K ("Type_arrow", [V a, V b])] =>
                               (case (termOf (V a), termOf (V b)) of (SOME x, SOME y) => SOME (Con ("->", [x, y])) | _ => NONE)
                           | _ => NONE)
        in case tauTerm of SOME t => witness (sigma, t) | NONE => fail ("rule " ^ label ^ ": the instantiated type of a generator") end
      val prems = List.map premise (#prems clause)
      val name = fresh ()
      fun instE v = (case List.find (fn (w, _) => w = v) env of SOME (_, e) => e | NONE => fail ("the variable " ^ v))
      val specl = "SPECL [" ^ String.concatWith ", " (List.map (fn (v, ty) => quoteTyped (instE v, ty)) (#vars clause)) ^ "] " ^ #name clause
      val proof = (case prems of
                     [] => specl
                   | _ => "MATCH_MP (" ^ specl ^ ") (LIST_CONJ [" ^ String.concatWith ", " prems ^ "])")
    in emit ("(* node " ^ name ^ ": rule " ^ label ^ (if inst > 0 then "." ^ Int.toString inst else "") ^ ", " ^ key ^ " *)\nval " ^ name ^ " = " ^ proof ^ ";\n"); name end

  fun theoryName (prog : string) : string =
    let val base = List.last (String.fields (fn c => c = #"/") prog)
        val base = if String.isSuffix ".sml" base then String.substring (base, 0, String.size base - 4) else base
    in "Replay_" ^ String.map (fn c => if Char.isAlphaNum c then c else #"_") base end

  fun writeFile (path : string, text : string) =
    let val f = TextIO.openOut path in TextIO.output (f, text); TextIO.closeOut f end

  fun write (prover : string, dir : string, prog : string, topdecs : E.deriv list) : unit =
    let
      val _ = if prover <> "hol" then fail ("the replay is written for HOL4 only (--replay hol), not " ^ prover) else ()
      val _ = if List.null topdecs then fail "the program has no static derivation to replay" else ()
      val _ = Pr.parseObjects ()
      val _ = PIR.sorts := List.map (fn f => (f, Bool)) Pr.boolOps @ List.map (fn f => (f, Prop)) Pr.propOps
      val _ = relNames := List.concat (List.map (fn j => [Pr.relName (#key j), Pr.relName (#key j) ^ "_list"]) (!P.judgs))
      val _ = (envTable := []; envDefs := []; out := []; counter := 0; nodes := 0)
      val name = theoryName prog
      val roots = List.map node topdecs
      val _ = (OS.FileSys.mkDir dir handle OS.SysErr _ => ())
      val header = String.concatWith "\n" [
        "(* " ^ name ^ "Script.sml -- generated by runespec --replay hol from " ^ prog ^ " over " ^ String.concatWith " " (!P.files) ^ ":",
        "   the static derivation of the program's " ^ Int.toString (List.length topdecs) ^ " top-level declaration(s), " ^ Int.toString (!nodes) ^ " nodes, replayed as a forward",
        "   proof over SpecRulesTheory: one MATCH_MP of the rule's constructor per node, the side conditions by EVAL, the",
        "   generators sigma > tau by the witnesses the tree carries (replay.sml).  The theorems topdec_k say that each",
        "   top-level declaration elaborates, in the basis the engine had, to the basis the engine produced. *)",
        "open HolKernel Parse boolLib bossLib;",
        "open listTheory optionTheory pairTheory stringTheory integerTheory;",
        "open SpecPreludeTheory SpecObjTheory SpecRulesTheory;",
        "",
        "val _ = new_theory \"" ^ name ^ "\";",
        "",
        "(* a side condition, evaluated; a kid's theorem fitted to the premise it discharges (both evaluated); a generator *)",
        "fun by_eval tm = EQT_ELIM (EVAL tm);",
        "fun fit tm th = EQ_MP (SYM (EVAL tm)) (CONV_RULE EVAL th);",
        "fun gen tm taus = prove (tm, REWRITE_TAC [scheme_of_Type_def, generalises_def] THEN EXISTS_TAC taus THEN EVAL_TAC);",
        "",
        "(* the environment values of the derivation, each once *)",
        ""]
      val body = String.concat (!envDefs) ^ "\n" ^ String.concat (List.rev (!out)) ^ "\n" ^
                 String.concat (List.map (fn (i, n) => "val _ = save_thm (\"topdec_" ^ Int.toString (i + 1) ^ "\", " ^ n ^ ");\n") (ListPair.zip (List.tabulate (List.length roots, fn i => i), roots))) ^
                 "\nval _ = export_theory();\n"
      val path = dir ^ "/" ^ name ^ "Script.sml"
      val _ = writeFile (path, header ^ body)
    in print ("replay: " ^ Int.toString (List.length topdecs) ^ " top-level declarations, " ^ Int.toString (!nodes) ^ " nodes, " ^ Int.toString (List.length (!envTable)) ^ " environment constants; written to " ^ path ^ "\n") end
end
