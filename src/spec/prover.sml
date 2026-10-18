(* prover.sml -- the prover backends (D8 of docs/plans/specification.md, M9): the loaded specification as the
   declarations of pir.sml, printed for HOL4, Rocq, Lean 4 or Isabelle/HOL into DIR/<prover files>:
     the prelude        copied from spec/provers/<prover>/ (sets and maps as sorted lists, atoms as numbers);
     SpecObj            the identifier classes, the semantic objects of every `objects` section (static, dynamic,
                        Programs), the phrase datatypes of the grammar, the outcome sum of the unions of 6.7, then
                        the operations of 4.2-4.9, 5.1-5.6, 6.3-6.7 and 7.2 the rules use (one definition each, from
                        the define bodies, hand-transcribed into the form; the builtins the book defines in prose are
                        parameters, listed in a comment);
     SpecRules          every rule instance of the loaded layers as a constructor of an inductive relation per
                        judgement, in five blocks (static Core, dynamic Core, static Modules, dynamic Modules,
                        Programs), the two conventions of 6.7 expanded (the state threaded through the premises of a
                        judgement under `state`; one constructor per rule and one packet constructor per judgement
                        premise under `packets` whose result is not a packet, rule 104 exempt), indexed families
                        (rule 46) and iterated lookups (rules 22, 78, 121) over list relations and list functions,
                        rule 187's negated premise as ~(?B'. ...).
   `runespec SPECS... --hol | --rocq | --lean | --isabelle [--rules RULES] --out DIR`.
   What is the backend's own: the name tables (the mangling of productions to constructor names, of the
   metavariables a prover would misread, of the classes whose names a prover reserves), the operations' bodies, and
   the per-prover printers of pir.sml.  Everything else is generated from the data of rules.sml/rsparse.sml, with
   the book's text of each rule as the comment above its clause. *)
structure Prover =
struct
  open Term Rules PIR
  structure P = RsParse
  structure B = Builtins

  exception Export of string
  fun fail s = raise Export s
  fun addU (x, xs) = if List.exists (fn y => y = x) xs then xs else xs @ [x]
  fun mem (x, xs) = List.exists (fn y => y = x) xs

  (* ---------- the classes of the objects sections ---------- *)
  datatype hty = HC of string | HT of hty list | HL of hty | HO of hty | HOut of hty | HU
  (* the equality of two class types, spelt out (one function for every host; see htyEq's uses) *)
  fun htyEq (a : hty, b : hty) : bool =
    case (a, b) of
      (HC x, HC y) => x = y
    | (HT xs, HT ys) => htyEqs (xs, ys)
    | (HL x, HL y) => htyEq (x, y)
    | (HO x, HO y) => htyEq (x, y)
    | (HOut x, HOut y) => htyEq (x, y)
    | (HU, HU) => true
    | _ => false
  and htyEqs (xs : hty list, ys : hty list) : bool =
    case (xs, ys) of
      ([], []) => true
    | (x :: xs', y :: ys') => htyEq (x, y) andalso htyEqs (xs', ys')
    | _ => false
  datatype cdef =
      DAtom                                 (* Addr, ExName: an atom; TyVar: a string *)
    | DAttr of (string * hty) list          (* TyName with arity : nat, equality : bool *)
    | DData of (string * hty list) list     (* alternatives: the engine's head and the argument classes *)
    | DMap of hty * hty                     (* A -fin-> B *)
    | DTuple of hty list                    (* Env E = SE, TE, VE *)
    | DSet of hty                           (* Fin A *)
    | DVec of hty                           (* A^k *)
    | DAlias of hty                         (* TyStr = TypeFcn * ValEnv *)
  type centry = {cls : string, sem : string, def : cdef, line : string}
  val classes : centry list ref = ref []
  fun entryOf cls = List.find (fn e => #cls e = cls) (!classes)
  fun defOf cls = Option.map #def (entryOf cls)
  fun hasClass cls = isSome (entryOf cls)

  (* the resolution of a class name under a semantics: the dynamic semantics reuses the static names for its own
     environments (Figure 13: DEnv, DValEnv, ...), Chapter 8 names a pair of bases Basis *)
  fun rc (sem : string, c : string) : string =
    case c of
      "StaticBasis" => "Basis"
    | "DynamicBasis" => "DBasis"
    | _ => if sem = "dynamic" andalso hasClass ("D" ^ c) then "D" ^ c
           else if sem = "programs" andalso c = "Basis" then "ProgBasis"
           else c
  fun rcH (sem, h : hty) : hty =
    case h of HC c => HC (rc (sem, c)) | HT hs => HT (List.map (fn x => rcH (sem, x)) hs) | HL a => HL (rcH (sem, a)) | HO a => HO (rcH (sem, a)) | HOut a => HOut (rcH (sem, a)) | HU => HU
  fun rcDef (sem, d : cdef) : cdef =
    case d of
      DAtom => DAtom | DAttr attrs => DAttr (List.map (fn (a, h) => (a, rcH (sem, h))) attrs)
    | DData alts => DData (List.map (fn (h, hs) => (h, List.map (fn x => rcH (sem, x)) hs)) alts)
    | DMap (k, v) => DMap (rcH (sem, k), rcH (sem, v)) | DTuple hs => DTuple (List.map (fn x => rcH (sem, x)) hs)
    | DSet a => DSet (rcH (sem, a)) | DVec a => DVec (rcH (sem, a)) | DAlias a => DAlias (rcH (sem, a))

  fun isXseq c = c = "tyvarseq" orelse c = "tyseq"
  fun isPhrase c = P.isPhraseClass c andalso not (isXseq c)
  fun isLongClass c = String.isPrefix "Long" c
  fun isIdClass c = P.isIdClass c orelse c = "SCon"
  fun isUnion (m : string) = List.exists (fn ch => ch = #"/") (String.explode m)

  (* the type name of a class: lowercased, with the names a prover reserves or has avoided *)
  fun tyNameOf (cls : string) : string =
    case cls of
      "Type" => "semtype" | "Int" => "intf" | "Sig" => "sigobj" | "FunSig" => "funsig" | "Val" => "dval" | "Record" => "recval"
    | "match" => "match_" | "ProgBasis" => "progbasis"
    | _ => String.map Char.toLower cls
  (* the constructor of a tuple or attribute class *)
  fun ctorOfClass (cls : string) : string = (case cls of "Int" => "Intf" | _ => cls)

  (* the class of a metavariable under a semantics; a vector is a list, a union v/p an outcome *)
  fun htyOfMeta (sem : string, m : string) : hty =
    if isVector m then HL (HC (rc (sem, P.classOf (baseName m))))
    else if isUnion m then HOut (HC (rc (sem, P.classOf (List.hd (unionParts m)))))
    else HC (rc (sem, P.classOf m))

  (* the type of a class, abbreviations expanded down to the datatypes and the base types (inside a datatype block) *)
  fun tyFull (h : hty) : ty =
    case h of
      HC "nat" => TName "nat" | HC "bool" => TName "bool" | HC "Digit" => TName "nat" | HC "k" => TName "nat"
    | HC "int" => TName "int" | HC "string" => TName "string" | HC "atom" => TName "atom"
    | HC "tyvarseq" => TList (TName "string") | HC "tyseq" => TList (TName "ty")
    | HC c =>
        if isIdClass c then (if isLongClass c then TProd [TList (TName "string"), TName "string"] else if c = "SCon" then TProd [TName "string", TName "string"] else TName "string")
        else if isPhrase c then TName (tyNameOf c)
        else (case defOf c of
                SOME DAtom => if c = "TyVar" then TName "string" else TName "atom"
              | SOME (DAttr _) => TName (tyNameOf c)
              | SOME (DData _) => TName (tyNameOf c)
              | SOME (DTuple _) => TName (tyNameOf c)
              | SOME (DMap (k, v)) => TList (TProd [tyFull k, tyFull v])
              | SOME (DSet a) => TList (tyFull a)
              | SOME (DVec a) => TList (tyFull a)
              | SOME (DAlias a) => tyFull a
              | NONE => fail ("prover: no type for the class " ^ c))
    | HT hs => TProd (List.map tyFull hs)
    | HL a => TList (tyFull a)
    | HO a => TOpt (tyFull a)
    | HOut a => TOut (tyFull a)
    | HU => fail "prover: a term of unknown class needs a type"
  (* the same with the abbreviations by name *)
  fun tyNamed (h : hty) : ty =
    case h of
      HC c => if isIdClass c orelse isXseq c then TName (tyNameOf c)
              else (case defOf c of
                      SOME (DMap _) => TName (tyNameOf c) | SOME (DSet _) => TName (tyNameOf c) | SOME (DVec _) => TName (tyNameOf c) | SOME (DAlias _) => TName (tyNameOf c)
                    | SOME DAtom => if c = "TyVar" then TName "tyvar" else TName (tyNameOf c)
                    | _ => tyFull h)
    | HT hs => TProd (List.map tyNamed hs)
    | HL a => TList (tyNamed a)
    | HO a => TOpt (tyNamed a)
    | HOut a => TOut (tyNamed a)
    | HU => tyFull h

  (* ---------- the objects sections, parsed into class definitions ---------- *)
  fun isUpperId s = String.size s > 0 andalso Char.isUpper (String.sub (s, 0))
  fun isMetaName (s : string) = let val c = P.classOf s in c <> "" andalso c <> s end   (* T is a metavariable, TyName a class *)
  (* a bare-metavariable alternative is the injection of its class; Type's two are the engine's heads tyvar and rec *)
  fun injHead (from : string, into : string) : string =
    case (from, into) of ("TyVar", "Type") => "tyvar" | ("RowType", "Type") => "rec" | _ => from
  fun capitalPhrase (s : string) : string option =    (* Match, StrExp: the book's capitalised name of a phrase class *)
    let val l = String.map Char.toLower s in if P.isPhraseClass l then SOME l else NONE end
  (* the classes of an objects line are kept raw here and resolved once, under the section's semantics (rcDef) *)
  fun htyOfRhsId (s : string) : hty =
    if isMetaName s then (if isVector s then HL (HC (P.classOf (baseName s))) else HC (P.classOf s))
    else if isVector s then HL (HC (baseName s))
    else if String.isSuffix "^(k)" s then HL (HC (String.substring (s, 0, String.size s - 4)))
    else (case capitalPhrase s of SOME c => HC c | NONE => HC s)
  fun htyOfProd (toks : P.tok list) : hty =     (* A * B * C, A^k, A, a metavariable *)
    let fun parts ([], cur, acc) = List.rev (List.rev cur :: acc)
          | parts (P.Sym "*" :: r, cur, acc) = parts (r, [], List.rev cur :: acc)
          | parts (t :: r, cur, acc) = parts (r, t :: cur, acc)
        fun one [P.Id a, P.Sym "^", P.Id "k"] = HL (HC a)
          | one [P.Id a] = htyOfRhsId a
          | one ts = fail ("prover: objects: cannot read " ^ String.concatWith " " (List.map P.tokText ts))
    in case parts (toks, [], []) of [p] => one p | ps => HT (List.map one ps) end
  fun defOfRhs (toks : P.tok list) : cdef =
    let fun splitAt (sep : P.tok list, ts) =
          let fun go ([], acc) = NONE
                | go (l as (t :: r), acc) = if List.length l >= List.length sep andalso List.take (l, List.length sep) = sep
                                            then SOME (List.rev acc, List.drop (l, List.length sep)) else go (r, t :: acc)
          in go (ts, []) end
        val plain = List.filter (fn P.Sym "(" => false | P.Sym ")" => false | P.Sym ":" => false | _ => true) toks
    in
      case toks of
        [P.Id "Fin", P.Id a] => DSet (HC a)
      | [P.Id a, P.Sym "^", P.Id "k"] => DVec (HC a)
      | [P.Id a, P.Sym "->", P.Id b] => DMap (HC a, HC b)          (* Realisation phi = TyName -> TypeFcn: a finite map, as the engine keeps it *)
      | _ =>
        (case splitAt ([P.Sym "-", P.Id "fin", P.Sym "->"], toks) of
           SOME (l, r) => DMap (htyOfProd l, htyOfProd r)
         | NONE =>
           if List.exists (fn t => t = P.Sym ",") plain then
             DTuple (List.map (fn P.Id m => htyOfRhsId m | t => fail ("prover: objects tuple: " ^ P.tokText t)) (List.filter (fn P.Sym "," => false | _ => true) plain))
           else DAlias (htyOfProd toks))
    end
  fun clsOfTermShape (t : term) : hty =    (* the class of an alternative's argument that is not a metavariable *)
    case t of
      Con ("Sig", _) => HC "Sig" | Con ("FunSig", _) => HC "FunSig" | Con ("forall", _) => HC "TypeScheme" | Con ("Lambda", _) => HC "TypeFcn"
    | Con ("tys", [x]) => HL (clsOfTermShape x)
    | _ => if isMeta t then (if isVector (metaName t) then HL (HC (P.classOf (baseName (metaName t)))) else HC (P.classOf (metaName t))) else HU
  fun altOfToks (cls : string, toks : P.tok list) : (string * hty list) option =
    let val toks = List.filter (fn P.Quote _ => false | _ => true) toks
    in
      case toks of
        [] => NONE
      | [P.Id m] => if isMetaName m then SOME (injHead (P.classOf m, cls), [htyOfRhsId m])     (* a bare metavariable: an injection, named by its class *)
                    else SOME (if String.isPrefix "#" m then String.extract (m, 1, NONE) else m, [])   (* #c: the constant c *)
      | [P.Sym s] => SOME (s, [])                                                          (* := , = : a constant *)
      | _ =>
        (case P.parseTermOf toks of
           Con ("tuple", xs) => SOME ("tuple" ^ Int.toString (List.length xs), List.map clsOfTermShape xs)
         | Con ("Pack", [e]) => SOME ("Pack", [clsOfTermShape e])
         | Con ("con", [v, t]) => SOME ("con", [clsOfTermShape v, clsOfTermShape t])
         | Con (h, args) => SOME (h, List.map clsOfTermShape args)
         | _ => NONE)
        handle P.Parse _ => NONE
    end
  fun parseObjects () =
    let
      val cur = ref ""
      val curSem = ref "static"
      fun declare (cls, d, line) =
        (cur := cls;
         classes := List.filter (fn e => not (#cls e = cls andalso #sem e = !curSem)) (!classes) @ [{cls = cls, sem = !curSem, def = d, line = line}])
      fun addAlts (toks : P.tok list) =
        let fun split ([], curT, acc) = List.rev (List.rev curT :: acc)
              | split (P.Sym "|" :: r, curT, acc) = split (r, [], List.rev curT :: acc)
              | split (t :: r, curT, acc) = split (r, t :: curT, acc)
            val alts = List.mapPartial (fn ts => altOfToks (!cur, ts)) (split (toks, [], []))
        in classes := List.map (fn e => if #cls e = !cur andalso #sem e = !curSem then {cls = #cls e, sem = #sem e, line = #line e, def = (case #def e of DData old => DData (old @ alts) | _ => DData alts)} else e) (!classes) end
      fun line (l : string) =
        let val text = String.concatWith " " (String.tokens Char.isSpace l) in
        case List.filter (fn P.Quote _ => false | _ => true) (List.map #1 (P.lexLine l)) of
          [] => ()
        | P.Sym "|" :: rest => addAlts rest
        | P.Id cls :: rest =>
            if not (isUpperId cls) orelse cls = "FAIL" orelse cls = "StaticBasis" orelse cls = "DynamicBasis" then ()
            else
              let val cls = if !curSem = "programs" andalso cls = "Basis" then "ProgBasis" else cls in
              (case rest of
                 [] => declare (cls, DAtom, text)
               | [P.Id _] => declare (cls, DAtom, text)
               | P.Id _ :: P.Id "with" :: attrs =>
                   let fun go (P.Id a :: P.Sym ":" :: P.Id t :: r) = (a, HC t) :: go (case r of P.Sym "," :: r' => r' | _ => r)
                         | go _ = []
                   in declare (cls, DAttr (go attrs), text) end
               | P.Id _ :: P.Sym "::" :: P.Sym "=" :: alts => (declare (cls, DData [], text); addAlts alts)
               | P.Sym "::" :: P.Sym "=" :: alts => (declare (cls, DData [], text); addAlts alts)
               | P.Id _ :: P.Sym "=" :: rhs => if List.exists (fn t => t = P.Sym "|") rhs then (declare (cls, DData [], text); addAlts rhs) else ((declare (cls, defOfRhs rhs, text)) handle Export _ => ())
               | P.Sym "=" :: rhs => if List.exists (fn t => t = P.Sym "|") rhs then (declare (cls, DData [], text); addAlts rhs) else ((declare (cls, defOfRhs rhs, text)) handle Export _ => ())
               | _ => ())
              end
        | _ => ()
        end
    in
      classes := [];
      List.app (fn (sem, body) => (curSem := sem; List.app line (String.fields (fn c => c = #"\n") body))) (!P.objectSections);
      (* the special values: the engine's five kinds of constant; the basic values: the book's = and the library's *)
      classes := List.map (fn e => if #cls e = "SVal" then {cls = "SVal", sem = #sem e, line = #line e,
                                                               def = DData [("int", [HC "int"]), ("word", [HC "nat"]), ("real", [HC "string"]), ("string", [HC "string"]), ("char", [HC "nat"])]}
                                   else if #cls e = "BasVal" then {cls = "BasVal", sem = #sem e, line = #line e, def = DData [("=", []), ("lib", [HC "string"])]}
                                   else e) (!classes);
      (* the class references resolved under each section's semantics *)
      classes := List.map (fn e => {cls = #cls e, sem = #sem e, line = #line e, def = rcDef (#sem e, #def e)}) (!classes)
    end

  (* ---------- names ---------- *)
  val holConsts = ["T", "F", "C", "K", "S", "I", "W", "o"]     (* boolTheory's T and F, combinTheory's combinators: an underscore is appended *)
  fun varName (m : string) : string =
    let val m = String.translate (fn #"/" => "_" | c => String.str c) m
        val m' = if isVector m then String.substring (m, 0, String.size m - 4) ^ "_k"
                 else if String.isSuffix "^(1)" m then String.substring (m, 0, String.size m - 4) ^ "_1" else m
        val b = baseName m'
        val deco = String.extract (m', String.size b, NONE)
    in if mem (b, holConsts) then b ^ "_" ^ deco else m' end
  fun vecName (base : string) = base ^ "_k"
  fun mangleSym (s : string) : string =
    case s of
      "(" => "lp" | ")" => "rp" | "{" => "lb" | "}" => "rb" | "[" => "lbk" | "]" => "rbk"
    | "," => "comma" | ":" => "colon" | ";" => "semi" | "=" => "eq" | "=>" => "darrow" | "->" => "arrow"
    | "|" => "bar" | "_" => "wildcard" | "..." => "dots" | "*" => "star" | "." => "dot" | ":>" => "opaque"
    | "::" => "cons" | "#" => "hash" | "<" => "lt" | ">" => "gt" | ":=" => "assign" | "$" => "dollar"
    | _ => String.implode (List.filter Char.isAlphaNum (String.explode s))   (* digits kept, primes dropped *)
  fun symWord (Rules.T s) = mangleSym s
    | symWord (Rules.N c) = mangleSym c
    | symWord (Rules.Opt ss) = String.concatWith "_" (List.map symWord ss)
  fun capitalise s = if s = "" then s else String.str (Char.toUpper (String.sub (s, 0))) ^ String.extract (s, 1, NONE)
  fun ctorOfProd (pr : production) : string =
    capitalise (#cls pr) ^ "_" ^ (case #syms pr of [] => "empty" | ss => String.concatWith "_" (List.map symWord ss))
  fun ctorOfAlt (cls : string, head : string) : string =
    if head = cls then cls else cls ^ "_" ^ mangleSym head
  fun prodOf (name : string) : production = (case List.find (fn pr => #name pr = name) (!P.prods) of SOME pr => pr | NONE => fail ("prover: no production " ^ name))
  fun relName (key : string) : string =
    case String.fields (fn c => c = #"/") key of
      "static" :: rest => "elab_" ^ String.concatWith "_" rest
    | "dynamic" :: rest => "eval_" ^ String.concatWith "_" rest
    | sem :: rest => "exec_" ^ String.concatWith "_" rest
    | [] => "judge"
  fun phraseArgClass (c : string) : hty =
    let val cls = P.classOf c
    in if isIdClass cls then HC cls
       else if isXseq (baseName c) then HC (baseName c)
       else if cls = "Digit" then HC "Digit"
       else HC (baseName c)
    end
  fun argClasses (syms : sym list) : hty list =
    case syms of
      [] => []
    | Rules.N a :: Rules.T "..." :: Rules.N b :: rest => HL (phraseArgClass a) :: argClasses rest
    | Rules.N c :: rest => phraseArgClass c :: argClasses rest
    | Rules.Opt inner :: rest => (if hasNonterm (Rules.Opt inner) then [HO (case argClasses inner of [h] => h | hs => HT hs)] else []) @ argClasses rest
    | Rules.T _ :: rest => argClasses rest

  (* ---------- the classes of terms ---------- *)
  val curSem = ref "static"                       (* the semantics of the rule being translated *)
  fun constClass (h : string) : string option =    (* #c: the class with a nullary alternative of that head *)
    (case List.find (fn e => case #def e of DData alts => List.exists (fn (hd, args) => hd = h andalso List.null args) alts | _ => false) (!classes) of
       SOME e => SOME (#cls e) | NONE => NONE)
  fun altOf (h : string) : (string * hty list) option =   (* the class and argument classes of an alternative head *)
    let fun find [] = NONE
          | find ((e : centry) :: rest) = (case #def e of DData alts => (case List.find (fn (hd, _) => hd = h) alts of SOME (_, args) => SOME (#cls e, args) | NONE => find rest) | _ => find rest)
    in find (!classes) end
  fun altIn (cls : string, h : string) : hty list option =
    (case defOf cls of SOME (DData alts) => Option.map #2 (List.find (fn (hd, _) => hd = h) alts) | _ => NONE)
  fun clsName (h : hty) : string =
    case h of HC c => c | HT hs => String.concat (List.map clsName hs) | HL a => clsName a ^ "s" | HO a => clsName a | HOut a => clsName a | HU => "X"
  fun expandAlias (h : hty) : hty =    (* TyStr = TypeFcn * ValEnv: the tuple it stands for *)
    case h of HC c => (case defOf c of SOME (DAlias a) => expandAlias a | _ => h) | _ => h
  fun mapKV (h : hty) : hty * hty =
    case expandAlias h of HC c => (case defOf c of SOME (DMap (k, v)) => (expandAlias k, expandAlias v) | _ => (HU, HU)) | _ => (HU, HU)
  fun setElem (h : hty) : hty =
    case expandAlias h of
      HC c => (case defOf c of SOME (DSet a) => expandAlias a | SOME (DVec a) => expandAlias a | _ => HU)
    | HL a => expandAlias a
    | _ => HU
  fun isMapClass (h : hty) = (case expandAlias h of HC c => (case defOf c of SOME (DMap _) => true | _ => false) | _ => false)
  fun isSetClass (h : hty) = (case expandAlias h of HC c => (case defOf c of SOME (DSet _) => true | SOME (DVec _) => true | _ => false) | HL _ => true | _ => false)
  fun known (h : hty) = (case h of HU => false | _ => true)
  fun pick (expected : hty, actual : hty) = if known actual then actual else expected
  (* the map class a singleton {k |-> v} belongs to, by the class of its key *)
  fun mapClassOfKey (kcls : string) : hty =
    HC (rc (!curSem, case kcls of
                       "VId" => "ValEnv" | "LongVId" => "ValEnv" | "TyCon" => "TyEnv" | "LongTyCon" => "TyEnv" | "StrId" => "StrEnv" | "LongStrId" => "StrEnv"
                     | "SigId" => "SigEnv" | "FunId" => "FunEnv" | "Lab" => (if !curSem = "dynamic" then "Record" else "RowType")
                     | "Addr" => "Mem" | "TyName" => "Realisation" | _ => "X"))
  fun keyClassOfTerm (k : term) : string =
    case k of
      Con (n, []) => if isMeta k then P.classOf (metaName k) else ""
    | Str _ => "VId"
    | Int _ => "Lab"
    | Atom ("t", _) => "TyName" | Atom ("a", _) => "Addr" | Atom ("en", _) => "ExName"
    | _ => ""

  fun clsOf (t : term) : hty =
    case t of
      Con (n, []) =>
        if isMeta t then htyOfMeta (!curSem, metaName t)
        else (case constClass n of SOME c => HC c | NONE => (case n of "@exn" => HC "Type" | "@Match" => HC "ExName" | "@Bind" => HC "ExName" | "FAIL" => HU | _ => HU))
    | Con ("tuple", xs) => HT (List.map clsOf xs)
    | Con ("rec", _) => HC "Type" | Con ("->", _) => HC "Type" | Con ("con", _) => HC "Type"
    | Con ("tys", xs) => HL (case xs of x :: _ => clsOf x | [] => HU)
    | Con ("forall", _) => HC "TypeScheme" | Con ("Lambda", _) => HC "TypeFcn"
    | Con ("Sig", _) => HC "Sig" | Con ("FunSig", _) => HC "FunSig"
    | Con ("Pack", _) => HC "Pack"
    | Con ("@type", _) => HC "Type" | Con ("@val", _) => HC "Val"
    | Con ("@Clos", _) => HC "ValEnv" | Con ("@Clos_", _) => HC "ValEnv"
    | Con ("@Rec", _) => HC (rc (!curSem, "ValEnv"))
    | Con ("@Inter", [x]) => (case clsOf x of HC "DBasis" => HC "IntBasis" | HC "DEnv" => HC "Int" | HC "DValEnv" => HC "ValInt" | _ => HC "IntBasis")
    | Con ("@cutdown", [x, _]) => clsOf x
    | Con ("@+", [a, b]) => (case clsOf a of HU => clsOf b | c => c)
    | Con ("@(+)", [a, _]) => clsOf a
    | Con ("@of", [Str c, x]) => (case (c, clsOf x) of
                                   ("is", _) => HC "IdStatus" | ("mem", _) => HC "Mem" | ("ens", _) => HC "ExNameSet"
                                 | ("B_STAT", _) => HC "Basis" | ("B_DYN", _) => HC "DBasis"
                                 | _ => HC (rc (!curSem, P.classOf c)))
    | Con ("@tynames", _) => HC "TyNameSet" | Con ("@tyvars", _) => HC "TyVarSet"
    | Con ("@arity", _) => HC "nat"
    | Con ("@tyapp", _) => HC "Type"
    | Con ("@realise", [_, x]) => clsOf x
    | Con ("@Abs", _) => HC "Env"
    | Con ("@APPLY", _) => HOut (HC "Val")
    | Con ("@map", k :: _) => mapClassOfKey (keyClassOfTerm k)
    | Con ("@set", x :: _) => (case clsOf x of HC "TyName" => HC "TyNameSet" | HC "TyVar" => HC "TyVarSet" | HC "ExName" => HC "ExNameSet" | h => HL h)
    | Con ("@union", [a, b]) => pick (clsOf a, clsOf b) | Con ("@inter", [a, b]) => pick (clsOf a, clsOf b) | Con ("@\\", [a, b]) => pick (clsOf a, clsOf b)
    | Con ("@Dom", [m]) => (case clsOf m of h => (case mapKV h of (HU, _) => HU | (k, _) => HL k))
    | Con ("@Ran", [m]) => (case mapKV (clsOf m) of (_, HU) => HU | (_, v) => HL v)
    | Con (n, args) =>
        (case altOf n of
           SOME (c, _) => HC c
         | NONE => if List.exists (fn ch => ch = #"/") (String.explode n) then HC (List.hd (String.fields (fn c => c = #"/") n))
                   else (case defOf (rc (!curSem, n)) of SOME (DTuple _) => HC (rc (!curSem, n)) | SOME (DAttr _) => HC (rc (!curSem, n)) | _ => HU))
    | Int _ => HC "nat"
    | Str _ => HU
    | Atom ("t", _) => HC "TyName" | Atom ("a", _) => HC "Addr" | Atom ("en", _) => HC "ExName"
    | _ => HU

  (* the value class of a lookup X(key) by the key class and the class of X *)
  fun lookupVal (kcls : string, ecls : hty) : hty =
    let fun mapsOf (h : hty) : (hty * hty) list =    (* the maps a compound object holds, with their key and value classes *)
          case expandAlias h of
            HC c => (case defOf c of
                       SOME (DMap (k, v)) => [(expandAlias k, expandAlias v)]
                     | SOME (DTuple hs) => List.concat (List.map mapsOf hs)
                     | SOME (DAlias a) => mapsOf a
                     | _ => [])
          | HT hs => List.concat (List.map mapsOf hs)
          | _ => []
        val base = if isLongClass kcls then String.extract (kcls, 4, NONE) else kcls
    in case List.find (fn (k, _) => htyEq (k, HC base)) (mapsOf ecls) of SOME (_, v) => v | NONE => HU end

  (* ---------- the variables of the clause being built ---------- *)
  val varTypes : (string * ty) list ref = ref []
  fun noteVar (v : string, t : ty) = if List.exists (fn (w, _) => w = v) (!varTypes) then () else varTypes := !varTypes @ [(v, t)]
  fun metaVar (m : string) : exp =
    let val v = varName m in noteVar (v, tyNamed (htyOfMeta (!curSem, m))); V v end
  val kVector : string option ref = ref NONE       (* the vector whose length k is, in the rule being translated *)
  val hoisted : exp list ref = ref []              (* the lookups met inside a term, as premises *)
  fun lookupName (kcls : string, ce : hty) =
    if isMapClass ce then "lookupMap"     (* a finite map applied (r(lab) of rules 141, 142): the prelude's lookup *)
    else "lookup_" ^ kcls ^ "_" ^ (case expandAlias ce of HC c => c | h => "X")

  (* ---------- the translation of terms ---------- *)
  fun coerceVal (expected : hty, actual : hty, e : exp) : exp =
    case (expandAlias expected, expandAlias actual) of
      (HC "TypeScheme", HC "Type") => A ("scheme_of_Type", [e])
    | (HC "TypeFcn", HC "TyName") => A ("TypeFcn_of_TyName", [e])
    | (HC "Type", HC "TyVar") => K ("Type_tyvar", [e])
    | (HC "Type", HC "RowType") => K ("Type_rec", [e])
    | (HC "LongVId", HC "VId") => T [L [], e]
    | (HC "LongTyCon", HC "TyCon") => T [L [], e]
    | (HC "LongStrId", HC "StrId") => T [L [], e]
    | (HC ec, HC ac) =>
        (* a bare-metavariable alternative of the expected class (Val v ::= ... | r | a | e, ExVal e = en | ...), or one
           of an alternative's class (an exception name as a value: Val_ExVal (ExVal_ExName en)) *)
        if ec = ac then e
        else (case altIn (ec, ac) of
                SOME [_] => K (ctorOfAlt (ec, ac), [e])
              | _ => (case (ec, ac, defOf ec) of
                        ("Pack", "ExVal", _) => K ("Pack", [e])
                      | ("Pack", "ExName", _) => K ("Pack", [K ("ExVal_ExName", [e])])
                      | (_, _, SOME (DData alts)) =>
                          (case List.find (fn (h, args) => case args of [HC c'] => h = c' andalso isSome (altIn (c', ac)) | _ => false) alts of
                             SOME (h, [HC c']) => K (ctorOfAlt (ec, h), [K (ctorOfAlt (c', ac), [e])])
                           | _ => e)
                      | _ => e))
    | (HL ex, HL ac) => if htyEq (ex, ac) then e else (case coerceVal (ex, ac, V "x_") of V "x_" => e | body => A ("mapList", [Lam ([PV "x_"], body), e]))
    | _ => e

  fun tr (exp0 : hty, t : term) : exp =
    let val exp = expandAlias exp0 in
    case exp of
      HOut a => trOut (a, t)
    | _ =>
    case t of
      Con (n, []) =>
        if isMeta t then
          (let val m = metaName t
           in if m = "k" andalso isSome (!kVector) then A ("length", [V (valOf (!kVector))])
              else coerceVal (exp, htyOfMeta (!curSem, m), metaVar m) end)
        else if List.exists (fn ch => ch = #"/") (String.explode n) then phraseCtor (n, [])
        else if n = "tys" orelse n = "tyvars" orelse n = "seq" orelse n = "set" then (case expandAlias exp of HC "Env" => emptyOf exp | HC "DEnv" => emptyOf exp | _ => L [])
        else (case n of
                "<>" => NoneE
              | "@exn" => coerceVal (exp, HC "Type", A ("type_exn", []))
              | "@Match" => coerceVal (exp, HC "ExName", A ("exname_Match", []))
              | "@Bind" => coerceVal (exp, HC "ExName", A ("exname_Bind", []))
              | "FAIL" => K ("Out_fail", [])
              | _ => (case constClass n of
                        SOME c => coerceVal (exp, HC c, K (ctorOfAlt (c, n), []))
                      | NONE => fail ("prover: no translation for the constant " ^ n)))
    | Con ("<>", [x]) => SomeE (tr ((case exp of HO h => h | _ => HU), x))
    | Con ("tuple", xs) =>
        (case exp of
           HC c => (case tupleAlt (c, xs) of
                      SOME (wrap, c', cs) => wrap (K (ctorOfAlt (c', "tuple" ^ Int.toString (List.length xs)), ListPair.map tr (cs, xs)))
                    | NONE => (case defOf c of
                                 SOME (DTuple cs) => tupleCtor (c, cs, xs)
                               | _ => T (List.map (fn x => tr (HU, x)) xs)))
         | HT cs => if List.length cs = List.length xs then T (ListPair.map tr (cs, xs)) else T (List.map (fn x => tr (HU, x)) xs)
         | _ => T (List.map (fn x => tr (HU, x)) xs))
    | Map ME => emptyOf exp
    | Con ("@map", kvs) =>
        if List.exists (fn Con ("@ellipsis", []) => true | _ => false) kvs then
          (* {t1 |-> t, ..., tn |-> t}: the map of the vector t^(k) to t (rule 78) *)
          (case kvs of
             k1 :: v :: _ => let val base = baseName (metaName k1) val x = base ^ "_i"
                                 val (kc, vc) = mapKV exp
                             in noteVar (vecName base, TList (tyNamed (htyOfMeta (!curSem, base ^ "^(k)"))));
                                A ("mapList", [Lam ([PV x], T [V x, tr (vc, v)]), V (vecName base)]) end
           | _ => fail "prover: the ellipsis map")
        else
          let val mc = if isMapClass exp then exp else (case kvs of key :: _ => mapClassOfKey (keyClassOfTerm key) | [] => exp)
              val (k, v) = mapKV mc
              fun go (key :: value :: rest) = T [tr (k, key), tr (v, value)] :: go rest | go _ = []
          in coerceVal (exp, mc, L (go kvs)) end
    | Con ("@set", xs) =>
        if List.exists (fn Con ("@ellipsis", []) => true | _ => false) xs then
          (case xs of x1 :: _ => let val base = baseName (metaName x1) in noteVar (vecName base, TList (tyNamed (htyOfMeta (!curSem, base ^ "^(k)")))); V (vecName base) end | [] => L [])
        else L (List.map (fn x => tr (setElem exp, x)) xs)
    | Con ("tys", xs) => L (List.map (fn x => tr ((case exp of HL a => a | _ => HU), x)) xs)
    | Con ("seq", xs) => L (List.map (fn x => tr ((case exp of HL a => a | _ => HU), x)) xs)
    | Con ("@+", [Con ("@+", [a, Con ("@ellipsis", [])]), b]) =>
        (* E1 + ... + En (rules 22, 121): the fold of the vector E^(k) *)
        let val base = baseName (metaName a) val ca = pick (exp, clsOf a)
        in noteVar (vecName base, TList (tyNamed (htyOfMeta (!curSem, base ^ "^(k)")))); A ("plus_" ^ clsName ca ^ "_list", [V (vecName base)]) end
    | Con ("@+", [a, b]) =>
        let val cb = clsOf b
            val ca = (case a of Map ME => pick (exp, cb) | _ => pick (exp, clsOf a))
            val ca = if known ca then ca else cb
        in if isMapClass ca orelse isSetClass ca then
             (case (cb, b) of
                (HOut _, _) => A ("plusMapOut", [tr (ca, a), tr (cb, b)])          (* VE + VE/FAIL (6.7) *)
              | _ => coerceVal (exp, ca, if isSetClass ca then A (unionName ca, [tr (ca, a), tr (ca, b)]) else A (plusName ca, [tr (ca, a), tr (ca, b)])))
           else (case (ca, cb) of
                   (HC c, HOut _) => A ("plus_" ^ c ^ "_out", [tr (ca, a), tr (cb, b)])
                 | _ => A ("plus_" ^ clsName ca ^ "_" ^ clsName cb, [tr (ca, a), tr (cb, b)]))
        end
    | Con ("@(+)", [a, b]) =>
        let val ca = pick (exp, clsOf a) val cb = clsOf b
        in if htyEq (ca, HC "ProgBasis") then A ("oplus_ProgBasis_ProgBasis", [tr (ca, a), tr (ca, b)])
           else A ("oplus_" ^ clsName ca ^ "_" ^ clsName cb, [tr (ca, a), tr (cb, b)]) end
    | Con ("@of", [Str comp, x]) =>
        let val cx = clsOf x
        in case (comp, cx) of
             ("is", _) => A ("snd", [tr (cx, x)])
           | _ => A (comp ^ "_of_" ^ clsName cx, [tr (cx, x)])
        end
    | Con ("@lookup", [Str kcls, e, k]) =>
        (* a lookup inside a term (r(lab) of rules 141 and 142): hoisted into a premise binding a fresh variable *)
        let val ce = clsOf e
            val n = "lk" ^ Int.toString (List.length (!hoisted))
            val _ = noteVar (n, tyNamed (lookupVal (kcls, ce)))
            val _ = hoisted := !hoisted @ [Eq (A (lookupName (kcls, ce), [tr (ce, e), tr (HC kcls, k)]), SomeE (V n))]
        in coerceVal (exp, lookupVal (kcls, ce), V n) end
    | Con ("@tynames", [x]) => let val cx = clsOf x in A ("tynames_" ^ clsName cx, [tr (cx, x)]) end
    | Con ("@tyvars", [x]) => let val cx = clsOf x in A ("tyvars_" ^ clsName cx, [tr (cx, x)]) end
    | Con ("@Dom", [m]) => let val cm = clsOf m in (case expandAlias cm of HC "Env" => A ("Dom_Env", [tr (cm, m)]) | HC "DEnv" => A ("Dom_DEnv", [tr (cm, m)]) | _ => A ("Dom", [tr (cm, m)])) end
    | Con ("@Ran", [m]) => A ("Ran", [tr (clsOf m, m)])
    | Con ("@inter", [a, b]) => let val c = pick (exp, pick (clsOf a, clsOf b)) in A ("interSet", [tr (c, a), tr (c, b)]) end
    | Con ("@union", [a, b]) => let val c = pick (exp, pick (clsOf a, clsOf b)) in A (unionName c, [tr (c, a), tr (c, b)]) end
    | Con ("@\\", [a, b]) => let val c = pick (exp, pick (clsOf a, clsOf b)) in A ("diffSet", [tr (c, a), tr (c, b)]) end
    | Con ("@Clos_", [c, vb, ve]) => A ("Clos_C_valbind", [tr (HC "Context", c), tr (HC "valbind", vb), tr (HC "ValEnv", ve)])
    | Con ("@Clos", [ve]) => A ("Clos_ValEnv", [tr (HC "ValEnv", ve)])
    | Con ("@Rec", [ve]) => A ("Rec_DValEnv", [tr (HC "DValEnv", ve)])
    | Con ("@Inter", [x]) => let val cx = clsOf x in A ("Inter_" ^ clsName cx, [tr (cx, x)]) end
    | Con ("@cutdown", [e, i]) =>
        let val ce = clsOf e
            val n = "cd" ^ Int.toString (List.length (!hoisted))
            val _ = noteVar (n, tyNamed ce)
            val _ = hoisted := !hoisted @ [A ("cutdown_" ^ clsName ce, [tr (ce, e), tr (HC "Int", i), V n])]
        in V n end
    | Con ("@type", [s]) => coerceVal (exp, HC "Type", A ("type_of_scon", [tr (HC "SCon", s)]))
    | Con ("@val", [s]) => coerceVal (exp, HC "Val", A ("val_of_scon", [tr (HC "SCon", s)]))
    | Con ("@arity", [x]) => (case clsOf x of HC "TypeFcn" => A ("arity_TypeFcn", [tr (HC "TypeFcn", x)]) | _ => A ("tyname_arity", [tr (HC "TyName", x)]))
    | Con ("@tyapp", [tys, theta]) => coerceVal (exp, HC "Type", A ("apply_TypeFcn", [tr (HC "TypeFcn", theta), tr (HL (HC "Type"), tys)]))
    | Con ("@realise", [phi, x]) => let val cx = pick (exp, clsOf x) in A ("realise_" ^ clsName cx, [tr (HC "Realisation", phi), tr (cx, x)]) end
    | Con ("@Abs", [te, e]) => A ("Abs_Env", [tr (HC "TyEnv", te), tr (HC "Env", e)])
    | Con ("@APPLY", [b, v]) => A ("APPLY", [tr (HC "BasVal", b), tr (HC "Val", v)])
    | Con ("Pack", [e]) => coerceVal (exp, HC "Pack", K ("Pack", [tr (HC "ExVal", e)]))
    | Con ("Sig", [tset, e]) => K ("Sig", [tr (HC "TyNameSet", tset), tr (HC "Env", e)])
    | Con ("FunSig", [tset, e, sg]) => K ("FunSig", [tr (HC "TyNameSet", tset), tr (HC "Env", e), tr (HC "Sig", sg)])
    | Con ("forall", [vs, body]) => coerceVal (exp, HC "TypeScheme", K ("TypeScheme_forall", [tr (HL (HC "TyVar"), vs), tr (HC "Type", body)]))
    | Con ("Lambda", [vs, body]) => coerceVal (exp, HC "TypeFcn", K ("TypeFcn_Lambda", [tr (HL (HC "TyVar"), vs), tr (HC "Type", body)]))
    | Con ("con", [tys, t]) => coerceVal (exp, HC "Type", K ("Type_con", [tr (HL (HC "Type"), tys), tr (HC "TyName", t)]))
    | Con ("->", [a, b]) => coerceVal (exp, HC "Type", K ("Type_arrow", [tr (HC "Type", a), tr (HC "Type", b)]))
    | Con ("rec", [row]) => coerceVal (exp, HC "Type", K ("Type_rec", [tr (HC "RowType", row)]))
    | Con (":", [a, b]) => T [tr (HU, a), tr (HU, b)]
    (* the ground forms of the engine's values (the replay, replay.sml): a free type variable, the engine's tyvar and
       tyvars, a row, a non-empty map, a set, a long identifier, a special constant, an environment constant *)
    | Var (ref (Free {id, ...})) =>
        (case expandAlias exp of HC "TyVar" => S ("'?" ^ Int.toString id) | _ => coerceVal (exp, HC "Type", K ("Type_tyvar", [S ("'?" ^ Int.toString id)])))
    | Var (ref (Bound t')) => tr (exp, t')
    | Con ("tyvar", [Str s]) => (case expandAlias exp of HC "TyVar" => S s | HC "string" => S s | _ => coerceVal (exp, HC "Type", K ("Type_tyvar", [S s])))
    | Con ("tyvars", xs) => L (List.map (fn x => tr (HC "TyVar", x)) xs)
    | Con ("row", _) =>
        let val (fields, tail) = flatRow t
            val _ = (case tail of Con ("closed", []) => () | _ => fail ("prover: an open row in a value: " ^ toString t))
            val rowCls = (case expandAlias exp of HC "Type" => HC "RowType" | h => h)
            val (k, v) = (case mapKV rowCls of (HU, _) => (HC "Lab", HC "Type") | kv => kv)
        in coerceVal (exp, rowCls, L (List.map (fn (lab, tau) => T [tr (k, lab), tr (v, tau)]) fields)) end
    | Map kvs =>
        let val mc = if isMapClass exp then exp else (case mapList kvs of (key, _) :: _ => mapClassOfKey (keyClassOfTerm key) | [] => exp)
            val (k, v) = mapKV mc
        in coerceVal (exp, mc, L (List.map (fn (key, value) => T [tr (k, key), tr (v, value)]) (mapList kvs))) end
    | Con ("set", xs) => L (List.map (fn x => tr (setElem exp, x)) xs)
    | Con ("long", xs) =>
        let val strs = List.map (fn Str s => S s | x => tr (HC "StrId", x)) xs
        in T [L (List.take (strs, List.length strs - 1)), List.last strs] end
    | Con ("scon", Str kind :: value :: _) =>
        T [S kind, S (case value of Int n => IntInf.toString n | Str s => s | _ => toString value)]
    | Con ("@envconst", [Int i]) => A ("env_" ^ IntInf.toString i, [])
    | Con (n, args) =>
        if List.exists (fn ch => ch = #"/") (String.explode n) then phraseCtor (n, args)
        else (case altOf n of
                SOME (c, cs) =>
                  let val cs = if List.length cs = List.length args then cs else List.map (fn _ => HU) args
                  in coerceVal (exp, HC c, K (ctorOfAlt (c, n), ListPair.map tr (cs, args))) end
              | NONE =>
                (case defOf (rc (!curSem, n)) of
                   SOME (DTuple cs) => tupleCtor (rc (!curSem, n), cs, args)
                 | SOME (DAttr attrs) => K (ctorOfClass n, List.map (fn a => tr (HU, a)) args)
                 | _ => fail ("prover: no translation for " ^ toString t)))
    | Str s => (case exp of
                  HC c => if isLongClass c then T [L [], S s] else if c = "SCon" then T [S "op", S s]
                          else if isIdClass c orelse not (hasClass c) then S s
                          else coerceVal (exp, HC "VId", S s)
                | _ => S s)
    | Int n => (case exp of HC c => if isIdClass c then S (IntInf.toString n) else N (IntInf.toInt n) | _ => N (IntInf.toInt n))
    | Atom ("t", i) => let val (_, k, eq) = tyNameInfo i in coerceVal (exp, HC "TyName", K ("TyName", [N i, N k, B eq])) end
    | Atom ("en", i) => coerceVal (exp, HC "ExName", N i)
    | Atom (_, i) => coerceVal (exp, HC "Addr", N i)
    end
  (* a tuple alternative of a datatype class fitting the components' classes (Val's (vid, v') or, through its ExVal
     alternative, (en, v)): the wrapping, the class whose alternative it is, and the component classes *)
  and tupleAlt (c : string, xs : term list) : ((exp -> exp) * string * hty list) option =
    let val n = "tuple" ^ Int.toString (List.length xs)
        fun fits (cs : hty list) = List.length cs = List.length xs andalso
                                   ListPair.all (fn (cl, x) => let val cx = clsOf x in not (known cx) orelse htyEq (expandAlias cx, expandAlias cl) orelse
                                                                                       (case (expandAlias cl, expandAlias cx) of (HC a, HC b) => isSome (altIn (a, b)) | _ => false) end) (cs, xs)
        fun viaAlt () =
          (case defOf c of
             SOME (DData alts) =>
               (case List.find (fn (h, args) => case args of [HC c'] => h = c' andalso (case altIn (c', n) of SOME cs' => fits cs' | NONE => false) | _ => false) alts of
                  SOME (h, [HC c']) => SOME (fn e => K (ctorOfAlt (c, h), [e]), c', valOf (altIn (c', n)))
                | _ => NONE)
           | _ => NONE)
    in case altIn (c, n) of
         SOME cs => if fits cs then SOME (fn e => e, c, cs) else (case viaAlt () of SOME r => SOME r | NONE => SOME (fn e => e, c, cs))
       | NONE => viaAlt ()
    end
  (* a tuple term at a tuple class: the constructor over the components; a Basis written with four components in the
     dynamic semantics (its T empty) is the three-component DBasis; a FunctorClosure's (strid : I) is two components *)
  and tupleCtor (c : string, cs : hty list, xs : term list) : exp =
    let val xs = List.concat (List.map (fn Con (":", [a, b]) => [a, b] | x => [x]) xs)
        val xs = if c = "DBasis" andalso List.length xs = 4 then List.tl xs else xs
        val cs = if List.length cs = List.length xs then cs else List.map (fn _ => HU) xs
    in K (ctorOfClass c, ListPair.map tr (cs, xs)) end
  and emptyOf (exp : hty) : exp =
    case expandAlias exp of
      HC c => (case defOf c of
                 SOME (DTuple cs) => K (ctorOfClass c, List.map emptyOf cs)
               | SOME (DData _) => (case altIn (c, "rec") of SOME _ => K ("Type_rec", [L []]) | NONE => (case altIn (c, "Record") of SOME _ => K (ctorOfAlt (c, "Record"), [L []]) | NONE => L []))
               | _ => L [])
    | _ => L []
  and unionName (c : hty) : string =
    case setElem c of HC "TyName" => "unionSetT" | HC "ExName" => "unionSetN" | HC "Addr" => "unionSetN" | _ => "unionSet"
  and plusName (c : hty) : string =
    case mapKV c of
      (HC "Lab", _) => "plusMapL" | (HC "Addr", _) => "plusMapN" | (HC "ExName", _) => "plusMapN" | (HC "TyName", _) => "plusMapT" | _ => "plusMap"
  (* a phrase: the production's constructor over its arguments; X1 ... Xn of a sequence is one list argument *)
  and phraseCtor (n : string, args : term list) : exp =
    if n = "ty/_" then K ("Ty_wildcard", []) else
    let val pr = prodOf n
        fun go (syms : sym list, args : term list) : exp list =
          case (syms, args) of
            ([], _) => []
          | (Rules.N a :: Rules.T "..." :: Rules.N b :: rest, x1 :: xn :: more) =>
              if isMeta x1 andalso isMeta xn then
                (let val base = baseName (metaName x1) in noteVar (vecName base, TList (tyNamed (phraseArgClass a))); V (vecName base) :: go (rest, more) end)
              else tr (HL (phraseArgClass a), x1) :: go (rest, xn :: more)
          | (Rules.N a :: Rules.T "..." :: Rules.N b :: rest, [x]) => tr (HL (phraseArgClass a), x) :: go (rest, [])
          | (Rules.N c :: rest, x :: more) => tr (phraseArgClass c, x) :: go (rest, more)
          | (Rules.Opt inner :: rest, x :: more) =>
              if hasNonterm (Rules.Opt inner) then
                (case (x, !curSem) of
                   (Con ("<>", [Con (m, [])]), "dynamic") =>
                     (* the reduced syntax (6.1, 7.1): a type in an option a dynamic rule ignores *)
                     if String.isPrefix "$" m andalso P.classOf (String.extract (m, 1, NONE)) = "ty" then
                       (noteVar ("ty_opt", TOpt (TName "ty")); V "ty_opt" :: go (rest, more))
                     else tr (HO (case argClasses inner of [h] => h | hs => HT hs), x) :: go (rest, more)
                 | _ => tr (HO (case argClasses inner of [h] => h | hs => HT hs), x) :: go (rest, more))
              else go (rest, x :: more)
          | (Rules.T _ :: rest, _) => go (rest, args)
          | (_ :: rest, []) => go (rest, [])
    in K (ctorOfProd pr, go (#syms pr, args)) end
  (* a term in an outcome position: the unions v/p, v/p/FAIL, VE/FAIL of 6.7 *)
  and trOut (a : hty, t : term) : exp =
    case t of
      Con (n, []) =>
        if isMeta t andalso isUnion (metaName t) then metaVar (metaName t)
        else if isMeta t andalso htyEq (expandAlias (htyOfMeta (!curSem, metaName t)), HC "Pack") then K ("Out_pack", [metaVar (metaName t)])
        else if n = "FAIL" then K ("Out_fail", [])
        else K ("Out_val", [tr (a, t)])
    | Con ("Pack", [e]) => K ("Out_pack", [K ("Pack", [tr (HC "ExVal", e)])])
    | Con ("@+", [x, y]) => if isMeta y andalso isUnion (metaName y) then A ("plusMapOut", [tr (a, x), metaVar (metaName y)]) else K ("Out_val", [tr (a, t)])
    | Con ("@APPLY", _) => tr (HU, t)
    | _ => K ("Out_val", [tr (a, t)])

  (* the class an equation compares at: the larger of the two when one injects into the other (v = {} + r in Val) *)
  fun injects (into : hty, from : hty) : bool = (case coerceVal (into, from, V "x_") of V "x_" => false | _ => true)
  fun eqClass (cl : hty, cr : hty) : hty =
    if not (known cl) then cr else if not (known cr) then cl
    else if htyEq (expandAlias cl, expandAlias cr) then cl
    else if injects (cl, cr) then cl else if injects (cr, cl) then cr else cl
  (* a side condition: a list of propositions *)
  fun cond (c : term) : exp list =
    case c of
      Con ("@=", [Con ("@lookup", [Str kcls, e, k]), r]) =>
        let val ce = clsOf e
        in if isMeta k andalso isVector (metaName k) then
             (* E(longtyconi) = (ti, VEi), i = 1..n (rule 78): the lookup of the vector, the pairs zipped *)
             let val pairs = (case (r, expandAlias (lookupVal (kcls, ce))) of
                                (Con ("tuple", xs), HT cs) => if List.length cs = List.length xs then A ("zip", ListPair.map (fn (c, x) => tr (HL c, x)) (cs, xs)) else A ("zip", List.map (fn x => tr (HU, x)) xs)
                              | _ => tr (HL (lookupVal (kcls, ce)), r))
             in [Eq (A (lookupName (kcls, ce) ^ "_list", [tr (ce, e), tr (HL (HC kcls), k)]), SomeE pairs)] end
           else [Eq (A (lookupName (kcls, ce), [tr (ce, e), tr (HC kcls, k)]), SomeE (tr (lookupVal (kcls, ce), r)))]
        end
    | Con ("@=", [Con ("@of", [Str "is", Con ("@lookup", [Str kcls, e, k])]), r]) =>
        (* is of C(vid) = #v: the status of the entry, when there is one *)
        let val ce = clsOf e
        in [Case (A (lookupName (kcls, ce), [tr (ce, e), tr (HC kcls, k)]), [(PSome (PT [PW, PV "is_"]), Eq (V "is_", tr (HC "IdStatus", r))), (PNone, B false)])] end
    | Con ("@=", [l, r]) => let val cl = eqClass (clsOf l, clsOf r) in [Eq (tr (cl, l), tr (cl, r))] end
    | Con ("@<>", [l, r]) => let val cl = eqClass (clsOf l, clsOf r) in [Ne (tr (cl, l), tr (cl, r))] end
    | Con ("@notin", [x, Con ("@Dom", [m])]) =>
        let val cm = clsOf m val cx = clsOf x
        in case expandAlias cm of
             HC "Context" => [Eq (A (lookupName (clsName cx, cm), [tr (cm, m), tr (cx, x)]), NoneE)]
           | HC "Env" => [Eq (A (lookupName (clsName cx, cm), [tr (cm, m), tr (cx, x)]), NoneE)]
           | HC "DEnv" => [Eq (A (lookupName (clsName cx, cm), [tr (cm, m), tr (cx, x)]), NoneE)]
           | _ => [A ("notin", [tr (cx, x), A ("Dom", [tr (cm, m)])])]
        end
    | Con ("@notin", [x, Con ("@prod", [Con ("@set", [y])])]) =>
        (* v notin {vid} x Val: v is not a value constructed with vid (6.7, rules 145 and 147) *)
        (case clsOf y of
           HC "ExName" => [Not (A ("val_is_exn_app", [tr (HC "ExName", y), tr (HC "Val", x)]))]
         | _ => [Not (A ("val_is_con_app", [tr (HC "VId", y), tr (HC "Val", x)]))])
    | Con ("@notin", [x, s]) => [A ("notin", [tr (setElem (clsOf s), x), tr (clsOf s, s)])]
    | Con ("@in", [x, s]) => [A ("memSet", [tr (setElem (clsOf s), x), tr (clsOf s, s)])]
    | Con ("@subset", [a, b]) => let val cs = pick (clsOf a, clsOf b) in [A ("subsetSet", [tr (cs, a), tr (cs, b)])] end
    | Con ("@>", [sigma, tau]) => [A ("generalises", [tr (HC "TypeScheme", sigma), tr (HC "Type", tau)])]
    | Con ("@>=<", [sg, e', e]) => [A ("sig_match", [tr (HC "Sig", sg), tr (HC "Env", e'), tr (HC "Env", e)])]
    | Con ("@funsiginst", [Con ("@lookup", [Str kcls, b, funid]), Con ("tuple", [e'', Con ("Sig", [t', e'])]), e, e''']) =>
        (* B(funid) >= (E'', (T') E'), E > E'' (rule 54): the functor signature looked up, then instantiated and matched *)
        (noteVar ("Phi", TName "funsig");
         [Eq (A (lookupName (kcls, clsOf b), [tr (clsOf b, b), tr (HC kcls, funid)]), SomeE (V "Phi")),
          A ("funsig_match", [V "Phi", tr (HC "Env", e''), tr (HC "TyNameSet", t'), tr (HC "Env", e'), tr (HC "Env", e)])])
    | Con ("@maximises", [te]) => [A ("maximises_TyEnv", [tr (HC "TyEnv", te)])]
    | Con ("@or", [a, b]) => [Or (conj (cond a), conj (cond b))]
    | Con ("@not", [a]) => [Not (conj (cond a))]
    | Con ("@admits", [Con ("@some", [v])]) =>
        let val base = baseName (metaName v) in noteVar (vecName base, TList (TName "tyname")); [A ("existsList", [Lam ([PV "t_i"], A ("tyname_equality", [V "t_i"])), V (vecName base)])] end
    | Con ("@admits", [x]) =>
        (case expandAlias (clsOf x) of
           HC "TyName" => [A ("tyname_equality", [tr (HC "TyName", x)])]
         | HC "TypeFcn" => [A ("admits_eq_TypeFcn", [tr (HC "TypeFcn", x)])]
         | _ => [A ("admits_eq_Type", [tr (HC "Type", x)])])
    | Con ("@implies", [a, b]) => [Imp (conj (cond a), conj (cond b))]
    | Con ("@forall", [pat, set, body]) =>
        (* forall (t, VE') in Ran TE, phi: every element; a component bound to a TyName where the element holds a
           TypeFcn (the type structures of a datatype) is the name the type function is, when it is one *)
        let val elem = (case set of
                          Con ("@Ran", [m]) => #2 (mapKV (clsOf m))
                        | Con ("@Dom", [m]) => #1 (mapKV (clsOf m))
                        | _ => setElem (clsOf set))
            val pats = (case pat of Con ("tuple", xs) => xs | x => [x])
            val elems = (case elem of HT cs => if List.length cs = List.length pats then cs else List.map (fn _ => HU) pats | h => [h])
            val binds = ListPair.map (fn (p, e) =>
                          let val m = metaName p val v = varName m val cp = expandAlias (htyOfMeta (!curSem, m))
                          in if htyEq (e, HC "TypeFcn") andalso htyEq (cp, HC "TyName") then (PV (v ^ "_theta"), SOME (v, v ^ "_theta")) else (PV v, NONE) end) (pats, elems)
            val lamPat = (case binds of [(q, _)] => q | _ => PT (List.map #1 binds))
            val inner = conj (cond body)
            val guarded = List.foldr (fn ((_, SOME (v, theta)), b) => Case (A ("tyname_of_TypeFcn", [V theta]), [(PSome (PV v), b), (PNone, B true)]) | (_, b) => b) inner binds
        in [All (lamPat, tr (HU, set), guarded)] end
    | Con ("@wellformed", [e]) => let val ce = clsOf e in [A ("wellformed_" ^ clsName ce, [tr (ce, e)])] end
    | Con ("@iterate", [a, b]) =>
        (* C(longstrid1) = E1 ... C(longstridn) = En (rules 22, 121): the lookup of the vector of identifiers *)
        (case a of
           Con ("@=", [Con ("@lookup", [Str kcls, e, k1]), e1]) =>
             let val ce = clsOf e
                 val kb = baseName (metaName k1) val eb = baseName (metaName e1)
             in noteVar (vecName kb, TList (tyNamed (HC kcls))); noteVar (vecName eb, TList (tyNamed (lookupVal (kcls, ce))));
                [Eq (A (lookupName (kcls, ce) ^ "_list", [tr (ce, e), V (vecName kb)]), SomeE (V (vecName eb)))] end
         | _ => fail "prover: an iterated side condition of another shape")
    | _ => fail ("prover: no translation for the side condition " ^ toString c)
  and conj (es : exp list) : exp = (case es of [] => B true | [e] => e | e :: rest => And (e, conj rest))

  (* ---------- judgements ---------- *)
  fun judgOf (key : string) : jdecl = (case P.findJudg key of SOME j => j | NONE => fail ("prover: no judgement " ^ key))
  (* the classes of a judgement's inputs, phrase and outputs, under its own semantics *)
  fun jtypes (key : string) : hty list * hty * hty list =
    let val j = judgOf key
        val saved = !curSem
        val _ = curSem := #sem j
        val r = (List.map clsOf (#ins j), HC (#cls j), List.map clsOf (#outs j))
    in curSem := saved; r end
  val stateTy = TName "state"
  fun relSig (key : string) : ty list =
    let val (ins, ph, outs) = jtypes key val j = judgOf key
    in (if #state j then [stateTy] else []) @ List.map tyNamed ins @ [tyNamed ph] @ List.map tyNamed outs @ (if #state j then [stateTy] else []) end
  fun relSigList (key : string) : ty list =    (* the list relation of an indexed family: the inputs, a list of phrases, lists of outputs *)
    let val (ins, ph, outs) = jtypes key
    in List.map tyNamed ins @ [TList (tyNamed ph)] @ List.map (fn o' => TList (tyNamed o')) outs end
  val familyRels : string list ref = ref []       (* the judgement keys whose list relation a family premise needs *)

  (* the arguments of a judgement call: the inputs, the phrase and the outputs in the declared classes *)
  fun callArgs (c : jcall) : exp list * exp * exp list =
    let val (ins, ph, outs) = jtypes (#key c)
        val ins = if List.length ins = List.length (#ins c) then ins else List.map (fn _ => HU) (#ins c)
        val outs = if List.length outs = List.length (#outs c) then outs else List.map (fn _ => HU) (#outs c)
    in (ListPair.map tr (ins, #ins c), tr (ph, #phrase c), ListPair.map tr (outs, #outs c)) end

  (* ---------- free variables ---------- *)
  fun patVars (q : pat) : string list =
    case q of PV v => [v] | PC (_, ps) => List.concat (List.map patVars ps) | PT ps => List.concat (List.map patVars ps)
            | PCons (a, b) => patVars a @ patVars b | PSome p => patVars p | _ => []
  fun freeVars (e : exp) : string list =
    let fun go (e, bound, acc) =
          case e of
            V v => if mem (v, bound) orelse mem (v, acc) then acc else acc @ [v]
          | K (_, es) => List.foldl (fn (x, a) => go (x, bound, a)) acc es
          | A (_, es) => List.foldl (fn (x, a) => go (x, bound, a)) acc es
          | T es => List.foldl (fn (x, a) => go (x, bound, a)) acc es
          | L es => List.foldl (fn (x, a) => go (x, bound, a)) acc es
          | Cons (a, b) => go (b, bound, go (a, bound, acc)) | SomeE a => go (a, bound, acc)
          | Case (s, alts) => List.foldl (fn ((q, b), a) => go (b, patVars q @ bound, a)) (go (s, bound, acc)) alts
          | If (c, a, b) => go (b, bound, go (a, bound, go (c, bound, acc)))
          | Let (x, a, b) => go (b, x :: bound, go (a, bound, acc))
          | Lam (ps, b) => go (b, List.concat (List.map patVars ps) @ bound, acc)
          | Eq (a, b) => go (b, bound, go (a, bound, acc)) | Ne (a, b) => go (b, bound, go (a, bound, acc))
          | And (a, b) => go (b, bound, go (a, bound, acc)) | Or (a, b) => go (b, bound, go (a, bound, acc))
          | Not a => go (a, bound, acc) | Imp (a, b) => go (b, bound, go (a, bound, acc))
          | All (q, l, b) => go (b, patVars q @ bound, go (l, bound, acc))
          | Ex (vs, b) => go (b, List.map #1 vs @ bound, acc)
          | Ann (a, _) => go (a, bound, acc)
          | _ => acc
    in go (e, [], []) end
  fun typeOfVar (v : string) : ty =
    (case List.find (fn (w, _) => w = v) (!varTypes) of SOME (_, t) => t | NONE => fail ("prover: the variable " ^ v ^ " has no type"))

  (* ---------- the clauses of a rule: the conventions of 6.7 expanded ---------- *)
  fun clauseName (r : rule) = "rule_" ^ #label r ^ (if #inst r > 0 then "_" ^ Int.toString (#inst r) else "")
  fun ruleComment (r : rule) : string list =
    ("rule " ^ #label r ^ (if #inst r > 0 then "." ^ Int.toString (#inst r) else "") ^ " \"" ^ #name r ^ "\"" ^
     (if #inst r > 0 then " (the options as instance " ^ Int.toString (#inst r) ^ ")" else "")) ::
    List.map (fn l => "  " ^ l) (List.filter (fn l => not (String.isPrefix "----" l)) (#lines r))

  (* the premises in order, as (the proposition(s), the judgement call with its state out and its outcome position) *)
  datatype prem' = PremJ of {exps : exp list, args : exp list, outIx : int option, sOut : exp option, key : string, exempt : bool, packets : bool}
                 | PremS of exp list

  fun clausesOfRule (r : rule) : clause list =
    let
      val _ = curSem := #sem r
      val _ = varTypes := []
      val _ = hoisted := []
      fun takeHoisted () = let val hs = !hoisted in hoisted := []; hs end
      val vectors = List.filter isVector (List.concat (List.map (fn PJ {call, ...} => List.concat (List.map metasOf (#ins call @ [#phrase call] @ #outs call)) | PFam {call, ...} => List.concat (List.map metasOf (#ins call @ [#phrase call] @ #outs call)) | PS {cond, ...} => metasOf cond) (#prems r) @ [List.concat (List.map metasOf (#ins (#concl r) @ [#phrase (#concl r)] @ #outs (#concl r)))]))
      val _ = kVector := (case vectors of v :: _ => SOME (varName v) | [] => NONE)
      val jc = judgOf (#key (#concl r))
      val cls = #inst r
      (* the conclusion's explicit state, else the convention's s0 *)
      val (sIn, sOutC) = (case #st (#concl r) of
                            SOME (a, b) => (SOME (tr (HC "State", a)), SOME (tr (HC "State", b)))
                          | NONE => if #state jc then (noteVar ("s0", stateTy); (SOME (V "s0"), NONE)) else (NONE, NONE))
      val counter = ref 0
      fun freshState () = (counter := !counter + 1; let val v = "s" ^ Int.toString (!counter) in noteVar (v, stateTy); V v end)
      (* the premises, the state threaded left to right *)
      fun walk ([], cur, acc) = (List.rev acc, cur)
        | walk (p :: rest, cur, acc) =
            (case p of
               PS {cond = c, ...} => let val es = cond c val hs = takeHoisted () in walk (rest, cur, PremS (hs @ es) :: acc) end
             | PFam {call, ...} =>
                 let val (ins, ph, outs) = callArgs call
                     val _ = familyRels := addU (#key call, !familyRels)
                     val acc = (case takeHoisted () of [] => acc | hs => PremS hs :: acc)
                 in walk (rest, cur, PremJ {exps = [A (relName (#key call) ^ "_list", ins @ [ph] @ outs)], args = [], outIx = NONE, sOut = NONE, key = #key call, exempt = true, packets = false} :: acc) end
             | PJ {call, ...} =>
                 let val jp = judgOf (#key call)
                     val (ins, ph, outs) = callArgs call
                     val acc = (case takeHoisted () of [] => acc | hs => PremS hs :: acc)
                     val (stIn, stOut, cur') =
                       (case (#st call, #state jp) of
                          (SOME (a, b), _) => (SOME (tr (HC "State", a)), SOME (tr (HC "State", b)), cur)
                        | (NONE, true) => let val s' = freshState () in (cur, SOME s', SOME s') end
                        | (NONE, false) => (NONE, NONE, cur))
                     val stIn = (case (stIn, #state jp) of (NONE, true) => (case cur of SOME s => SOME s | NONE => fail ("prover: rule " ^ #label r ^ ": a premise under state in a rule without one")) | _ => stIn)
                     val pre = (case stIn of SOME s => [s] | NONE => []) @ ins @ [ph]
                     val post = (case stOut of SOME s => [s] | NONE => [])
                     val args = pre @ outs @ post
                     val rel = relName (#key call)
                     val e = if #neg call then
                               (* B |-STAT topdec =/=> (rule 187): no B' elaborates *)
                               let val (_, _, outCls) = jtypes (#key call)
                                   val evs = List.map (fn (i, c) => ("x_" ^ Int.toString i, tyNamed c)) (ListPair.zip (List.tabulate (List.length outCls, fn i => i), outCls))
                               in Not (Ex (evs, A (rel, pre @ List.map (fn (v, _) => V v) evs @ post))) end
                             else A (rel, args)
                     (* the packet convention applies to a premise under packets whose result is not written as a packet *)
                     val outIsPacket = (case #outs call of
                                          [Con ("Pack", _)] => true
                                        | [o'] => isMeta o' andalso isUnion (metaName o') andalso mem ("p", unionParts (metaName o'))
                                        | _ => false)
                 in walk (rest, cur', PremJ {exps = [e], args = args, outIx = if #packets jp andalso not outIsPacket andalso not (#neg call) then SOME (List.length pre) else NONE,
                                               sOut = stOut, key = #key call, exempt = #exempt r, packets = #packets jp} :: acc) end)
      val (prems, cur) = walk (#prems r, sIn, [])
      (* a union metavariable of a judgement under packets written without p (v'/FAIL in rule 111) is never a packet *)
      fun unionConstraints (c : jcall) : exp list =
        let val j = judgOf (#key c)
        in List.concat (ListPair.map (fn (o', decl) =>
             if isMeta o' andalso isUnion (metaName o') andalso #packets j andalso not (mem ("p", unionParts (metaName o'))) then [Not (A ("is_pack", [metaVar (metaName o')]))]
             else []) (#outs c, #outs j)) end
      val constraints = List.foldl (fn (e, acc) => if List.exists (fn x => x = e) acc then acc else acc @ [e]) []
                          (unionConstraints (#concl r) @ List.concat (List.map (fn PJ {call, ...} => unionConstraints call | _ => []) (#prems r)))
      (* the conclusion *)
      val (cins, cph, couts) = callArgs (#concl r)
      val hoistedC = takeHoisted ()
      val sOut = (case sOutC of SOME s => SOME s | NONE => if #state jc then cur else NONE)
      val cpre = (case sIn of SOME s => [s] | NONE => []) @ cins @ [cph]
      val concl = A (relName (#key (#concl r)), cpre @ couts @ (case sOut of SOME s => [s] | NONE => []))
      val premExps = hoistedC @ List.concat (List.map (fn PremJ {exps, ...} => exps | PremS es => es) prems) @ constraints
      fun varsOf (es : exp list) : (string * ty) list =
        List.map (fn v => (v, typeOfVar v)) (List.foldl (fn (e, acc) => List.foldl (fn (v, a) => if mem (v, a) then a else a @ [v]) acc (freeVars e)) [] es)
      val normal = {name = clauseName r, comment = ruleComment r, vars = varsOf (concl :: premExps), prems = premExps, concl = concl}
      (* the packet clauses: one per judgement premise the convention applies to, from the premises before it *)
      val pName = if List.exists (fn (v, _) => v = "p") (!varTypes) then "p'" else "p"
      val _ = noteVar (pName, TName "pack")
      fun packetClauses (done, [], k) = []
        | packetClauses (done, p :: rest, k) =
            (case p of
               PremJ {args, outIx = SOME ix, sOut, key, exempt, ...} =>
                 if exempt orelse not (#packets jc) then packetClauses (done @ [p], rest, k + 1)
                 else
                   let val args' = List.take (args, ix) @ [K ("Out_pack", [V pName])] @ (case sOut of SOME s => [s] | NONE => [])
                       val pj = A (relName key, args')
                       val prior = hoistedC @ List.concat (List.map (fn PremJ {exps, ...} => exps | PremS es => es) done)
                       val concl' = A (relName (#key (#concl r)), cpre @ [K ("Out_pack", [V pName])] @ (case sOut of SOME s => [s] | NONE => (case sIn of SOME s => [s] | NONE => [])))
                       val prems' = prior @ [pj]
                   in {name = clauseName r ^ "_p" ^ Int.toString k, comment = ["rule " ^ #label r ^ (if #inst r > 0 then "." ^ Int.toString (#inst r) else "") ^ ": the exception convention (6.7) at judgement premise " ^ Int.toString k],
                       vars = varsOf (concl' :: prems'), prems = prems', concl = concl'} :: packetClauses (done @ [p], rest, k + 1)
                   end
             | PremJ _ => packetClauses (done @ [p], rest, k + 1)
             | PremS _ => packetClauses (done @ [p], rest, k))
    in normal :: packetClauses ([], prems, 1) end

  (* the list relation of an indexed family (rule 46): nil and cons *)
  fun familyClauses (key : string) : clause list =
    let val (ins, ph, outs) = jtypes key
        val rel = relName key val relL = rel ^ "_list"
        val insV = List.map (fn (i, c) => ("i" ^ Int.toString i, tyNamed c)) (ListPair.zip (List.tabulate (List.length ins, fn i => i), ins))
        val outsV = List.map (fn (i, c) => ("o" ^ Int.toString i, tyNamed c)) (ListPair.zip (List.tabulate (List.length outs, fn i => i), outs))
        val insE = List.map (fn (v, _) => V v) insV
    in [{name = relL ^ "_nil", comment = ["the indexed family (1 <= i <= k) over an empty sequence"], vars = insV,
         prems = [], concl = A (relL, insE @ [L []] @ List.map (fn _ => L []) outsV)},
        {name = relL ^ "_cons", comment = ["the indexed family: the first member and the rest"],
         vars = insV @ [("x", tyNamed ph), ("xs", TList (tyNamed ph))] @ outsV @ List.map (fn (v, t) => (v ^ "s", TList t)) outsV,
         prems = [A (rel, insE @ [V "x"] @ List.map (fn (v, _) => V v) outsV), A (relL, insE @ [V "xs"] @ List.map (fn (v, _) => V (v ^ "s")) outsV)],
         concl = A (relL, insE @ [Cons (V "x", V "xs")] @ List.map (fn (v, _) => Cons (V v, V (v ^ "s"))) outsV)}]
    end

  (* ---------- the blocks: the judgements by semantics and file, in load order ---------- *)
  fun fileBase (f : string) : string =
    let val b = List.last (String.fields (fn c => c = #"/") f)
    in if String.isSuffix ".rs" b then String.substring (b, 0, String.size b - 3) else b end
  fun blockOf (j : jdecl) : string = (case #sem j of "programs" => "exec_programs" | s => (if s = "static" then "elab_" else "eval_") ^ fileBase (#file j))
  fun blocks () : (string * jdecl list) list =
    List.foldl (fn (j, acc) => let val b = blockOf j in if List.exists (fn (n, _) => n = b) acc then List.map (fn (n, js) => if n = b then (n, js @ [j]) else (n, js)) acc else acc @ [(b, [j])] end) [] (!P.judgs)

  (* ---------- reachability over the classes ---------- *)
  fun classesOfHty (h : hty) : string list =
    case h of HC c => [c] | HT hs => List.concat (List.map classesOfHty hs) | HL a => classesOfHty a | HO a => classesOfHty a | HOut a => classesOfHty a | HU => []
  fun refsOfDef (d : cdef) : string list =
    case d of
      DAtom => [] | DAttr attrs => List.concat (List.map (classesOfHty o #2) attrs)
    | DData alts => List.concat (List.map (fn (_, hs) => List.concat (List.map classesOfHty hs)) alts)
    | DMap (k, v) => classesOfHty k @ classesOfHty v | DTuple hs => List.concat (List.map classesOfHty hs)
    | DSet a => classesOfHty a | DVec a => classesOfHty a | DAlias a => classesOfHty a
  fun refsOfClass (c : string) : string list =
    if isPhrase c then List.concat (List.map (fn pr => List.concat (List.map classesOfHty (argClasses (#syms pr)))) (List.filter (fn pr => #cls pr = c) (!P.prods)))
    else if c = "tyvarseq" then ["TyVar"] else if c = "tyseq" then ["ty"]
    else (case defOf c of SOME d => refsOfDef d | NONE => [])
  fun closure (roots : string list) : string list =
    let fun go ([], seen) = seen
          | go (c :: rest, seen) = if mem (c, seen) then go (rest, seen) else go (rest @ refsOfClass c, seen @ [c])
    in go (roots, []) end

  (* ---------- the object datatypes ---------- *)
  fun isDatatype (c : string) = (case defOf c of SOME (DAttr _) => true | SOME (DData _) => true | SOME (DTuple _) => true | _ => false)
  fun isAbbrev (c : string) = (case defOf c of SOME (DMap _) => true | SOME (DSet _) => true | SOME (DVec _) => true | SOME (DAlias _) => true | _ => false)
  fun directDeps (c : string) : string list =    (* datatype classes reachable through the abbreviations *)
    let fun go ([], seen, acc) = acc
          | go (x :: rest, seen, acc) =
              if mem (x, seen) then go (rest, seen, acc)
              else if isDatatype x orelse isPhrase x then go (rest, x :: seen, addU (x, acc))
              else go (rest @ refsOfClass x, x :: seen, acc)
    in go (refsOfClass c, [], []) end
  fun reach (c : string) : string list =
    let fun go ([], seen) = seen
          | go (x :: rest, seen) = if mem (x, seen) then go (rest, seen) else go (rest @ directDeps x, seen @ [x])
    in go (directDeps c, []) end
  fun datatypeBlocks (classes : string list) : string list list =
    let val ds = List.filter (fn c => isDatatype c orelse isPhrase c) classes
        fun block c = List.filter (fn d => d = c orelse (mem (d, reach c) andalso mem (c, reach d))) ds
        val blocks = List.foldl (fn (c, acc) => if List.exists (fn b => mem (c, b)) acc then acc else acc @ [block c]) [] ds
        fun external b = List.filter (fn d => not (mem (d, b))) (List.concat (List.map directDeps b))
        fun order ([], done) = done
          | order (pending, done) =
              (case List.find (fn b => List.all (fn d => List.exists (fn x => mem (d, x)) done) (external b)) pending of
                 SOME b => order (List.filter (fn b' => b' <> b) pending, done @ [b])
               | NONE => done @ pending)
    in order (blocks, []) end
  fun datadefOf (c0 : string) : datadef =
    (* the class name copied (c0 ^ ""): with the argument's own string in the result, MLKit's region inference fails
       to instantiate datadefOf under a DTypes ("cannot subtract effects"), as it did on basis.sml's walks (M7) *)
    let val c = c0 ^ "" in
    if isPhrase c then
      {name = tyNameOf c, tyvars = [], comment = "",
       ctors = List.map (fn pr => (ctorOfProd pr, List.map tyFull (argClasses (#syms pr)))) (List.filter (fn pr => #cls pr = c) (!P.prods)) @
               (if c = "ty" then [("Ty_wildcard", [])] else [])}
    else
      let val line = (case entryOf c of SOME e => #line e | NONE => c) in
      case defOf c of
        SOME (DAttr attrs) => {name = tyNameOf c, tyvars = [], comment = line, ctors = [(ctorOfClass c, TName "atom" :: List.map (tyFull o #2) attrs)]}
      | SOME (DData alts) => {name = tyNameOf c, tyvars = [], comment = line, ctors = List.map (fn (h, args) => (ctorOfAlt (c, h), List.map tyFull args)) alts}
      | SOME (DTuple hs) => {name = tyNameOf c, tyvars = [], comment = line, ctors = [(ctorOfClass c, List.map tyFull hs)]}
      | _ => fail ("prover: not a datatype: " ^ c)
      end
    end
  fun datadefsOf (cs : string list) : datadef list =
    case cs of [] => [] | c :: rest => datadefOf c :: datadefsOf rest
  fun attrDefs (c0 : string) : decl list =
    let val c = c0 ^ "" in       (* copied, as in datadefOf *)
    case defOf c of
      SOME (DAttr attrs) =>
        let val vars = "s" :: List.tabulate (List.length attrs, fn i => "a" ^ Int.toString i)
            val q = PC (ctorOfClass c, List.map PV vars)
            val tn = tyNameOf c
        in DDef (DRecs [{name = tn ^ "_stamp", params = [("x", TName tn)], main = 0, res = TName "atom", eqs = [(q, V "s")], aux = false}]) ::
           List.map (fn ((a, h), i) => DDef (DRecs [{name = tn ^ "_" ^ a, params = [("x", TName tn)], main = 0, res = tyFull h, eqs = [(q, V ("a" ^ Int.toString i))], aux = false}]))
                    (ListPair.zip (attrs, List.tabulate (List.length attrs, fn i => i)))
        end
    | _ => []
    end
  fun attrDefsOf (cs : string list) : decl list =
    case cs of [] => [] | c :: rest => attrDefs c @ attrDefsOf rest

  (* ---------- the operations ---------- *)
  (* the operations of 4.2-4.9, 5.1-5.6, 6.3-6.7 and 7.2 in the form of pir.sml, one per name the translation above
     emits: transcribed from the define bodies of the spec files (the clauses defines.sml runs, and the ones kept as
     text), over the generated constructors.  The sorts: a computable boolean lifts with `= true` in Rocq and Lean, a
     proposition stays one. *)
  val str = TName "string" val nat = TName "nat" val bool = TName "bool"
  fun tn c = TName (tyNameOf c)
  fun lst t = TList t fun opt t = TOpt t fun pr ts = TProd ts
  val tyname = tn "TyName" val semtype = tn "Type" val typescheme = tn "TypeScheme" val typefcn = tn "TypeFcn" val idstatus = tn "IdStatus"
  val env = tn "Env" val context = tn "Context" val basis = tn "Basis" val valenv = tn "ValEnv" val tyenv = tn "TyEnv" val strenv = tn "StrEnv"
  val tystr = tn "TyStr" val tynameset = tn "TyNameSet" val tyvarset = tn "TyVarSet" val rowtype = tn "RowType" val sigenv = tn "SigEnv" val funenv = tn "FunEnv"
  val sigobj = tn "Sig" val funsigT = tn "FunSig" val realisation = tn "Realisation"
  val dval = tn "Val" val exval = tn "ExVal" val pack = tn "Pack" val recval = tn "Record" val mem' = tn "Mem" val state = tn "State" val exnameset = tn "ExNameSet"
  val denv = tn "DEnv" val dvalenv = tn "DValEnv" val dtyenv = tn "DTyEnv" val dstrenv = tn "DStrEnv" val dbasis = tn "DBasis" val dsigenv = tn "DSigEnv" val dfunenv = tn "DFunEnv"
  val intf = tn "Int" val strint = tn "StrInt" val tyint = tn "TyInt" val valint = tn "ValInt" val intbasis = tn "IntBasis" val progbasis = tn "ProgBasis"
  val basval = tn "BasVal" val sval = tn "SVal"
  val longvid = pr [lst str, str]
  fun fn' (name, ps, res, body) = DDef (DFun {name = name, params = ps, res = res, body = body})
  fun rec' (name, ps, main, res, eqs) = {name = name, params = ps, main = main, res = res, eqs = eqs, aux = false}
  fun aux' (name, ps, main, res, eqs) = {name = name, params = ps, main = main, res = res, eqs = eqs, aux = true}
  fun recs fs = DDef (DRecs fs)
  fun param (name, args, res) = DDef (DParam (name, args, res))
  fun cm ls = DComment ls
  fun app f args = A (f, args)
  fun v x = V x
  fun k c args = K (c, args)
  val nil' = L []
  fun envP (se, te, ve) = PC ("Env", [PV se, PV te, PV ve])
  fun ctxP (t, u, e) = PC ("Context", [PV t, PV u, PV e])
  fun basisP (t, f, g, e) = PC ("Basis", [PV t, PV f, PV g, PV e])
  fun caseOpt (e, somePat, someBody, noneBody) = Case (e, [(PSome somePat, someBody), (PNone, noneBody)])

  (* the type names of the initial basis, with the engine's stamps (the derivation nodes of the replay name them so) *)
  val basisTyNames = [("int", B.tInt), ("bool", B.tBool), ("string", B.tString), ("char", B.tChar), ("word", B.tWord), ("real", B.tReal), ("exn", B.tExn), ("unit", B.tUnit), ("list", B.tList), ("ref", B.tRef)]
  fun tynameTerm (t : term) : exp = (case t of Atom ("t", i) => let val (_, ar, eq) = tyNameInfo i in k "TyName" [N i, N ar, B eq] end | _ => fail "prover: a type name")
  fun atomOf (t : term) : int = (case t of Atom (_, i) => i | _ => 0)

  (* the sorts of the operations: the booleans and the propositions; everything else is data *)
  val boolOps = ["same_tyname", "tyvar_admits_eq", "admits_eq_Type", "admits_eq_Row", "admits_eq_Types", "admits_eq_TypeFcn", "wellformed_TyStr", "wellformed_TyEnv", "wellformed_Env", "wellformed_StrEnv",
                 "respects_entry", "respects_TyStr", "respects_TyEnv", "maximises_TyEnv", "nonexpansive_exp", "nonexpansive_atexp", "nonexpansive_exprow", "conexp", "conexp_atexp",
                 "pat_binds", "atpat_binds", "patrow_binds", "val_is_con_app", "val_is_exn_app", "is_pack", "tyname_equality", "existsList", "is_tyname_fcn", "str_lt", "lab_lt",
                 "every_true", "is_fail", "is_val", "memb", "tyvars_in"]   (* subsetSet, memSet, notin: the prelude's (Props in Rocq and Lean) *)
  val propOps = ["generalises", "scheme_generalises", "enriches", "enriches_StrEnv", "enriches_entry", "enriches_TyStr", "cutdown_DEnv", "cutdown_DStrEnv", "sig_instance", "funsig_instance", "sig_match", "funsig_match"]

  fun operations () : decl list =
    let
      val tynameDefs =
        List.map (fn (n, t) => fn' ("tyname_" ^ n, [], tyname, tynameTerm t)) basisTyNames
      val scon = pr [str, str]
    in
      [cm ["---- the builtins of the define sections this export leaves uninterpreted (D8), as parameters: ----",
           "  val(scon)       the value a special constant denotes (6.2)",
           "  APPLY(b, v)     the meaning of a basic value (6.4), a value or a packet",
           "  Abs(TE, E)      4.9: the abstraction of a datatype's type structures",
           "  phi(E), phi(Sigma)   5.2: a realisation applied, with the bound names renamed apart",
           "  scoped, reduced (4.6, 6.1) are forms of the front end and occur in no rule."],
       param ("val_of_scon", [scon], dval),
       param ("APPLY", [basval, dval], TOut dval),
       param ("Abs_Env", [tyenv, env], env),
       param ("realise_Env", [realisation, env], env),
       param ("realise_Sig", [realisation, sigobj], sigobj),
       cm ["---- the type names of the initial basis (Appendix C), the stamps those of the engine; type(scon) by 4.1 ----"]] @
      tynameDefs @
      [fn' ("type_exn", [], semtype, k "Type_con" [nil', app "tyname_exn" []]),
       fn' ("type_of_scon", [("sc", scon)], semtype,
            Let ("kind", app "fst" [v "sc"],
              k "Type_con" [nil', If (Eq (v "kind", S "int"), app "tyname_int" [],
                                   If (Eq (v "kind", S "word"), app "tyname_word" [],
                                   If (Eq (v "kind", S "real"), app "tyname_real" [],
                                   If (Or (Eq (v "kind", S "string"), Eq (v "kind", S "wstring")), app "tyname_string" [],
                                   If (Or (Eq (v "kind", S "char"), Eq (v "kind", S "wchar")), app "tyname_char" [], app "tyname_int" [])))))])),
       fn' ("exname_Match", [], TName "atom", N (atomOf B.enMatch)),
       fn' ("exname_Bind", [], TName "atom", N (atomOf B.enBind)),
       cm ["---- sets of type names and maps keyed by them, sorted by stamp (the prelude's variants over strings and numbers); the outcomes ----"],
       fn' ("same_tyname", [("t", tyname), ("t'", tyname)], bool, Eq (app "tyname_stamp" [v "t"], app "tyname_stamp" [v "t'"])),

       recs [rec' ("insertSetT", [("x", tyname), ("s", lst tyname)], 1, lst tyname,
                   [(PNil, L [v "x"]), (PCons (PV "y", PV "s'"), If (app "same_tyname" [v "x", v "y"], Cons (v "y", v "s'"), If (app "ltNat" [app "tyname_stamp" [v "x"], app "tyname_stamp" [v "y"]], Cons (v "x", Cons (v "y", v "s'")), Cons (v "y", app "insertSetT" [v "x", v "s'"]))))])],
       recs [rec' ("unionSetT", [("s", lst tyname), ("t", lst tyname)], 0, lst tyname, [(PNil, v "t"), (PCons (PV "x", PV "s'"), app "unionSetT" [v "s'", app "insertSetT" [v "x", v "t"]])])],
       recs [rec' ("insertMapT", [("x", tyname), ("y", typefcn), ("m", lst (pr [tyname, typefcn]))], 2, lst (pr [tyname, typefcn]),
                   [(PNil, L [T [v "x", v "y"]]),
                    (PCons (PT [PV "k'", PV "v'"], PV "m'"), If (app "same_tyname" [v "x", v "k'"], Cons (T [v "x", v "y"], v "m'"), If (app "ltNat" [app "tyname_stamp" [v "x"], app "tyname_stamp" [v "k'"]], Cons (T [v "x", v "y"], Cons (T [v "k'", v "v'"], v "m'")), Cons (T [v "k'", v "v'"], app "insertMapT" [v "x", v "y", v "m'"]))))])],
       recs [rec' ("plusMapT", [("f", lst (pr [tyname, typefcn])), ("g", lst (pr [tyname, typefcn]))], 1, lst (pr [tyname, typefcn]), [(PNil, v "f"), (PCons (PT [PV "x", PV "y"], PV "g'"), app "plusMapT" [app "insertMapT" [v "x", v "y", v "f"], v "g'"])])],
       recs [rec' ("is_pack", [("oc", TOut (TVar "a"))], 0, bool, [(PC ("Out_pack", [PV "p"]), B true), (PW, B false)])],
       recs [rec' ("plusMapOut", [("VE", dvalenv), ("oc", TOut dvalenv)], 1, TOut dvalenv, [(PC ("Out_val", [PV "VE'"]), K ("Out_val", [app "plusMap" [v "VE", v "VE'"]])), (PW, v "oc")])],
       cm ["---- 4.3 projection, injection and modification; the lookups of 4.3, 5.1, 6.3 and 7.2 ----"],
       recs [rec' ("T_of_Context", [("x", context)], 0, tynameset, [(ctxP ("T_", "U", "E"), v "T_")])],
       recs [rec' ("U_of_Context", [("x", context)], 0, tyvarset, [(ctxP ("T_", "U", "E"), v "U")])],
       recs [rec' ("E_of_Context", [("x", context)], 0, env, [(ctxP ("T_", "U", "E"), v "E")])],
       recs [rec' ("SE_of_Env", [("x", env)], 0, strenv, [(envP ("SE", "TE", "VE"), v "SE")])],
       recs [rec' ("TE_of_Env", [("x", env)], 0, tyenv, [(envP ("SE", "TE", "VE"), v "TE")])],
       recs [rec' ("VE_of_Env", [("x", env)], 0, valenv, [(envP ("SE", "TE", "VE"), v "VE")])],
       recs [rec' ("T_of_Basis", [("x", basis)], 0, tynameset, [(basisP ("T_", "F_", "G", "E"), v "T_")])],
       recs [rec' ("F_of_Basis", [("x", basis)], 0, funenv, [(basisP ("T_", "F_", "G", "E"), v "F_")])],
       recs [rec' ("G_of_Basis", [("x", basis)], 0, sigenv, [(basisP ("T_", "F_", "G", "E"), v "G")])],
       recs [rec' ("E_of_Basis", [("x", basis)], 0, env, [(basisP ("T_", "F_", "G", "E"), v "E")])],
       fn' ("C_of_Basis", [("B", basis)], context, k "Context" [app "T_of_Basis" [v "B"], nil', app "E_of_Basis" [v "B"]]),
       fn' ("scheme_of_Type", [("tau", semtype)], typescheme, k "TypeScheme_forall" [nil', v "tau"]),
       (* E(strid1.....stridk.vid) = (VE of (SE of ... (SE of E)(strid1) ...)(stridk))(vid); C(x) = (E of C)(x) *)
       recs [rec' ("lookup_strpath", [("E", env), ("path", lst str)], 1, opt env,
                   [(PNil, SomeE (v "E")),
                    (PCons (PV "strid", PV "path'"), caseOpt (app "lookupMap" [app "SE_of_Env" [v "E"], v "strid"], PV "E'", app "lookup_strpath" [v "E'", v "path'"], NoneE))])],
       fn' ("lookup_LongVId_Env", [("E", env), ("lv", longvid)], opt (pr [typescheme, idstatus]),
            caseOpt (app "lookup_strpath" [v "E", app "fst" [v "lv"]], PV "E'", app "lookupMap" [app "VE_of_Env" [v "E'"], app "snd" [v "lv"]], NoneE)),
       fn' ("lookup_LongTyCon_Env", [("E", env), ("lt", longvid)], opt tystr,
            caseOpt (app "lookup_strpath" [v "E", app "fst" [v "lt"]], PV "E'", app "lookupMap" [app "TE_of_Env" [v "E'"], app "snd" [v "lt"]], NoneE)),
       fn' ("lookup_LongStrId_Env", [("E", env), ("ls", longvid)], opt env,
            caseOpt (app "lookup_strpath" [v "E", app "fst" [v "ls"]], PV "E'", app "lookupMap" [app "SE_of_Env" [v "E'"], app "snd" [v "ls"]], NoneE)),
       fn' ("lookup_VId_Env", [("E", env), ("vid", str)], opt (pr [typescheme, idstatus]), app "lookupMap" [app "VE_of_Env" [v "E"], v "vid"]),
       fn' ("lookup_TyCon_Env", [("E", env), ("tycon", str)], opt tystr, app "lookupMap" [app "TE_of_Env" [v "E"], v "tycon"]),
       fn' ("lookup_LongVId_Context", [("C_", context), ("lv", longvid)], opt (pr [typescheme, idstatus]), app "lookup_LongVId_Env" [app "E_of_Context" [v "C_"], v "lv"]),
       fn' ("lookup_VId_Context", [("C_", context), ("vid", str)], opt (pr [typescheme, idstatus]), app "lookup_VId_Env" [app "E_of_Context" [v "C_"], v "vid"]),
       fn' ("lookup_LongTyCon_Context", [("C_", context), ("lt", longvid)], opt tystr, app "lookup_LongTyCon_Env" [app "E_of_Context" [v "C_"], v "lt"]),
       fn' ("lookup_TyCon_Context", [("C_", context), ("tycon", str)], opt tystr, app "lookup_TyCon_Env" [app "E_of_Context" [v "C_"], v "tycon"]),
       fn' ("lookup_LongStrId_Context", [("C_", context), ("ls", longvid)], opt env, app "lookup_LongStrId_Env" [app "E_of_Context" [v "C_"], v "ls"]),
       fn' ("lookup_LongStrId_Basis", [("B", basis), ("ls", longvid)], opt env, app "lookup_LongStrId_Env" [app "E_of_Basis" [v "B"], v "ls"]),
       fn' ("lookup_LongTyCon_Basis", [("B", basis), ("lt", longvid)], opt tystr, app "lookup_LongTyCon_Env" [app "E_of_Basis" [v "B"], v "lt"]),
       fn' ("lookup_SigId_Basis", [("B", basis), ("sigid", str)], opt sigobj, app "lookupMap" [app "G_of_Basis" [v "B"], v "sigid"]),
       fn' ("lookup_FunId_Basis", [("B", basis), ("funid", str)], opt funsigT, app "lookupMap" [app "F_of_Basis" [v "B"], v "funid"]),
       recs [rec' ("lookup_LongStrId_Context_list", [("C_", context), ("ls", lst longvid)], 1, opt (lst env),
                   [(PNil, SomeE nil'),
                    (PCons (PV "x", PV "xs"), caseOpt (app "lookup_LongStrId_Context" [v "C_", v "x"], PV "E",
                                                       caseOpt (app "lookup_LongStrId_Context_list" [v "C_", v "xs"], PV "Es", SomeE (Cons (v "E", v "Es")), NoneE), NoneE))])],
       recs [rec' ("lookup_LongTyCon_Env_list", [("E", env), ("ls", lst longvid)], 1, opt (lst tystr),
                   [(PNil, SomeE nil'),
                    (PCons (PV "x", PV "xs"), caseOpt (app "lookup_LongTyCon_Env" [v "E", v "x"], PV "ts",
                                                       caseOpt (app "lookup_LongTyCon_Env_list" [v "E", v "xs"], PV "tss", SomeE (Cons (v "ts", v "tss")), NoneE), NoneE))])],
       cm ["---- 4.2 tyvars A, tynames A: the type variables and type names free in A (forall, Lambda and (T) bind); the",
           "     accumulator walks as the engine does (the order of a closure's prefix, 4.8), the sets are sorted ----"],
       (* the occurrences of type variables and type names in a type, left to right; the engine's tyvars (the prefix
          of a closure, 4.8) is the reverse of the first occurrences; the sets are sorted *)
       recs [rec' ("tyvars_occ", [("tau", semtype)], 0, lst str,
                   [(PC ("Type_tyvar", [PV "a"]), L [v "a"]),
                    (PC ("Type_rec", [PV "row"]), app "tyvars_occ_Row" [v "row"]),
                    (PC ("Type_arrow", [PV "tau1", PV "tau2"]), app "append" [app "tyvars_occ" [v "tau1"], app "tyvars_occ" [v "tau2"]]),
                    (PC ("Type_con", [PV "taus", PV "t"]), app "tyvars_occ_Types" [v "taus"])]),
             aux' ("tyvars_occ_Row", [("row", lst (pr [str, semtype]))], 0, lst str,
                   [(PNil, nil'), (PCons (PT [PV "lab", PV "tau"], PV "row'"), app "append" [app "tyvars_occ" [v "tau"], app "tyvars_occ_Row" [v "row'"]])]),
             aux' ("tyvars_occ_Types", [("taus", lst semtype)], 0, lst str,
                   [(PNil, nil'), (PCons (PV "tau", PV "taus'"), app "append" [app "tyvars_occ" [v "tau"], app "tyvars_occ_Types" [v "taus'"]])])],
       recs [rec' ("nub_acc", [("seen", lst str), ("xs", lst str)], 1, lst str,
                   [(PNil, nil'), (PCons (PV "x", PV "xs'"), If (app "memb" [v "x", v "seen"], app "nub_acc" [v "seen", v "xs'"], Cons (v "x", app "nub_acc" [Cons (v "x", v "seen"), v "xs'"])))])],
       fn' ("tyvars_Type_raw", [("tau", semtype)], lst str, app "rev" [app "nub_acc" [nil', app "tyvars_occ" [v "tau"]]]),
       fn' ("tyvars_Type", [("tau", semtype)], tyvarset, app "setOfList" [app "tyvars_occ" [v "tau"]]),
       recs [rec' ("tynames_occ", [("tau", semtype)], 0, lst tyname,
                   [(PC ("Type_tyvar", [PV "a"]), nil'),
                    (PC ("Type_rec", [PV "row"]), app "tynames_occ_Row" [v "row"]),
                    (PC ("Type_arrow", [PV "tau1", PV "tau2"]), app "append" [app "tynames_occ" [v "tau1"], app "tynames_occ" [v "tau2"]]),
                    (PC ("Type_con", [PV "taus", PV "t"]), Cons (v "t", app "tynames_occ_Types" [v "taus"]))]),
             aux' ("tynames_occ_Row", [("row", lst (pr [str, semtype]))], 0, lst tyname,
                   [(PNil, nil'), (PCons (PT [PV "lab", PV "tau"], PV "row'"), app "append" [app "tynames_occ" [v "tau"], app "tynames_occ_Row" [v "row'"]])]),
             aux' ("tynames_occ_Types", [("taus", lst semtype)], 0, lst tyname,
                   [(PNil, nil'), (PCons (PV "tau", PV "taus'"), app "append" [app "tynames_occ" [v "tau"], app "tynames_occ_Types" [v "taus'"]])])],
       recs [rec' ("setOfListT", [("xs", lst tyname)], 0, lst tyname, [(PNil, nil'), (PCons (PV "x", PV "xs'"), app "insertSetT" [v "x", app "setOfListT" [v "xs'"]])])],
       fn' ("tynames_Type", [("tau", semtype)], tynameset, app "setOfListT" [app "tynames_occ" [v "tau"]]),
       recs [rec' ("tyvars_TypeScheme", [("x", typescheme)], 0, tyvarset, [(PC ("TypeScheme_forall", [PV "alphas", PV "tau"]), app "diffSet" [app "tyvars_Type" [v "tau"], v "alphas"])])],
       recs [rec' ("tynames_TypeScheme", [("x", typescheme)], 0, tynameset, [(PC ("TypeScheme_forall", [PV "alphas", PV "tau"]), app "tynames_Type" [v "tau"])])],
       recs [rec' ("tyvars_TypeFcn", [("x", typefcn)], 0, tyvarset, [(PC ("TypeFcn_Lambda", [PV "alphas", PV "tau"]), app "diffSet" [app "tyvars_Type" [v "tau"], v "alphas"])])],
       recs [rec' ("tynames_TypeFcn", [("x", typefcn)], 0, tynameset, [(PC ("TypeFcn_Lambda", [PV "alphas", PV "tau"]), app "tynames_Type" [v "tau"])])],
       recs [rec' ("tyvars_ValEnv", [("VE", valenv)], 0, tyvarset, [(PNil, nil'), (PCons (PT [PV "vid", PT [PV "sigma", PV "is_"]], PV "rest"), app "unionSet" [app "tyvars_TypeScheme" [v "sigma"], app "tyvars_ValEnv" [v "rest"]])])],
       recs [rec' ("tynames_ValEnv", [("VE", valenv)], 0, tynameset, [(PNil, nil'), (PCons (PT [PV "vid", PT [PV "sigma", PV "is_"]], PV "rest"), app "unionSetT" [app "tynames_TypeScheme" [v "sigma"], app "tynames_ValEnv" [v "rest"]])])],
       recs [rec' ("tyvars_TyEnv", [("TE", tyenv)], 0, tyvarset, [(PNil, nil'), (PCons (PT [PV "tycon", PT [PV "theta", PV "VE"]], PV "rest"), app "unionSet" [app "unionSet" [app "tyvars_TypeFcn" [v "theta"], app "tyvars_ValEnv" [v "VE"]], app "tyvars_TyEnv" [v "rest"]])])],
       recs [rec' ("tynames_TyEnv", [("TE", tyenv)], 0, tynameset, [(PNil, nil'), (PCons (PT [PV "tycon", PT [PV "theta", PV "VE"]], PV "rest"), app "unionSetT" [app "unionSetT" [app "tynames_TypeFcn" [v "theta"], app "tynames_ValEnv" [v "VE"]], app "tynames_TyEnv" [v "rest"]])])],
       recs [rec' ("tyvars_Env", [("E", env)], 0, tyvarset, [(envP ("SE", "TE", "VE"), app "unionSet" [app "tyvars_StrEnv" [v "SE"], app "unionSet" [app "tyvars_TyEnv" [v "TE"], app "tyvars_ValEnv" [v "VE"]]])]),
             aux' ("tyvars_StrEnv", [("SE", strenv)], 0, tyvarset, [(PNil, nil'), (PCons (PT [PV "strid", PV "E"], PV "rest"), app "unionSet" [app "tyvars_Env" [v "E"], app "tyvars_StrEnv" [v "rest"]])])],
       recs [rec' ("tynames_Env", [("E", env)], 0, tynameset, [(envP ("SE", "TE", "VE"), app "unionSetT" [app "tynames_StrEnv" [v "SE"], app "unionSetT" [app "tynames_TyEnv" [v "TE"], app "tynames_ValEnv" [v "VE"]]])]),
             aux' ("tynames_StrEnv", [("SE", strenv)], 0, tynameset, [(PNil, nil'), (PCons (PT [PV "strid", PV "E"], PV "rest"), app "unionSetT" [app "tynames_Env" [v "E"], app "tynames_StrEnv" [v "rest"]])])],
       recs [rec' ("tyvars_Context", [("C_", context)], 0, tyvarset, [(ctxP ("T_", "U", "E"), app "unionSet" [v "U", app "tyvars_Env" [v "E"]])])],
       recs [rec' ("tynames_Context", [("C_", context)], 0, tynameset, [(ctxP ("T_", "U", "E"), app "unionSetT" [v "T_", app "tynames_Env" [v "E"]])])],
       fn' ("tyvars_tyvarseq", [("tyvarseq", lst str)], tyvarset, app "setOfList" [v "tyvarseq"]),
       recs [rec' ("tynames_Sig", [("x", sigobj)], 0, tynameset, [(PC ("Sig", [PV "T_", PV "E"]), app "diffSet" [app "tynames_Env" [v "E"], v "T_"])])],
       recs [rec' ("tynames_FunSig", [("x", funsigT)], 0, tynameset, [(PC ("FunSig", [PV "T_", PV "E", PV "Sigma"]), app "diffSet" [app "unionSetT" [app "tynames_Env" [v "E"], app "tynames_Sig" [v "Sigma"]], v "T_"])])],
       recs [rec' ("tynames_SigEnv", [("G", sigenv)], 0, tynameset, [(PNil, nil'), (PCons (PT [PV "sigid", PV "Sigma"], PV "rest"), app "unionSetT" [app "tynames_Sig" [v "Sigma"], app "tynames_SigEnv" [v "rest"]])])],
       recs [rec' ("tynames_FunEnv", [("F_", funenv)], 0, tynameset, [(PNil, nil'), (PCons (PT [PV "funid", PV "Phi"], PV "rest"), app "unionSetT" [app "tynames_FunSig" [v "Phi"], app "tynames_FunEnv" [v "rest"]])])],
       recs [rec' ("tynames_Basis", [("B", basis)], 0, tynameset, [(basisP ("T_", "F_", "G", "E"), app "unionSetT" [app "tynames_FunEnv" [v "F_"], app "unionSetT" [app "tynames_SigEnv" [v "G"], app "tynames_Env" [v "E"]]])])],
       recs [rec' ("tyvars_Sig", [("x", sigobj)], 0, tyvarset, [(PC ("Sig", [PV "T_", PV "E"]), app "tyvars_Env" [v "E"])])],
       recs [rec' ("tyvars_FunSig", [("x", funsigT)], 0, tyvarset, [(PC ("FunSig", [PV "T_", PV "E", PV "Sigma"]), app "unionSet" [app "tyvars_Env" [v "E"], app "tyvars_Sig" [v "Sigma"]])])],
       recs [rec' ("tyvars_SigEnv", [("G", sigenv)], 0, tyvarset, [(PNil, nil'), (PCons (PT [PV "sigid", PV "Sigma"], PV "rest"), app "unionSet" [app "tyvars_Sig" [v "Sigma"], app "tyvars_SigEnv" [v "rest"]])])],
       recs [rec' ("tyvars_FunEnv", [("F_", funenv)], 0, tyvarset, [(PNil, nil'), (PCons (PT [PV "funid", PV "Phi"], PV "rest"), app "unionSet" [app "tyvars_FunSig" [v "Phi"], app "tyvars_FunEnv" [v "rest"]])])],
       recs [rec' ("tyvars_Basis", [("B", basis)], 0, tyvarset, [(basisP ("T_", "F_", "G", "E"), app "unionSet" [app "tyvars_FunEnv" [v "F_"], app "unionSet" [app "tyvars_SigEnv" [v "G"], app "tyvars_Env" [v "E"]]])])],
       fn' ("Dom_Env", [("E", env)], lst (pr [str, str]),
            app "append" [app "mapList" [Lam ([PV "x"], T [S "s", v "x"]), app "Dom" [app "SE_of_Env" [v "E"]]],
                          app "append" [app "mapList" [Lam ([PV "x"], T [S "t", v "x"]), app "Dom" [app "TE_of_Env" [v "E"]]],
                                        app "mapList" [Lam ([PV "x"], T [S "v", v "x"]), app "Dom" [app "VE_of_Env" [v "E"]]]]]),
       (* E + E', E + VE, C + U, C + VE, C (+) TE, C (+) E, C (+) (VE, TE); B + E, B + G, B + F, B + T, B + B'; B (+) E, G, F, SE, B' *)
       recs [rec' ("plus_Env_Env", [("E", env), ("E'", env)], 0, env,
                   [(envP ("SE", "TE", "VE"), Case (v "E'", [(envP ("SE'", "TE'", "VE'"), k "Env" [app "plusMap" [v "SE", v "SE'"], app "plusMap" [v "TE", v "TE'"], app "plusMap" [v "VE", v "VE'"]])]))])],
       recs [rec' ("plus_Env_list", [("Es", lst env)], 0, env, [(PNil, k "Env" [nil', nil', nil']), (PCons (PV "E", PV "Es'"), app "plus_Env_acc" [v "E", v "Es'"])]),
             aux' ("plus_Env_acc", [("E", env), ("Es", lst env)], 1, env, [(PNil, v "E"), (PCons (PV "E'", PV "Es'"), app "plus_Env_acc" [app "plus_Env_Env" [v "E", v "E'"], v "Es'"])])],
       fn' ("plus_Env_ValEnv", [("E", env), ("VE", valenv)], env, app "plus_Env_Env" [v "E", k "Env" [nil', nil', v "VE"]]),
       fn' ("plus_Env_StrEnv", [("E", env), ("SE", strenv)], env, app "plus_Env_Env" [v "E", k "Env" [v "SE", nil', nil']]),
       recs [rec' ("plus_Context_ValEnv", [("C_", context), ("VE", valenv)], 0, context, [(ctxP ("T_", "U", "E"), k "Context" [v "T_", v "U", app "plus_Env_ValEnv" [v "E", v "VE"]])])],
       recs [rec' ("plus_Context_TyVarSet", [("C_", context), ("U'", tyvarset)], 0, context, [(ctxP ("T_", "U", "E"), k "Context" [v "T_", app "unionSet" [v "U", v "U'"], v "E"])])],
       recs [rec' ("oplus_Context_Env", [("C_", context), ("E'", env)], 0, context, [(ctxP ("T_", "U", "E"), k "Context" [app "unionSetT" [v "T_", app "tynames_Env" [v "E'"]], v "U", app "plus_Env_Env" [v "E", v "E'"]])])],
       fn' ("oplus_Context_TyEnv", [("C_", context), ("TE", tyenv)], context, app "oplus_Context_Env" [v "C_", k "Env" [nil', v "TE", nil']]),
       fn' ("oplus_Context_ValEnvTyEnv", [("C_", context), ("VETE", pr [valenv, tyenv])], context, app "oplus_Context_Env" [v "C_", k "Env" [nil', app "snd" [v "VETE"], app "fst" [v "VETE"]]]),
       recs [rec' ("plus_Basis_Env", [("B", basis), ("E'", env)], 0, basis, [(basisP ("T_", "F_", "G", "E"), k "Basis" [v "T_", v "F_", v "G", app "plus_Env_Env" [v "E", v "E'"]])])],
       fn' ("plus_Basis_StrEnv", [("B", basis), ("SE", strenv)], basis, app "plus_Basis_Env" [v "B", k "Env" [v "SE", nil', nil']]),
       recs [rec' ("plus_Basis_SigEnv", [("B", basis), ("G'", sigenv)], 0, basis, [(basisP ("T_", "F_", "G", "E"), k "Basis" [v "T_", v "F_", app "plusMap" [v "G", v "G'"], v "E"])])],
       recs [rec' ("plus_Basis_FunEnv", [("B", basis), ("F'", funenv)], 0, basis, [(basisP ("T_", "F_", "G", "E"), k "Basis" [v "T_", app "plusMap" [v "F_", v "F'"], v "G", v "E"])])],
       recs [rec' ("plus_Basis_TyNameSet", [("B", basis), ("T'", tynameset)], 0, basis, [(basisP ("T_", "F_", "G", "E"), k "Basis" [app "unionSetT" [v "T_", v "T'"], v "F_", v "G", v "E"])])],
       recs [rec' ("plus_Basis_Basis", [("B", basis), ("B'", basis)], 0, basis,
                   [(basisP ("T_", "F_", "G", "E"), Case (v "B'", [(basisP ("T'", "F'", "G'", "E'"), k "Basis" [app "unionSetT" [v "T_", v "T'"], app "plusMap" [v "F_", v "F'"], app "plusMap" [v "G", v "G'"], app "plus_Env_Env" [v "E", v "E'"]])]))])],
       fn' ("oplus_Basis_Env", [("B", basis), ("E", env)], basis, app "plus_Basis_Env" [app "plus_Basis_TyNameSet" [v "B", app "tynames_Env" [v "E"]], v "E"]),
       fn' ("oplus_Basis_StrEnv", [("B", basis), ("SE", strenv)], basis, app "oplus_Basis_Env" [v "B", k "Env" [v "SE", nil', nil']]),
       fn' ("oplus_Basis_SigEnv", [("B", basis), ("G", sigenv)], basis, app "plus_Basis_SigEnv" [app "plus_Basis_TyNameSet" [v "B", app "tynames_SigEnv" [v "G"]], v "G"]),
       fn' ("oplus_Basis_FunEnv", [("B", basis), ("F_", funenv)], basis, app "plus_Basis_FunEnv" [app "plus_Basis_TyNameSet" [v "B", app "tynames_FunEnv" [v "F_"]], v "F_"]),
       fn' ("oplus_Basis_Basis", [("B", basis), ("B'", basis)], basis, app "plus_Basis_Basis" [app "plus_Basis_TyNameSet" [v "B", app "tynames_Basis" [v "B'"]], v "B'"]),
       cm ["---- 4.4 equality types, type functions, substitution ----"],
       fn' ("tyvar_admits_eq", [("a", str)], bool, Eq (app "take2" [v "a"], S "''")),
       fn' ("eq_tyvar", [("a", str)], str, If (app "tyvar_admits_eq" [v "a"], v "a", app "strcat" [S "'", v "a"])),
       recs [rec' ("admits_eq_Type", [("tau", semtype)], 0, bool,
                   [(PC ("Type_tyvar", [PV "a"]), app "tyvar_admits_eq" [v "a"]),
                    (PC ("Type_rec", [PV "row"]), app "admits_eq_Row" [v "row"]),
                    (PC ("Type_arrow", [PV "tau1", PV "tau2"]), B false),
                    (PC ("Type_con", [PV "taus", PV "t"]), Or (app "same_tyname" [v "t", app "tyname_ref" []], And (app "tyname_equality" [v "t"], app "admits_eq_Types" [v "taus"])))]),
             aux' ("admits_eq_Row", [("row", lst (pr [str, semtype]))], 0, bool,
                   [(PNil, B true), (PCons (PT [PV "lab", PV "tau"], PV "row'"), And (app "admits_eq_Type" [v "tau"], app "admits_eq_Row" [v "row'"]))]),
             aux' ("admits_eq_Types", [("taus", lst semtype)], 0, bool,
                   [(PNil, B true), (PCons (PV "tau", PV "taus'"), And (app "admits_eq_Type" [v "tau"], app "admits_eq_Types" [v "taus'"]))])],
       recs [rec' ("subst_Type", [("sub", lst (pr [str, semtype])), ("tau", semtype)], 1, semtype,
                   [(PC ("Type_tyvar", [PV "a"]), caseOpt (app "lookupMap" [v "sub", v "a"], PV "tau'", v "tau'", k "Type_tyvar" [v "a"])),
                    (PC ("Type_rec", [PV "row"]), k "Type_rec" [app "subst_Row" [v "sub", v "row"]]),
                    (PC ("Type_arrow", [PV "tau1", PV "tau2"]), k "Type_arrow" [app "subst_Type" [v "sub", v "tau1"], app "subst_Type" [v "sub", v "tau2"]]),
                    (PC ("Type_con", [PV "taus", PV "t"]), k "Type_con" [app "subst_Types" [v "sub", v "taus"], v "t"])]),
             aux' ("subst_Row", [("sub", lst (pr [str, semtype])), ("row", lst (pr [str, semtype]))], 1, lst (pr [str, semtype]),
                   [(PNil, nil'), (PCons (PT [PV "lab", PV "tau"], PV "row'"), Cons (T [v "lab", app "subst_Type" [v "sub", v "tau"]], app "subst_Row" [v "sub", v "row'"]))]),
             aux' ("subst_Types", [("sub", lst (pr [str, semtype])), ("taus", lst semtype)], 1, lst semtype,
                   [(PNil, nil'), (PCons (PV "tau", PV "taus'"), Cons (app "subst_Type" [v "sub", v "tau"], app "subst_Types" [v "sub", v "taus'"]))])],
       (* the names ns given the equality attribute throughout a type (4.9's larger subsets), the other attributes unchanged *)
       fn' ("set_equality", [("ns", lst tyname), ("t", tyname)], tyname,
            Case (v "t", [(PC ("TyName", [PV "s", PV "ar", PV "e"]), k "TyName" [v "s", v "ar", If (app "existsList" [Lam ([PV "t'"], app "same_tyname" [v "t", v "t'"]), v "ns"], B true, v "e")])])),
       recs [rec' ("map_tynames_Type", [("ns", lst tyname), ("tau", semtype)], 1, semtype,
                   [(PC ("Type_tyvar", [PV "a"]), k "Type_tyvar" [v "a"]),
                    (PC ("Type_rec", [PV "row"]), k "Type_rec" [app "map_tynames_Row" [v "ns", v "row"]]),
                    (PC ("Type_arrow", [PV "tau1", PV "tau2"]), k "Type_arrow" [app "map_tynames_Type" [v "ns", v "tau1"], app "map_tynames_Type" [v "ns", v "tau2"]]),
                    (PC ("Type_con", [PV "taus", PV "t"]), k "Type_con" [app "map_tynames_Types" [v "ns", v "taus"], app "set_equality" [v "ns", v "t"]])]),
             aux' ("map_tynames_Row", [("ns", lst tyname), ("row", lst (pr [str, semtype]))], 1, lst (pr [str, semtype]),
                   [(PNil, nil'), (PCons (PT [PV "lab", PV "tau"], PV "row'"), Cons (T [v "lab", app "map_tynames_Type" [v "ns", v "tau"]], app "map_tynames_Row" [v "ns", v "row'"]))]),
             aux' ("map_tynames_Types", [("ns", lst tyname), ("taus", lst semtype)], 1, lst semtype,
                   [(PNil, nil'), (PCons (PV "tau", PV "taus'"), Cons (app "map_tynames_Type" [v "ns", v "tau"], app "map_tynames_Types" [v "ns", v "taus'"]))])],
       recs [rec' ("are_tyvars", [("taus", lst semtype), ("alphas", lst str)], 0, bool,
                   [(PNil, Eq (v "alphas", nil')),
                    (PCons (PC ("Type_tyvar", [PV "a"]), PV "taus'"), Case (v "alphas", [(PCons (PV "b", PV "alphas'"), And (Eq (v "a", v "b"), app "are_tyvars" [v "taus'", v "alphas'"])), (PNil, B false)])),
                    (PW, B false)])],
       recs [rec' ("admits_eq_TypeFcn", [("x", typefcn)], 0, bool,
                   [(PC ("TypeFcn_Lambda", [PV "alphas", PV "tau"]), app "admits_eq_Type" [app "subst_Type" [app "zip" [v "alphas", app "mapList" [Lam ([PV "a"], k "Type_tyvar" [app "eq_tyvar" [v "a"]]), v "alphas"]], v "tau"]])])],
       fn' ("TypeFcn_of_TyName", [("t", tyname)], typefcn,
            Let ("alphas", app "fresh_tyvars" [app "tyname_arity" [v "t"]], k "TypeFcn_Lambda" [v "alphas", k "Type_con" [app "mapList" [Lam ([PV "a"], k "Type_tyvar" [v "a"]), v "alphas"], v "t"]])),
       recs [rec' ("tyname_of_TypeFcn", [("x", typefcn)], 0, opt tyname,
                   [(PC ("TypeFcn_Lambda", [PV "alphas", PV "tau"]),
                     Case (v "tau", [(PC ("Type_con", [PV "taus", PV "t"]), If (app "are_tyvars" [v "taus", v "alphas"], SomeE (v "t"), NoneE)), (PW, NoneE)]))])],
       recs [rec' ("arity_TypeFcn", [("x", typefcn)], 0, nat, [(PC ("TypeFcn_Lambda", [PV "alphas", PV "tau"]), app "length" [v "alphas"])])],
       recs [rec' ("apply_TypeFcn", [("x", typefcn), ("taus", lst semtype)], 0, semtype, [(PC ("TypeFcn_Lambda", [PV "alphas", PV "tau"]), app "subst_Type" [app "zip" [v "alphas", v "taus"], v "tau"])])],
       cm ["---- 4.5 sigma > tau': tau' = tau{tau^(k)/alpha^(k)} for some tau^(k), each admitting equality if its alpha does ----"],
       recs [rec' ("generalises", [("sigma", typescheme), ("tau'", semtype)], 0, bool,
                   [(PC ("TypeScheme_forall", [PV "alphas", PV "tau"]),
                     Ex ([("taus", lst semtype)], And (Eq (app "length" [v "taus"], app "length" [v "alphas"]),
                                                      And (Eq (v "tau'", app "subst_Type" [app "zip" [v "alphas", v "taus"], v "tau"]),
                                                           All (PT [PV "a", PV "u"], app "zip" [v "alphas", v "taus"], Imp (app "tyvar_admits_eq" [v "a"], app "admits_eq_Type" [v "u"]))))))])],
       recs [rec' ("scheme_generalises", [("sigma", typescheme), ("sigma'", typescheme)], 1, bool,
                   [(PC ("TypeScheme_forall", [PV "betas", PV "tau'"]), And (app "generalises" [v "sigma", v "tau'"], Eq (app "interSet" [v "betas", app "tyvars_TypeScheme" [v "sigma"]], nil')))])],
       cm ["---- 4.7 non-expansive expressions: nexp ::= scon | <op> longvid | { <nexprow> } | ( nexp ) | conexp nexp",
           "        | nexp : ty | fn match;  conexp ::= ( conexp <: ty> ) | <op> longvid, longvid <> ref, is of C(longvid) in {c, e} ----"],
       recs [rec' ("nonexpansive_exp", [("C_", context), ("e", tn "exp")], 1, bool,
                   [(PC ("Exp_atexp", [PV "a"]), app "nonexpansive_atexp" [v "C_", v "a"]),
                    (PC ("Exp_exp_atexp", [PV "e'", PV "a"]), And (app "conexp" [v "C_", v "e'"], app "nonexpansive_atexp" [v "C_", v "a"])),
                    (PC ("Exp_exp_colon_ty", [PV "e'", PV "ty"]), app "nonexpansive_exp" [v "C_", v "e'"]),
                    (PC ("Exp_fn_match", [PV "m"]), B true),
                    (PW, B false)]),
             rec' ("nonexpansive_atexp", [("C_", context), ("a", tn "atexp")], 1, bool,
                   [(PC ("Atexp_scon", [PV "sc"]), B true),
                    (PC ("Atexp_longvid", [PV "lv"]), B true),
                    (PC ("Atexp_lb_exprow_rb", [PNone]), B true),
                    (PC ("Atexp_lb_exprow_rb", [PSome (PV "r")]), app "nonexpansive_exprow" [v "C_", v "r"]),
                    (PC ("Atexp_lp_exp_rp", [PV "e"]), app "nonexpansive_exp" [v "C_", v "e"]),
                    (PW, B false)]),
             rec' ("nonexpansive_exprow", [("C_", context), ("r", tn "exprow")], 1, bool,
                   [(PC ("Exprow_lab_eq_exp_comma_exprow", [PV "lab", PV "e", PNone]), app "nonexpansive_exp" [v "C_", v "e"]),
                    (PC ("Exprow_lab_eq_exp_comma_exprow", [PV "lab", PV "e", PSome (PV "r'")]), And (app "nonexpansive_exp" [v "C_", v "e"], app "nonexpansive_exprow" [v "C_", v "r'"]))]),
             rec' ("conexp", [("C_", context), ("e", tn "exp")], 1, bool,
                   [(PC ("Exp_atexp", [PV "a"]), app "conexp_atexp" [v "C_", v "a"]),
                    (PC ("Exp_exp_colon_ty", [PV "e'", PV "ty"]), app "conexp" [v "C_", v "e'"]),
                    (PW, B false)]),
             rec' ("conexp_atexp", [("C_", context), ("a", tn "atexp")], 1, bool,
                   [(PC ("Atexp_longvid", [PV "lv"]),
                     And (Ne (v "lv", T [nil', S "ref"]), caseOpt (app "lookup_LongVId_Context" [v "C_", v "lv"], PT [PV "sigma", PV "is_"], Ne (v "is_", k "IdStatus_v" []), B false))),
                    (PC ("Atexp_lp_exp_rp", [PV "e"]), app "conexp" [v "C_", v "e"]),
                    (PW, B false)])],
       cm ["---- 4.8 closure: Clos_A tau, Clos VE, Clos_{C,valbind} VE; the variables a pattern binds (2.9) ----"],
       fn' ("clos_scheme", [("U", tyvarset), ("sigma", typescheme)], typescheme,
            Case (v "sigma", [(PC ("TypeScheme_forall", [PV "alphas", PV "tau"]), k "TypeScheme_forall" [app "filterList" [Lam ([PV "a"], Not (app "memb" [v "a", v "U"])), app "tyvars_Type_raw" [v "tau"]], v "tau"])])),
       fn' ("Clos_ValEnv", [("VE", valenv)], valenv, app "mapList" [Lam ([PT [PV "vid", PT [PV "sigma", PV "is_"]]], T [v "vid", T [app "clos_scheme" [nil', v "sigma"], v "is_"]]), v "VE"]),
       recs [rec' ("pat_binds", [("p", tn "pat")], 0, lst str,
                   [(PC ("Pat_atpat", [PV "a"]), app "atpat_binds" [v "a"]),
                    (PC ("Pat_longvid_atpat", [PV "lv", PV "a"]), app "atpat_binds" [v "a"]),
                    (PC ("Pat_pat_vid_pat", [PV "p1", PV "vid", PV "p2"]), app "append" [app "pat_binds" [v "p1"], app "pat_binds" [v "p2"]]),
                    (PC ("Pat_pat_colon_ty", [PV "p'", PV "ty"]), app "pat_binds" [v "p'"]),
                    (PC ("Pat_vid_colon_ty_as_pat", [PV "vid", PV "oty", PV "p'"]), Cons (v "vid", app "pat_binds" [v "p'"]))]),
             rec' ("atpat_binds", [("a", tn "atpat")], 0, lst str,
                   [(PC ("Atpat_longvid", [PV "lv"]), If (Eq (app "fst" [v "lv"], nil'), L [app "snd" [v "lv"]], nil')),
                    (PC ("Atpat_lb_patrow_rb", [PSome (PV "r")]), app "patrow_binds" [v "r"]),
                    (PC ("Atpat_lp_pat_rp", [PV "p"]), app "pat_binds" [v "p"]),
                    (PW, nil')]),
             rec' ("patrow_binds", [("r", tn "patrow")], 0, lst str,
                   [(PC ("Patrow_lab_eq_pat_comma_patrow", [PV "lab", PV "p", PNone]), app "pat_binds" [v "p"]),
                    (PC ("Patrow_lab_eq_pat_comma_patrow", [PV "lab", PV "p", PSome (PV "r'")]), app "append" [app "pat_binds" [v "p"], app "patrow_binds" [v "r'"]]),
                    (PW, nil')])],
       (* the expression binding vid in valbind: the first binding whose pattern binds vid as a variable in C *)
       recs [rec' ("binding_exp", [("C_", context), ("vb", tn "valbind"), ("vid", str)], 1, opt (tn "exp"),
                   [(PC ("Valbind_pat_eq_exp_and_valbind", [PV "p", PV "e", PV "rest"]),
                     If (app "memb" [v "vid", app "filterList" [Lam ([PV "x"], caseOpt (app "lookup_VId_Context" [v "C_", v "x"], PT [PV "sigma", PV "is_"], Eq (v "is_", k "IdStatus_v" []), B true)), app "pat_binds" [v "p"]]],
                         SomeE (v "e"),
                         Case (v "rest", [(PSome (PV "vb'"), app "binding_exp" [v "C_", v "vb'", v "vid"]), (PNone, NoneE)]))),
                    (PC ("Valbind_rec_valbind", [PV "vb'"]), app "binding_exp" [v "C_", v "vb'", v "vid"])])],
       fn' ("Clos_C_valbind", [("C_", context), ("vb", tn "valbind"), ("VE", valenv)], valenv,
            app "mapList" [Lam ([PT [PV "vid", PT [PV "sigma", PV "is_"]]],
                                T [v "vid", T [If (caseOpt (app "binding_exp" [v "C_", v "vb", v "vid"], PV "e", app "nonexpansive_exp" [v "C_", v "e"], B true),
                                                  app "clos_scheme" [app "tyvars_Context" [v "C_"], v "sigma"], v "sigma"), v "is_"]]), v "VE"]),
       cm ["---- 4.9 type structures: (t, VE) respects equality; TE maximises equality (over the finitely many larger subsets);",
           "     (theta, VE) well-formed ----"],
       fn' ("respects_entry", [("t", tyname), ("sigma", typescheme)], bool,
            Case (v "sigma", [(PC ("TypeScheme_forall", [PV "alphas", PV "body"]),
                               Case (v "body", [(PC ("Type_arrow", [PV "tau", PC ("Type_con", [PV "taus", PV "t'"])]),
                                                 If (And (app "same_tyname" [v "t", v "t'"], app "are_tyvars" [v "taus", v "alphas"]),
                                                     app "admits_eq_TypeFcn" [k "TypeFcn_Lambda" [v "alphas", v "tau"]], B true)),
                                                (PW, B true)]))])),
       fn' ("respects_TyStr", [("ts", tystr)], bool,
            Case (app "tyname_of_TypeFcn" [app "fst" [v "ts"]],
                  [(PSome (PV "t"), Or (Not (app "tyname_equality" [v "t"]), Or (app "same_tyname" [v "t", app "tyname_ref" []], All (PT [PV "vid", PT [PV "sigma", PV "is_"]], app "snd" [v "ts"], app "respects_entry" [v "t", v "sigma"])))),
                   (PNone, B true)])),
       fn' ("respects_TyEnv", [("TE", tyenv)], bool, All (PT [PV "tycon", PV "ts"], v "TE", app "respects_TyStr" [v "ts"])),
       fn' ("names_of_TyEnv", [("TE", tyenv)], lst tyname,
            app "flat" [app "mapList" [Lam ([PT [PV "tycon", PT [PV "theta", PV "VE"]]], Case (app "tyname_of_TypeFcn" [v "theta"], [(PSome (PV "t"), Case (v "VE", [(PNil, nil'), (PW, L [v "t"])])), (PNone, nil')])), v "TE"]]),
       fn' ("with_equality", [("ns", lst tyname), ("TE", tyenv)], tyenv,
            app "mapList" [Lam ([PT [PV "tycon", PT [PV "theta", PV "VE"]]],
                                T [v "tycon", T [Case (v "theta", [(PC ("TypeFcn_Lambda", [PV "alphas", PV "tau"]), k "TypeFcn_Lambda" [v "alphas", app "map_tynames_Type" [v "ns", v "tau"]])]),
                                                 app "mapList" [Lam ([PT [PV "vid", PT [PV "sigma", PV "is_"]]], T [v "vid", T [Case (v "sigma", [(PC ("TypeScheme_forall", [PV "alphas", PV "tau"]), k "TypeScheme_forall" [v "alphas", app "map_tynames_Type" [v "ns", v "tau"]])]), v "is_"]]), v "VE"]]]), v "TE"]),
       fn' ("maximises_TyEnv", [("TE", tyenv)], bool,
            And (app "respects_TyEnv" [v "TE"],
                 All (PV "ns", app "subsets" [app "filterList" [Lam ([PV "t"], Not (app "tyname_equality" [v "t"])), app "names_of_TyEnv" [v "TE"]]],
                      Or (Eq (v "ns", nil'), Not (app "respects_TyEnv" [app "with_equality" [v "ns", v "TE"]]))))),
       fn' ("is_tyname_fcn", [("theta", typefcn)], bool, Case (app "tyname_of_TypeFcn" [v "theta"], [(PSome (PV "t"), B true), (PNone, B false)])),
       fn' ("wellformed_TyStr", [("ts", tystr)], bool, Case (app "snd" [v "ts"], [(PNil, B true), (PW, app "is_tyname_fcn" [app "fst" [v "ts"]])])),
       recs [rec' ("wellformed_Env", [("E", env)], 0, bool, [(envP ("SE", "TE", "VE"), And (app "wellformed_StrEnv" [v "SE"], All (PT [PV "tycon", PV "ts"], v "TE", app "wellformed_TyStr" [v "ts"])))]),
             aux' ("wellformed_StrEnv", [("SE", strenv)], 0, bool, [(PNil, B true), (PCons (PT [PV "strid", PV "E"], PV "rest"), And (app "wellformed_Env" [v "E"], app "wellformed_StrEnv" [v "rest"]))])],
       cm ["---- 5.3-5.6 signature instantiation, enrichment and matching: phi(E) is the parameter realise_Env (5.2) ----"],
       fn' ("sig_instance", [("Sigma", sigobj), ("E'", env)], bool,
            Case (v "Sigma", [(PC ("Sig", [PV "T_", PV "E"]), Ex ([("phi", realisation)], And (app "subsetSet" [app "Dom" [v "phi"], v "T_"], Eq (app "realise_Env" [v "phi", v "E"], v "E'"))))])),
       fn' ("enriches_entry", [("x", pr [typescheme, idstatus]), ("y", pr [typescheme, idstatus])], bool,
            And (app "scheme_generalises" [app "fst" [v "x"], app "fst" [v "y"]], Or (Eq (app "snd" [v "x"], app "snd" [v "y"]), Eq (app "snd" [v "y"], k "IdStatus_v" [])))),
       fn' ("enriches_TyStr", [("x", tystr), ("y", tystr)], bool,
            And (Eq (app "fst" [v "x"], app "fst" [v "y"]), Or (Eq (app "snd" [v "x"], app "snd" [v "y"]), Eq (app "snd" [v "y"], nil')))),
       (* E1 > E2 (5.5), recursive on E2 (the first parameter of the recursive pair, as the termination provers want it) *)
       (* E1 > E2 (5.5): a relation (its recursion follows both environments, which no prover's termination prover sees) *)
       DInd {name = "enriches_rel",
             rels = [("enriches", [env, env]), ("enriches_StrEnv", [strenv, strenv])],
             clauses = [{name = "enriches_env", comment = ["5.5: E1 enriches E2 when each component of E2 is enriched by E1's"],
                         vars = [("SE1", strenv), ("TE1", tyenv), ("VE1", valenv), ("SE2", strenv), ("TE2", tyenv), ("VE2", valenv)],
                         prems = [A ("enriches_StrEnv", [v "SE1", v "SE2"]),
                                  All (PT [PV "tycon", PV "ts2"], v "TE2", caseOpt (app "lookupMap" [v "TE1", v "tycon"], PV "ts1", app "enriches_TyStr" [v "ts1", v "ts2"], B false)),
                                  All (PT [PV "vid", PV "en2"], v "VE2", caseOpt (app "lookupMap" [v "VE1", v "vid"], PV "en1", app "enriches_entry" [v "en1", v "en2"], B false))],
                         concl = A ("enriches", [k "Env" [v "SE1", v "TE1", v "VE1"], k "Env" [v "SE2", v "TE2", v "VE2"]])},
                        {name = "enriches_StrEnv_nil", comment = ["5.5: no structure of E2 remains"], vars = [("SE1", strenv)], prems = [],
                         concl = A ("enriches_StrEnv", [v "SE1", nil'])},
                        {name = "enriches_StrEnv_cons", comment = ["5.5: SE1(strid) enriches E2', and so for the rest"],
                         vars = [("SE1", strenv), ("strid", str), ("E1'", env), ("E2'", env), ("rest", strenv)],
                         prems = [Eq (app "lookupMap" [v "SE1", v "strid"], SomeE (v "E1'")), A ("enriches", [v "E1'", v "E2'"]), A ("enriches_StrEnv", [v "SE1", v "rest"])],
                         concl = A ("enriches_StrEnv", [v "SE1", Cons (T [v "strid", v "E2'"], v "rest")])}]},
       fn' ("sig_match", [("Sigma", sigobj), ("E'", env), ("E", env)], bool, And (app "sig_instance" [v "Sigma", v "E'"], app "enriches" [v "E", v "E'"])),
       fn' ("funsig_instance", [("Phi", funsigT), ("E''", env), ("T'", tynameset), ("E'", env)], bool,
            Case (v "Phi", [(PC ("FunSig", [PV "T1", PV "E1", PV "Sigma1"]),
                             Ex ([("phi", realisation)], And (app "subsetSet" [app "Dom" [v "phi"], v "T1"],
                                                              And (Eq (app "realise_Env" [v "phi", v "E1"], v "E''"), Eq (app "realise_Sig" [v "phi", v "Sigma1"], k "Sig" [v "T'", v "E'"])))))])),
       fn' ("funsig_match", [("Phi", funsigT), ("E''", env), ("T'", tynameset), ("E'", env), ("E", env)], bool,
            And (app "funsig_instance" [v "Phi", v "E''", v "T'", v "E'"], app "enriches" [v "E", v "E''"])),
       cm ["---- 6.3, 6.6, 6.7: the state, the dynamic environments, Rec, the outcomes ----"],
       recs [rec' ("mem_of_State", [("s", state)], 0, mem', [(PC ("State", [PV "mem", PV "ens"]), v "mem")])],
       recs [rec' ("ens_of_State", [("s", state)], 0, exnameset, [(PC ("State", [PV "mem", PV "ens"]), v "ens")])],
       recs [rec' ("plus_State_Mem", [("s", state), ("m", mem')], 0, state, [(PC ("State", [PV "mem", PV "ens"]), k "State" [app "plusMapN" [v "mem", v "m"], v "ens"])])],
       recs [rec' ("plus_State_ExNameSet", [("s", state), ("ens'", exnameset)], 0, state, [(PC ("State", [PV "mem", PV "ens"]), k "State" [v "mem", app "unionSetN" [v "ens", v "ens'"]])])],
       fn' ("lookup_Addr_State", [("s", state), ("a", TName "atom")], opt dval, app "lookupMap" [app "mem_of_State" [v "s"], v "a"]),
       recs [rec' ("SE_of_DEnv", [("x", denv)], 0, dstrenv, [(PC ("DEnv", [PV "SE", PV "TE", PV "VE"]), v "SE")])],
       recs [rec' ("TE_of_DEnv", [("x", denv)], 0, dtyenv, [(PC ("DEnv", [PV "SE", PV "TE", PV "VE"]), v "TE")])],
       recs [rec' ("VE_of_DEnv", [("x", denv)], 0, dvalenv, [(PC ("DEnv", [PV "SE", PV "TE", PV "VE"]), v "VE")])],
       recs [rec' ("lookup_dstrpath", [("E", denv), ("path", lst str)], 1, opt denv,
                   [(PNil, SomeE (v "E")),
                    (PCons (PV "strid", PV "path'"), caseOpt (app "lookupMap" [app "SE_of_DEnv" [v "E"], v "strid"], PV "E'", app "lookup_dstrpath" [v "E'", v "path'"], NoneE))])],
       fn' ("lookup_LongVId_DEnv", [("E", denv), ("lv", longvid)], opt (pr [dval, idstatus]),
            caseOpt (app "lookup_dstrpath" [v "E", app "fst" [v "lv"]], PV "E'", app "lookupMap" [app "VE_of_DEnv" [v "E'"], app "snd" [v "lv"]], NoneE)),
       fn' ("lookup_VId_DEnv", [("E", denv), ("vid", str)], opt (pr [dval, idstatus]), app "lookupMap" [app "VE_of_DEnv" [v "E"], v "vid"]),
       fn' ("lookup_LongTyCon_DEnv", [("E", denv), ("lt", longvid)], opt dvalenv,
            caseOpt (app "lookup_dstrpath" [v "E", app "fst" [v "lt"]], PV "E'", app "lookupMap" [app "TE_of_DEnv" [v "E'"], app "snd" [v "lt"]], NoneE)),
       fn' ("lookup_LongStrId_DEnv", [("E", denv), ("ls", longvid)], opt denv,
            caseOpt (app "lookup_dstrpath" [v "E", app "fst" [v "ls"]], PV "E'", app "lookupMap" [app "SE_of_DEnv" [v "E'"], app "snd" [v "ls"]], NoneE)),
       recs [rec' ("lookup_LongStrId_DEnv_list", [("E", denv), ("ls", lst longvid)], 1, opt (lst denv),
                   [(PNil, SomeE nil'),
                    (PCons (PV "x", PV "xs"), caseOpt (app "lookup_LongStrId_DEnv" [v "E", v "x"], PV "E'",
                                                       caseOpt (app "lookup_LongStrId_DEnv_list" [v "E", v "xs"], PV "Es", SomeE (Cons (v "E'", v "Es")), NoneE), NoneE))])],
       recs [rec' ("plus_DEnv_DEnv", [("E", denv), ("E'", denv)], 0, denv,
                   [(PC ("DEnv", [PV "SE", PV "TE", PV "VE"]), Case (v "E'", [(PC ("DEnv", [PV "SE'", PV "TE'", PV "VE'"]), k "DEnv" [app "plusMap" [v "SE", v "SE'"], app "plusMap" [v "TE", v "TE'"], app "plusMap" [v "VE", v "VE'"]])]))])],
       recs [rec' ("plus_DEnv_list", [("Es", lst denv)], 0, denv, [(PNil, k "DEnv" [nil', nil', nil']), (PCons (PV "E", PV "Es'"), app "plus_DEnv_acc" [v "E", v "Es'"])]),
             aux' ("plus_DEnv_acc", [("E", denv), ("Es", lst denv)], 1, denv, [(PNil, v "E"), (PCons (PV "E'", PV "Es'"), app "plus_DEnv_acc" [app "plus_DEnv_DEnv" [v "E", v "E'"], v "Es'"])])],
       fn' ("plus_DEnv_DValEnv", [("E", denv), ("VE", dvalenv)], denv, app "plus_DEnv_DEnv" [v "E", k "DEnv" [nil', nil', v "VE"]]),
       fn' ("Rec_DValEnv", [("VE", dvalenv)], dvalenv,
            app "mapList" [Lam ([PT [PV "vid", PT [PV "x", PV "is_"]]],
                                T [v "vid", Case (v "x", [(PC ("Val_tuple3", [PV "m", PV "E", PV "VE'"]), If (Eq (v "is_", k "IdStatus_v" []), T [k "Val_tuple3" [v "m", v "E", v "VE"], v "is_"], T [v "x", v "is_"])), (PW, T [v "x", v "is_"])])]), v "VE"]),
       fn' ("val_is_con_app", [("vid", str), ("x", dval)], bool, Case (v "x", [(PC ("Val_tuple2", [PV "vid'", PV "y"]), Eq (v "vid", v "vid'")), (PW, B false)])),
       fn' ("val_is_exn_app", [("en", TName "atom"), ("x", dval)], bool, Case (v "x", [(PC ("Val_ExVal", [PC ("ExVal_tuple2", [PV "en'", PV "y"])]), Eq (v "en", v "en'")), (PW, B false)])),
       cm ["---- 7.2 the dynamic bases, interfaces, Inter and the cut-down E |> I ----"],
       recs [rec' ("F_of_DBasis", [("x", dbasis)], 0, dfunenv, [(PC ("DBasis", [PV "F_", PV "G", PV "E"]), v "F_")])],
       recs [rec' ("G_of_DBasis", [("x", dbasis)], 0, dsigenv, [(PC ("DBasis", [PV "F_", PV "G", PV "E"]), v "G")])],
       recs [rec' ("E_of_DBasis", [("x", dbasis)], 0, denv, [(PC ("DBasis", [PV "F_", PV "G", PV "E"]), v "E")])],
       recs [rec' ("G_of_IntBasis", [("x", intbasis)], 0, dsigenv, [(PC ("IntBasis", [PV "G", PV "I_"]), v "G")])],
       recs [rec' ("I_of_IntBasis", [("x", intbasis)], 0, intf, [(PC ("IntBasis", [PV "G", PV "I_"]), v "I_")])],
       recs [rec' ("SI_of_Int", [("x", intf)], 0, strint, [(PC ("Intf", [PV "SI", PV "TI", PV "VI"]), v "SI")])],
       recs [rec' ("TI_of_Int", [("x", intf)], 0, tyint, [(PC ("Intf", [PV "SI", PV "TI", PV "VI"]), v "TI")])],
       recs [rec' ("VI_of_Int", [("x", intf)], 0, valint, [(PC ("Intf", [PV "SI", PV "TI", PV "VI"]), v "VI")])],
       fn' ("lookup_LongStrId_DBasis", [("B", dbasis), ("ls", longvid)], opt denv, app "lookup_LongStrId_DEnv" [app "E_of_DBasis" [v "B"], v "ls"]),
       fn' ("lookup_FunId_DBasis", [("B", dbasis), ("funid", str)], opt (tn "FunctorClosure"), app "lookupMap" [app "F_of_DBasis" [v "B"], v "funid"]),
       fn' ("lookup_SigId_IntBasis", [("IB", intbasis), ("sigid", str)], opt intf, app "lookupMap" [app "G_of_IntBasis" [v "IB"], v "sigid"]),
       recs [rec' ("lookup_intpath", [("I_", intf), ("path", lst str)], 1, opt intf,
                   [(PNil, SomeE (v "I_")),
                    (PCons (PV "strid", PV "path'"), caseOpt (app "lookupMap" [app "SI_of_Int" [v "I_"], v "strid"], PV "I_'", app "lookup_intpath" [v "I_'", v "path'"], NoneE))])],
       fn' ("lookup_LongTyCon_IntBasis", [("IB", intbasis), ("lt", longvid)], opt valint,
            caseOpt (app "lookup_intpath" [app "I_of_IntBasis" [v "IB"], app "fst" [v "lt"]], PV "I_'", app "lookupMap" [app "TI_of_Int" [v "I_'"], app "snd" [v "lt"]], NoneE)),
       recs [rec' ("plus_DBasis_DEnv", [("B", dbasis), ("E'", denv)], 0, dbasis, [(PC ("DBasis", [PV "F_", PV "G", PV "E"]), k "DBasis" [v "F_", v "G", app "plus_DEnv_DEnv" [v "E", v "E'"]])])],
       fn' ("plus_DBasis_DStrEnv", [("B", dbasis), ("SE", dstrenv)], dbasis, app "plus_DBasis_DEnv" [v "B", k "DEnv" [v "SE", nil', nil']]),
       recs [rec' ("plus_DBasis_DBasis", [("B", dbasis), ("B'", dbasis)], 0, dbasis,
                   [(PC ("DBasis", [PV "F_", PV "G", PV "E"]), Case (v "B'", [(PC ("DBasis", [PV "F'", PV "G'", PV "E'"]), k "DBasis" [app "plusMap" [v "F_", v "F'"], app "plusMap" [v "G", v "G'"], app "plus_DEnv_DEnv" [v "E", v "E'"]])]))])],
       recs [rec' ("plus_Int_Int", [("I_", intf), ("I_'", intf)], 0, intf,
                   [(PC ("Intf", [PV "SI", PV "TI", PV "VI"]), Case (v "I_'", [(PC ("Intf", [PV "SI'", PV "TI'", PV "VI'"]), k "Intf" [app "plusMap" [v "SI", v "SI'"], app "plusMap" [v "TI", v "TI'"], app "plusMap" [v "VI", v "VI'"]])]))])],
       recs [rec' ("plus_IntBasis_Int", [("IB", intbasis), ("I_'", intf)], 0, intbasis, [(PC ("IntBasis", [PV "G", PV "I_"]), k "IntBasis" [v "G", app "plus_Int_Int" [v "I_", v "I_'"]])])],
       recs [rec' ("plus_IntBasis_DSigEnv", [("IB", intbasis), ("G'", dsigenv)], 0, intbasis, [(PC ("IntBasis", [PV "G", PV "I_"]), k "IntBasis" [app "plusMap" [v "G", v "G'"], v "I_"])])],
       fn' ("Inter_DValEnv", [("VE", dvalenv)], valint, app "mapList" [Lam ([PT [PV "vid", PT [PV "x", PV "is_"]]], T [v "vid", v "is_"]), v "VE"]),
       recs [rec' ("Inter_DEnv", [("E", denv)], 0, intf,
                   [(PC ("DEnv", [PV "SE", PV "TE", PV "VE"]), k "Intf" [app "Inter_DStrEnv" [v "SE"], app "mapList" [Lam ([PT [PV "tycon", PV "VE'"]], T [v "tycon", app "Inter_DValEnv" [v "VE'"]]), v "TE"], app "Inter_DValEnv" [v "VE"]])]),
             aux' ("Inter_DStrEnv", [("SE", dstrenv)], 0, strint, [(PNil, nil'), (PCons (PT [PV "strid", PV "E"], PV "rest"), Cons (T [v "strid", app "Inter_DEnv" [v "E"]], app "Inter_DStrEnv" [v "rest"]))])],
       recs [rec' ("Inter_DBasis", [("B", dbasis)], 0, intbasis, [(PC ("DBasis", [PV "F_", PV "G", PV "E"]), k "IntBasis" [v "G", app "Inter_DEnv" [v "E"]])])],
       fn' ("cutdown_DValEnv", [("VE", dvalenv), ("VI", valint)], dvalenv,
            app "flat" [app "mapList" [Lam ([PT [PV "vid", PT [PV "x", PV "is'"]]], caseOpt (app "lookupMap" [v "VI", v "vid"], PV "is_", L [T [v "vid", T [v "x", v "is_"]]], nil')), v "VE"]]),
       (* E |> I (7.2): a relation, as 5.5's enrichment; a rule's E |> I is a premise binding a fresh variable *)
       DInd {name = "cutdown_rel",
             rels = [("cutdown_DEnv", [denv, intf, denv]), ("cutdown_DStrEnv", [dstrenv, strint, dstrenv])],
             clauses = [{name = "cutdown_DEnv_env", comment = ["7.2: (SE, TE, VE) |> (SI, TI, VI) = (SE |> SI, TE |> TI, VE |> VI)"],
                         vars = [("SE", dstrenv), ("TE", dtyenv), ("VE", dvalenv), ("SI", strint), ("TI", tyint), ("VI", valint), ("SE'", dstrenv)],
                         prems = [A ("cutdown_DStrEnv", [v "SE", v "SI", v "SE'"])],
                         concl = A ("cutdown_DEnv", [k "DEnv" [v "SE", v "TE", v "VE"], k "Intf" [v "SI", v "TI", v "VI"],
                                                     k "DEnv" [v "SE'",
                                                               app "flat" [app "mapList" [Lam ([PT [PV "tycon", PV "VE'"]], caseOpt (app "lookupMap" [v "TI", v "tycon"], PV "VI'", L [T [v "tycon", app "cutdown_DValEnv" [v "VE'", v "VI'"]]], nil')), v "TE"]],
                                                               app "cutdown_DValEnv" [v "VE", v "VI"]]])},
                        {name = "cutdown_DStrEnv_nil", comment = ["7.2: no structure remains"], vars = [("SI", strint)], prems = [],
                         concl = A ("cutdown_DStrEnv", [nil', v "SI", nil'])},
                        {name = "cutdown_DStrEnv_cons_in", comment = ["7.2: a structure the interface has is cut down to its interface"],
                         vars = [("strid", str), ("E", denv), ("rest", dstrenv), ("SI", strint), ("I_'", intf), ("E'", denv), ("rest'", dstrenv)],
                         prems = [Eq (app "lookupMap" [v "SI", v "strid"], SomeE (v "I_'")), A ("cutdown_DEnv", [v "E", v "I_'", v "E'"]), A ("cutdown_DStrEnv", [v "rest", v "SI", v "rest'"])],
                         concl = A ("cutdown_DStrEnv", [Cons (T [v "strid", v "E"], v "rest"), v "SI", Cons (T [v "strid", v "E'"], v "rest'")])},
                        {name = "cutdown_DStrEnv_cons_out", comment = ["7.2: a structure the interface does not have is dropped"],
                         vars = [("strid", str), ("E", denv), ("rest", dstrenv), ("SI", strint), ("rest'", dstrenv)],
                         prems = [Eq (app "lookupMap" [v "SI", v "strid"], NoneE), A ("cutdown_DStrEnv", [v "rest", v "SI", v "rest'"])],
                         concl = A ("cutdown_DStrEnv", [Cons (T [v "strid", v "E"], v "rest"), v "SI", v "rest'"])}]},
       cm ["---- Chapter 8: the pair of bases and its modification (the static one by (+) of 5.1, the dynamic one by + of 7.2) ----"],
       recs [rec' ("B_STAT_of_ProgBasis", [("x", progbasis)], 0, basis, [(PC ("ProgBasis", [PV "bs", PV "bd"]), v "bs")])],
       recs [rec' ("B_DYN_of_ProgBasis", [("x", progbasis)], 0, dbasis, [(PC ("ProgBasis", [PV "bs", PV "bd"]), v "bd")])],
       recs [rec' ("oplus_ProgBasis_ProgBasis", [("B", progbasis), ("B'", progbasis)], 0, progbasis,
                   [(PC ("ProgBasis", [PV "bs", PV "bd"]), Case (v "B'", [(PC ("ProgBasis", [PV "bs'", PV "bd'"]), k "ProgBasis" [app "oplus_Basis_Basis" [v "bs", v "bs'"], app "plus_DBasis_DBasis" [v "bd", v "bd'"]])]))])]]
    end

  (* the names the operations above use from the per-prover prelude (spec/provers/<prover>/SpecPrelude.<ext>): sets as
     sorted lists (insertSet, unionSet, interSet, diffSet, subsetSet, setOfList, memb; the N and T variants over
     numbers and type names), maps as sorted association lists (lookupMap, plusMap, plusMapL, plusMapN, plusMapT,
     plusMapOut, Dom, Ran), take2, strcat, fresh_tyvars, subsets, tynamefun, apply_tynamefun, tynamefun_of, is_pack *)

  (* ---------- the export ---------- *)
  fun readFile (path : string) : string =
    let val ins = TextIO.openIn path val text = TextIO.inputAll ins val _ = TextIO.closeIn ins in text end
  fun writeFile (path : string, text : string) =
    let val out = TextIO.openOut path in TextIO.output (out, text); TextIO.closeOut out end

  fun parseRuleSet (s : string) : int list =
    List.concat (List.map (fn part =>
      case String.fields (fn c => c = #"-") part of
        [a] => [valOf (Int.fromString a)]
      | [a, b] => let val (lo, hi) = (valOf (Int.fromString a), valOf (Int.fromString b)) in List.tabulate (hi - lo + 1, fn i => lo + i) end
      | _ => fail ("prover: cannot read the rule set " ^ s)) (String.fields (fn c => c = #",") s))
    handle Option => fail ("prover: cannot read the rule set " ^ s)

  (* the directory of the hand-written preludes, beside the spec files: spec/provers/<prover>/ *)
  val preludeDir = ref "spec/provers"
  fun preludeFile (p : prover) : string =
    case p of HOL => "SpecPreludeScript.sml" | Rocq => "SpecPrelude.v" | Lean => "SpecPrelude.lean" | Isabelle => "SpecPrelude.thy"
  fun objFile (p : prover) = (case p of HOL => "SpecObjScript.sml" | Rocq => "SpecObj.v" | Lean => "SpecObj.lean" | Isabelle => "SpecObj.thy")
  fun rulesFile (p : prover) = (case p of HOL => "SpecRulesScript.sml" | Rocq => "SpecRules.v" | Lean => "SpecRules.lean" | Isabelle => "SpecRules.thy")

  fun header (p : prover, lines : string list) : string = comment (p, lines) ^ "\n"
  fun objHead (p : prover) : string =
    case p of
      HOL => "open HolKernel Parse boolLib bossLib;\nopen listTheory optionTheory pairTheory stringTheory integerTheory;\nopen SpecPreludeTheory;\n\nval _ = new_theory \"SpecObj\";\n\n"
    | Rocq => "From Stdlib Require Import List Bool String PeanoNat ZArith.\nFrom Spec Require Import SpecPrelude.\nImport ListNotations.\nOpen Scope string_scope.\nScheme All for list.\nScheme All for prod.\nScheme All for option.\n\n"
    | Lean => "import SpecPrelude\nset_option autoImplicit false\nset_option maxHeartbeats 1000000\n\n"
    | Isabelle => "theory SpecObj\n  imports SpecPrelude\nbegin\n\n"
  fun rulesHead (p : prover) : string =
    case p of
      HOL => "open HolKernel Parse boolLib bossLib;\nopen listTheory optionTheory pairTheory stringTheory integerTheory;\nopen SpecPreludeTheory SpecObjTheory;\n\nval _ = new_theory \"SpecRules\";\n\n"
    | Rocq => "From Stdlib Require Import List Bool String PeanoNat ZArith.\nFrom Spec Require Import SpecPrelude SpecObj.\nImport ListNotations.\nOpen Scope string_scope.\n\n"
    | Lean => "import SpecPrelude\nimport SpecObj\nset_option autoImplicit false\nset_option maxHeartbeats 1000000\n\n"
    | Isabelle => "theory SpecRules\n  imports SpecObj\nbegin\n\n"
  fun footer (p : prover) : string =
    case p of HOL => "\nval _ = export_theory();\n" | Isabelle => "\nend\n" | _ => ""

  (* the Lean inhabitants a parameter's result type needs.  The walks over the component types are top-level mutual
     recursions (inhabitants, inhabitantsOf, inhabitedAlt, allInhabited, inhabitantValues), not List.map, List.all and
     List.find over inhabitant: MLKit 4.7.23's region inference fails on `List.map inhabitant ts` (the TProd case), the
     recursive function itself passed as the library map's function inside its own body ("cannot subtract effects /
     Impossible: Mul: diffef failed" at the instantiation of map, the failure basis.sml and builtins.sml met in other
     shapes); the closures `inhabitant o tyFull` of the other three walks compiled, and are plain recursions for
     uniformity.  Each walk calls inhabitant in the map's order (left to right), short-circuiting where List.all and
     List.find do. *)
  fun inhabitant (t : ty) : exp option =
    case t of
      TName "nat" => SOME (N 0) | TName "int" => SOME (N 0) | TName "string" => SOME (S "") | TName "bool" => SOME (B false) | TName "atom" => SOME (N 0)
    | TList _ => SOME (L []) | TOpt _ => SOME NoneE | TProd ts => let val is = inhabitants ts in if List.all isSome is then SOME (T (List.map valOf is)) else NONE end
    | TOut _ => SOME (K ("Out_fail", []))
    | TName n =>
        (case List.find (fn e => tyNameOf (#cls e) = n) (!classes) of
           SOME e => (case #def e of
                        DTuple hs => let val is = inhabitantsOf hs in if List.all isSome is then SOME (K (ctorOfClass (#cls e), List.map valOf is)) else NONE end
                      | DData alts => (case List.find (fn (_, args) => List.null args) alts of
                                         SOME (h, _) => SOME (K (ctorOfAlt (#cls e, h), []))
                                       | NONE => (case inhabitedAlt alts of
                                                    SOME (h, args) => SOME (K (ctorOfAlt (#cls e, h), inhabitantValues args))
                                                  | NONE => NONE))
                      | DAttr attrs => SOME (K (ctorOfClass (#cls e), N 0 :: inhabitantValues (List.map (fn (_, h) => h) attrs)))
                      | DMap _ => SOME (L []) | DSet _ => SOME (L []) | DVec _ => SOME (L []) | DAlias a => inhabitant (tyFull a) | DAtom => SOME (N 0))
         | NONE => NONE)
    | TVar _ => NONE
  and inhabitants (ts : ty list) : exp option list =                 (* List.map inhabitant *)
    case ts of [] => [] | t :: rest => inhabitant t :: inhabitants rest
  and inhabitantsOf (hs : hty list) : exp option list =              (* List.map (inhabitant o tyFull) *)
    case hs of [] => [] | h :: rest => inhabitant (tyFull h) :: inhabitantsOf rest
  and inhabitedAlt (alts : (string * hty list) list) : (string * hty list) option =   (* the first alternative whose arguments are all inhabited *)
    case alts of [] => NONE | (h, args) :: rest => if allInhabited args then SOME (h, args) else inhabitedAlt rest
  and allInhabited (hs : hty list) : bool =                          (* List.all (isSome o inhabitant o tyFull) *)
    case hs of [] => true | h :: rest => isSome (inhabitant (tyFull h)) andalso allInhabited rest
  and inhabitantValues (hs : hty list) : exp list =                  (* List.map (valOf o inhabitant o tyFull) *)
    case hs of [] => [] | h :: rest => valOf (inhabitant (tyFull h)) :: inhabitantValues rest

  fun export (p : prover, ruleSet : string, dir : string) : string =
    let
      val _ = parseObjects ()
      val _ = familyRels := []
      val _ = PIR.sorts := List.map (fn f => (f, Bool)) boolOps @ List.map (fn f => (f, Prop)) propOps
      val chosen = if ruleSet = "" then !P.rules
                   else let val numbers = parseRuleSet ruleSet in List.filter (fn r => mem (#number r, numbers)) (!P.rules) end
      val _ = if List.null chosen then fail "prover: no rule of the set is loaded" else ()
      (* the clauses of every chosen rule, by block *)
      val clausesByRule = List.map (fn r => (r, clausesOfRule r)) chosen
      val defined = List.foldl (fn ((r, _), acc) => addU (#key (#concl r), acc)) [] clausesByRule
      val referenced = List.foldl (fn ((r, _), acc) => List.foldl (fn (pm, a) => case pm of PJ {call, ...} => addU (#key call, a) | PFam {call, ...} => addU (#key call, a) | _ => a) acc (#prems r)) [] clausesByRule
      val parameters = List.filter (fn k => not (mem (k, defined))) referenced
      val allKeys = List.map #key (!P.judgs)
      (* the classes: every judgement's objects, the contexts and bases, the phrase classes and their closure *)
      val roots = List.concat (List.map (fn k => let val (ins, ph, outs) = jtypes k in List.concat (List.map classesOfHty (ins @ [ph] @ outs)) end) allKeys)
      val roots = roots @ ["Context", "Basis", "State", "Val", "Pack", "ProgBasis", "IntBasis", "DBasis", "Realisation", "Sig", "FunSig", "TyStr"]
      val roots = List.filter hasClass roots @ List.filter isPhrase roots
      val classes' = closure (List.filter (fn c => c <> "" andalso c <> "nat" andalso c <> "bool" andalso c <> "k") roots)
      val objectClasses = List.filter (fn c => not (isPhrase c) andalso not (isXseq c) andalso not (isIdClass c) andalso c <> "Digit" andalso hasClass c) classes'
      val phraseClasses = List.filter isPhrase classes'
      val idClasses = List.filter isIdClass classes'
      val _ = PIR.typeNames := List.map tyNameOf (objectClasses @ phraseClasses @ idClasses) @ ["tyvarseq", "tyseq", "state", "atom", "outcome", "tynamefun"]
      val dblocks = datatypeBlocks (objectClasses @ phraseClasses)
      (* ---- SpecObj ---- *)
      val idDecls = List.map (fn c => DAbbrev (tyNameOf c, tyFull (HC c))) idClasses
      (* the atom classes (ExName, Addr; TyVar a string) are abbreviations too: a clause's variable is typed by its class *)
      val atomDecls = List.map (fn c => DAbbrev (tyNameOf c, tyFull (HC c))) (List.filter (fn c => case defOf c of SOME DAtom => true | _ => false) objectClasses)
      val outcomeDecl = DTypes [{name = "outcome", tyvars = ["a"], comment = "the outcomes of 6.7: a value, a packet (the exception convention), FAIL (a failing match)",
                                 ctors = [("Out_val", [TVar "a"]), ("Out_pack", [TName "pack"]), ("Out_fail", [])]}]
      val abbrevs = List.filter isAbbrev objectClasses
      fun blockDecls (b : string list) : decl list =
        DTypes (datadefsOf b) :: attrDefsOf b
      (* the abbreviations after the datatypes they stand on: emitted after every block that defines a datatype they reach *)
      val abbrevDecls = List.map (fn c => DAbbrev (tyNameOf c, tyFull (HC c))) abbrevs
      val objDecls =
        idDecls @ atomDecls @
        (* the datatypes, the outcome sum once pack exists; the abbreviations after the datatypes *)
        List.concat (List.map (fn b => blockDecls b @ (if mem ("Pack", b) then [outcomeDecl] else [])) dblocks) @
        (if List.exists (fn b => mem ("Pack", b)) dblocks then [] else [outcomeDecl]) @
        [DAbbrev ("tyvarseq", TList (TName "string")), DAbbrev ("tyseq", TList (TName "ty"))] @ abbrevDecls @
        (case p of
           Rocq => [DRaw (Rocq, "#[export] Instance EqDec_tyname : EqDec tyname.\nProof. intros x y; decide equality; apply eq_dec. Defined.\n#[export] Instance EqDec_idstatus : EqDec idstatus.\nProof. intros x y; decide equality. Defined.")]
         | Lean => [DRaw (Lean, "deriving instance DecidableEq for tyname\nderiving instance DecidableEq for idstatus")]
         | _ => []) @
        [DComment ["---- the operations of 4.2-4.9, 5.1-5.6, 6.3-6.7 and 7.2 the rules use ----"]] @
        operations () @
        (case p of Lean => List.mapPartial (fn (t, _) => Option.map (fn e => DInhabited (t, e)) (inhabitant (TName t))) [("dval", ()), ("env", ()), ("sigobj", ()), ("context", ())] | _ => [])
      val objText =
        header (p, ["SpecObj: generated by runespec --" ^ proverName p ^ " from " ^ String.concatWith " " (!P.files) ^ ".",
                    "The identifier classes (2.4), the semantic objects of the objects sections (" ^ String.concatWith ", " objectClasses ^ "),",
                    "the phrase classes of the grammar (" ^ String.concatWith ", " phraseClasses ^ "), the outcome sum of 6.7, then the",
                    "operations of 4.2-4.9, 5.1-5.6, 6.3-6.7 and 7.2 the rules use.  Identifiers are strings; a long identifier is its",
                    "structure path and its identifier; a special constant is its kind and its text; an Xseq is a list; the dynamic",
                    "semantics' environments are the D-classes of Figures 13 and 14, Chapter 8's pair of bases a ProgBasis.  A",
                    "constructor of an object datatype is Class_head (the engine's head), of a phrase datatype Class_symbols (the",
                    "production's symbols spelt out, an option as an option); Ty_wildcard is the reduced syntax's omitted type (6.1)."]) ^
        objHead p ^ decls (p, objDecls) ^ footer p
      (* ---- SpecRules ---- *)
      val bs = blocks ()
      val paramDecls = List.map (fn k => DDef (DParam (relName k, List.take (relSig k, List.length (relSig k) - 1), List.last (relSig k)))) parameters
      fun blockInd (name : string, js : jdecl list) : decl list =
        let val keys = List.filter (fn k => mem (k, defined)) (List.map #key js)
            val fams = List.filter (fn k => mem (k, keys)) (!familyRels)
            val rels = List.map (fn k => (relName k, relSig k)) keys @ List.map (fn k => (relName k ^ "_list", relSigList k)) fams
            val clauses = List.concat (List.map (fn (r, cs) => if mem (#key (#concl r), keys) then cs else []) clausesByRule) @ List.concat (List.map familyClauses fams)
        in if List.null rels then [] else [DInd {name = name, rels = rels, clauses = clauses}] end
      val nPacket = List.foldl (fn ((_, cs), n) => n + List.length cs - 1) 0 clausesByRule
      val rulesDecls = paramDecls @ List.concat (List.map blockInd bs)
      val rulesText =
        header (p, ["SpecRules: generated by runespec --" ^ proverName p ^ (if ruleSet = "" then "" else " --rules " ^ ruleSet) ^ " from " ^ String.concatWith " " (!P.files) ^ ":",
                    Int.toString (List.length chosen) ^ " rule instances (after option expansion) as the constructors of the inductive relations of their",
                    "judgements, in blocks by semantics and chapter (" ^ String.concatWith ", " (List.map #1 bs) ^ "), with the two",
                    "conventions of 6.7 expanded: the state threaded through the premises of a judgement under `state` (s0 in, s1 ... after",
                    "each premise), and for every judgement premise under `packets` whose result is not written as a packet one constructor",
                    "that concludes its packet with its state (rule_N_pk; rule 104 exempt): " ^ Int.toString nPacket ^ " packet constructors.",
                    "A judgement premise is the relation applied to the state, its inputs, the phrase, its outputs and the state after; a",
                    "side condition is a term over the operations of SpecObj; an indexed family (rule 46) is the list relation elab_X_list;",
                    "the iterated lookups of rules 22, 78 and 121 are list lookups; rule 187's negated premise is ~(?B'. ...).  Modes,",
                    "readings and the premise kinds (generator, fresh, recursive, after) are not exported: a prover sees the rule as the",
                    "book writes it (D8).  The book's text of each rule is the comment above its clause.",
                    "The judgements referenced by a premise whose rules are not among the chosen are parameters: " ^
                    (if List.null parameters then "none." else String.concatWith ", " (List.map relName parameters) ^ "."),
                    "The builtins left uninterpreted are SpecObj's parameters: val_of_scon, APPLY, Abs_Env, realise_Env, realise_Sig."]) ^
        rulesHead p ^ decls (p, rulesDecls) ^ footer p
      val _ = (OS.FileSys.mkDir dir handle OS.SysErr _ => ())
      val prelude = readFile (!preludeDir ^ "/" ^ proverName p ^ "/" ^ preludeFile p)
      val _ = writeFile (dir ^ "/" ^ preludeFile p, prelude)
      val _ = writeFile (dir ^ "/" ^ objFile p, objText)
      val _ = writeFile (dir ^ "/" ^ rulesFile p, rulesText)
      val _ = (case p of
                 Isabelle => writeFile (dir ^ "/ROOT", "(* ROOT -- generated by runespec --isabelle: the session of the export; isabelle build -D <this directory> *)\nsession SpecExport = HOL +\n  options [document = false]\n  theories\n    SpecPrelude\n    SpecObj\n    SpecRules\n")
               | _ => ())
      val nClauses = List.foldl (fn ((_, cs), n) => n + List.length cs) 0 clausesByRule
    in
      proverName p ^ ": " ^ Int.toString (List.length chosen) ^ " rule instances, " ^ Int.toString nClauses ^ " constructors (" ^ Int.toString nPacket ^ " of the exception convention); " ^
      Int.toString (List.length defined) ^ " relations in " ^ Int.toString (List.length bs) ^ " blocks, " ^ Int.toString (List.length parameters) ^ " judgement parameters, " ^
      Int.toString (List.length (!familyRels)) ^ " list relations; " ^
      Int.toString (List.length objectClasses) ^ " object classes (" ^ Int.toString (List.length dblocks) ^ " datatype blocks), " ^
      Int.toString (List.length phraseClasses) ^ " phrase classes, " ^ Int.toString (List.length idClasses) ^ " identifier classes; written to " ^ dir
    end
end
