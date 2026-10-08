(* hol.sml -- the HOL4 backend (D8 of docs/plans/specification.md): the loaded spec's objects, grammar and a
   chosen set of rule instances as three theory scripts,
     DIR/SpecPreludeScript.sml   finite maps as association lists, sets as lists, atoms as numbers;
     DIR/SpecObjScript.sml       the object datatypes of the `objects` section and the phrase datatypes of the
                                 grammar classes the chosen rules reach, generated from the loaded data, then
                                 the operations of 4.2-4.9 the rules use (the define bodies, transcribed);
     DIR/SpecRulesScript.sml     one `Inductive` whose constructors are the rule instances (after option
                                 expansion), written from the rule text: a judgement premise is a relation
                                 application, a side condition a HOL term over the prelude's functions.
   `runespec-proto SPECS... --hol RULES --out DIR` (RULES: `1-15,17,20`).
   What is generated from the data of rules.sml/rsparse.sml: every datatype, every relation and every clause,
   with the book's text of the rule as a comment.  What is the backend's own: the prelude, the operations
   (one HOL definition per define of 4.2-4.9 the rules reach, named op_Class after the engine's operation
   head and the class it acts on), the table holOp from the engine's `@op` heads to them, the mangling of
   production names to constructor names, and the names of the metavariables that HOL's constants would
   shadow (C, T, F, ...: an underscore is appended).  A builtin define without a body here (type(scon), exn,
   the type name ref of the initial basis) is an uninterpreted constant (new_constant), listed in a comment.
   Dynamic rules are refused: the state and exception conventions are exported as M9 decides. *)
structure Hol =
struct
  open Term Rules
  structure P = RsParse

  exception Export of string
  fun fail s = raise Export s

  (* ---------- the HOL types of the classes ---------- *)
  datatype hty = HC of string | HT of hty list | HL of hty | HO of hty | HU
  datatype cdef =
      DAtom                                 (* TyVar, Addr, ExName: an atom *)
    | DAttr of (string * hty) list          (* TyName with arity : nat, equality : bool: an atom with attributes *)
    | DData of (string * hty list) list     (* alternatives: the engine's head and the argument classes *)
    | DMap of hty * hty                     (* A -fin-> B *)
    | DTuple of hty list                    (* Env E = SE, TE, VE: one constructor, named by the class *)
    | DSet of hty                           (* Fin A *)
    | DVec of hty                           (* A^k *)
    | DAlias of hty                         (* TyStr = TypeFcn * ValEnv *)
  val classDefs : (string * cdef) list ref = ref []
  fun defOf cls = (case List.find (fn (c, _) => c = cls) (!classDefs) of SOME (_, d) => SOME d | NONE => NONE)

  fun htyOfMeta (m : string) : hty =
    if isVector m then HL (HC (P.classOf (baseName m))) else HC (P.classOf m)
  fun isLongClass c = String.isPrefix "Long" c
  (* the HOL type name of a class: lowercased; `type` is a reserved word of HOL's Datatype, so Type is semtype *)
  fun tyNameOf (cls : string) : string = (case cls of "Type" => "semtype" | _ => String.map Char.toLower cls)

  fun isXseq c = c = "tyvarseq" orelse c = "tyseq"
  fun isPhrase c = P.isPhraseClass c andalso not (isXseq c)

  (* the HOL type of a class, abbreviations expanded down to the datatypes and the base types *)
  fun holTy (h : hty) : string =
    case h of
      HC "nat" => "num" | HC "bool" => "bool" | HC "Digit" => "num"
    | HC "tyvarseq" => "(string list)"
    | HC "tyseq" => "(ty list)"
    | HC c =>
        if P.isIdClass c then (if isLongClass c then "(string list # string)" else if c = "SCon" then "(string # string)" else "string")
        else if isPhrase c then c
        else (case defOf c of
                SOME DAtom => if c = "TyVar" then "string" else "atom"
              | SOME (DAttr _) => tyNameOf c
              | SOME (DData _) => tyNameOf c
              | SOME (DTuple _) => tyNameOf c
              | SOME (DMap (k, v)) => "((" ^ holTy k ^ " # " ^ holTy v ^ ") list)"
              | SOME (DSet a) => "(" ^ holTy a ^ " list)"
              | SOME (DVec a) => "(" ^ holTy a ^ " list)"
              | SOME (DAlias a) => holTy a
              | NONE => fail ("hol: no HOL type for class " ^ c))
    | HT hs => "(" ^ String.concatWith " # " (List.map holTy hs) ^ ")"
    | HL a => "(" ^ holTy a ^ " list)"
    | HO a => "(" ^ holTy a ^ " option)"
    | HU => fail "hol: a term of unknown class needs a HOL type"
  (* the same with the abbreviations by name (declared in SpecObjScript) *)
  fun holTyNamed (h : hty) : string =
    case h of
      HC c => if P.isIdClass c orelse isXseq c then tyNameOf c
              else (case defOf c of
                      SOME (DMap _) => tyNameOf c | SOME (DSet _) => tyNameOf c | SOME (DVec _) => tyNameOf c | SOME (DAlias _) => tyNameOf c
                    | SOME DAtom => if c = "TyVar" then "tyvar" else tyNameOf c
                    | _ => holTy h)
    | HT hs => "(" ^ String.concatWith " # " (List.map holTyNamed hs) ^ ")"
    | HL a => "(" ^ holTyNamed a ^ " list)"
    | HO a => "(" ^ holTyNamed a ^ " option)"
    | HU => holTy h

  (* ---------- the objects section, parsed into class definitions ---------- *)
  fun isUpperId s = String.size s > 0 andalso Char.isUpper (String.sub (s, 0))
  fun injHead (from : string, into : string) : string =    (* a bare metavariable alternative: the engine's head for the injection *)
    case (from, into) of ("TyVar", "Type") => "tyvar" | ("RowType", "Type") => "rec" | _ => from
  fun isMetaName (s : string) = let val c = P.classOf s in c <> "" andalso c <> s end   (* T is a metavariable, TyName a class *)
  fun htyOfRhsId (s : string) : hty =
    if isMetaName s then htyOfMeta s
    else if isVector s then HL (HC (baseName s))
    else if String.isSuffix "^(k)" s then HL (HC (String.substring (s, 0, String.size s - 4)))
    else HC s
  fun htyOfProd (toks : P.tok list) : hty =     (* A * B * C, A^k, A, a metavariable *)
    let fun parts ([], cur, acc) = List.rev (List.rev cur :: acc)
          | parts (P.Sym "*" :: r, cur, acc) = parts (r, [], List.rev cur :: acc)
          | parts (t :: r, cur, acc) = parts (r, t :: cur, acc)
        fun one [P.Id a, P.Sym "^", P.Id "k"] = HL (HC a)
          | one [P.Id a] = htyOfRhsId a
          | one ts = fail ("hol: objects: cannot read " ^ String.concatWith " " (List.map P.tokText ts))
    in case parts (toks, [], []) of [p] => one p | ps => HT (List.map one ps) end
  fun defOfRhs (toks : P.tok list) : cdef =
    let fun splitAt (sep : P.tok list, ts) =
          let fun go ([], acc) = NONE
                | go (l as (t :: r), acc) = if List.length l >= List.length sep andalso List.take (l, List.length sep) = sep
                                            then SOME (List.rev acc, List.drop (l, List.length sep)) else go (r, t :: acc)
          in go (ts, []) end
    in
      case toks of
        [P.Id "Fin", P.Id a] => DSet (HC a)
      | [P.Id a, P.Sym "^", P.Id "k"] => DVec (HC a)
      | _ =>
        (case splitAt ([P.Sym "-", P.Id "fin", P.Sym "->"], toks) of
           SOME (l, r) => DMap (htyOfProd l, htyOfProd r)
         | NONE =>
           if List.exists (fn t => t = P.Sym ",") toks then
             DTuple (List.map (fn P.Id m => htyOfRhsId m | t => fail ("hol: objects tuple: " ^ P.tokText t)) (List.filter (fn P.Sym "," => false | _ => true) toks))
           else DAlias (htyOfProd toks))
    end
  fun altOfToks (cls : string, toks : P.tok list) : (string * hty list) option =
    let val toks = List.filter (fn P.Quote _ => false | _ => true) toks
    in
      case toks of
        [] => NONE
      | [P.Id m] => if isMetaName m then SOME (injHead (P.classOf m, cls), [htyOfMeta m])
                    else SOME (if String.isPrefix "#" m then String.extract (m, 1, NONE) else m, [])   (* #c: the constant c *)
      | _ =>
        (case P.parseTermOf toks of
           Con ("tuple", xs) => SOME ("tuple" ^ Int.toString (List.length xs), List.map (fn t => case t of Con (n, []) => htyOfMeta (metaName t) | _ => HU) xs)
         | Con (h, args) => SOME (h, List.map (fn t => if isMeta t then htyOfMeta (metaName t) else HU) args)
         | _ => NONE)
        handle P.Parse _ => NONE
    end
  fun parseObjects () =
    let
      val bodies = List.rev (List.mapPartial (fn (k, body) => if k = "objects" then SOME body else NONE) (!P.textSections))
      val cur = ref ""
      fun addAlts (toks : P.tok list) =
        let fun split ([], curT, acc) = List.rev (List.rev curT :: acc)
              | split (P.Sym "|" :: r, curT, acc) = split (r, [], List.rev curT :: acc)
              | split (t :: r, curT, acc) = split (r, t :: curT, acc)
            val alts = List.mapPartial (fn ts => altOfToks (!cur, ts)) (split (toks, [], []))
        in classDefs := List.map (fn (c, d) => if c = !cur then (c, case d of DData old => DData (old @ alts) | _ => DData alts) else (c, d)) (!classDefs) end
      fun declare (cls, d) = (cur := cls; classDefs := (!classDefs) @ [(cls, d)])
      fun line (l : string) =
        case List.map #1 (P.lexLine l) of
          [] => ()
        | P.Sym "|" :: rest => addAlts rest
        | P.Id cls :: rest =>
            if not (isUpperId cls) then ()
            else (case rest of
                    [] => declare (cls, DAtom)
                  | [P.Id _] => declare (cls, DAtom)
                  | P.Id _ :: P.Id "with" :: attrs =>
                      let fun go (P.Id a :: P.Sym ":" :: P.Id t :: r) = (a, HC t) :: go (case r of P.Sym "," :: r' => r' | _ => r)
                            | go _ = []
                      in declare (cls, DAttr (go attrs)) end
                  | P.Id _ :: P.Sym "::" :: P.Sym "=" :: alts => (declare (cls, DData []); addAlts alts)
                  | P.Sym "::" :: P.Sym "=" :: alts => (declare (cls, DData []); addAlts alts)
                  | P.Id _ :: P.Sym "=" :: rhs => (declare (cls, defOfRhs rhs) handle Export _ => ())
                  | P.Sym "=" :: rhs => (declare (cls, defOfRhs rhs) handle Export _ => ())
                  | _ => ())
        | _ => ()
    in classDefs := []; List.app (fn body => List.app line (String.fields (fn c => c = #"\n") body)) bodies end

  (* ---------- names ---------- *)
  (* HOL constants a metavariable would shadow: boolTheory's T and F, combinTheory's combinators *)
  val holConsts = ["T", "F", "C", "K", "S", "I", "W", "o"]
  fun varName (m : string) : string =
    let val m' = if isVector m then String.substring (m, 0, String.size m - 4) ^ "_k" else m
        val b = baseName m
        val deco = String.extract (m', String.size b, NONE)
    in if List.exists (fn c => c = b) holConsts then b ^ "_" ^ deco else m' end
  fun mangleSym (s : string) : string =
    case s of
      "(" => "lp" | ")" => "rp" | "{" => "lb" | "}" => "rb" | "[" => "lbk" | "]" => "rbk"
    | "," => "comma" | ":" => "colon" | ";" => "semi" | "=" => "eq" | "=>" => "darrow" | "->" => "arrow"
    | "|" => "bar" | "_" => "wildcard" | "..." => "dots" | "*" => "star" | "." => "dot" | ":>" => "opaque"
    | "::" => "cons" | "#" => "hash" | "<" => "lt" | ">" => "gt" | ":=" => "assign"
    | _ => String.implode (List.filter Char.isAlphaNum (String.explode s))   (* digits kept, primes dropped *)
  fun symWord (T s) = mangleSym s
    | symWord (N c) = mangleSym c
    | symWord (Opt ss) = String.concatWith "_" (List.map symWord ss)
  fun capitalise s = if s = "" then s else String.str (Char.toUpper (String.sub (s, 0))) ^ String.extract (s, 1, NONE)
  fun ctorOfProd (pr : production) : string =
    capitalise (#cls pr) ^ "_" ^ (case #syms pr of [] => "empty" | ss => String.concatWith "_" (List.map symWord ss))
  fun ctorOfAlt (cls : string, head : string) : string = cls ^ "_" ^ mangleSym head
  fun prodOf (name : string) : production = (case List.find (fn pr => #name pr = name) (!P.prods) of SOME pr => pr | NONE => fail ("hol: no production " ^ name))
  (* the HOL argument classes of a production: the nonterminals, an option as an option, X1 ... Xn as one list *)
  fun phraseArgClass (c : string) : hty =
    let val cls = P.classOf c
    in if P.isIdClass cls orelse cls = "SCon" then HC cls
       else if isXseq (baseName c) then HC (baseName c)
       else if cls = "Digit" then HC "Digit"
       else HC (baseName c)
    end
  fun argClasses (syms : sym list) : hty list =
    case syms of
      [] => []
    | N a :: T "..." :: N b :: rest => HL (phraseArgClass a) :: argClasses rest
    | N c :: rest => phraseArgClass c :: argClasses rest
    | Opt inner :: rest => (if hasNonterm (Opt inner) then [HO (case argClasses inner of [h] => h | hs => HT hs)] else []) @ argClasses rest
    | T _ :: rest => argClasses rest
  fun relName (key : string) : string =
    case String.fields (fn c => c = #"/") key of
      "static" :: cls :: _ => "elab_" ^ cls
    | "dynamic" :: cls :: _ => "eval_" ^ cls
    | _ => "judge_" ^ String.map (fn #"/" => #"_" | c => c) key

  (* ---------- classes of terms ---------- *)
  fun constClass (h : string) : string option =    (* #c: the class with a nullary alternative of that head *)
    (case List.find (fn (_, DData alts) => List.exists (fn (hd, args) => hd = h andalso List.null args) alts | _ => false) (!classDefs) of
       SOME (c, _) => SOME c | NONE => NONE)
  fun altOf (h : string) : (string * hty list) option =   (* the class and argument classes of an alternative head *)
    let fun find [] = NONE
          | find ((c, DData alts) :: rest) = (case List.find (fn (hd, _) => hd = h) alts of SOME (_, args) => SOME (c, args) | NONE => find rest)
          | find (_ :: rest) = find rest
    in find (!classDefs) end
  fun clsName (h : hty) : string =
    case h of HC c => c | HT hs => String.concat (List.map clsName hs) | HL a => clsName a ^ "s" | HO a => clsName a | HU => "X"
  fun clsOf (t : term) : hty =
    case t of
      Con (n, []) =>
        if isMeta t then htyOfMeta (metaName t)
        else (case constClass n of SOME c => HC c | NONE => (case n of "@exn" => HC "Type" | _ => HU))
    | Con ("tuple", xs) => HT (List.map clsOf xs)
    | Con ("rec", _) => HC "Type" | Con ("->", _) => HC "Type" | Con ("con", _) => HC "Type"
    | Con ("tys", xs) => HL (case xs of x :: _ => clsOf x | [] => HU)
    | Con ("forall", _) => HC "TypeScheme" | Con ("Lambda", _) => HC "TypeFcn"
    | Con ("@type", _) => HC "Type"
    | Con ("@Clos", _) => HC "ValEnv" | Con ("@Clos_", _) => HC "ValEnv"
    | Con ("@+", [a, _]) => clsOf a | Con ("@(+)", [a, _]) => clsOf a
    | Con ("@of", [Str c, _]) => HC (P.classOf c)
    | Con ("@tynames", _) => HC "TyNameSet" | Con ("@tyvars", _) => HC "TyVarSet"
    | Con ("@arity", _) => HC "nat"
    | Con ("@tyapp", _) => HC "Type"
    | Con (n, args) =>
        (case altOf n of
           SOME (c, _) => HC c
         | NONE => if List.exists (fn ch => ch = #"/") (String.explode n) then HC (List.hd (String.fields (fn c => c = #"/") n))
                   else (case defOf n of SOME (DTuple _) => HC n | _ => HU))
    | Int _ => HC "nat"
    | _ => HU
  fun expandAlias (h : hty) : hty =    (* TyStr = TypeFcn * ValEnv: the tuple it stands for *)
    case h of HC c => (case defOf c of SOME (DAlias a) => expandAlias a | _ => h) | _ => h
  fun mapKV (h : hty) : hty * hty =
    case h of
      HC c => (case defOf c of SOME (DMap (k, v)) => (expandAlias k, expandAlias v) | _ => (HU, HU))
    | _ => (HU, HU)
  fun setElem (h : hty) : hty =
    case h of
      HC c => (case defOf c of SOME (DSet a) => expandAlias a | SOME (DVec a) => expandAlias a | _ => HU)
    | HL a => expandAlias a
    | _ => HU
  fun isMapOrSet (h : hty) : bool =
    case h of
      HC c => (case defOf c of SOME (DMap _) => true | SOME (DSet _) => true | SOME (DVec _) => true | _ => false)
    | HL _ => true
    | _ => false
  (* the value class of a lookup X(key) by the key class and the class of X *)
  fun lookupVal (kcls : string, ecls : hty) : hty =
    case kcls of
      "VId" => HT [HC "TypeScheme", HC "IdStatus"] | "LongVId" => HT [HC "TypeScheme", HC "IdStatus"]
    | "TyCon" => HC "TyStr" | "LongTyCon" => HC "TyStr"
    | "StrId" => HC "Env" | "LongStrId" => HC "Env"
    | _ => HU

  (* ---------- the translation of terms ---------- *)
  fun coerce (expected : hty, actual : hty, s : string) : string =
    case (expected, actual) of
      (HC "TypeScheme", HC "Type") => "(scheme_of_Type " ^ s ^ ")"
    | (HC "TypeFcn", HC "TyName") => "(TypeFcn_of_TyName " ^ s ^ ")"
    | (HC "Type", HC "TyVar") => "(Type_tyvar " ^ s ^ ")"
    | (HC "LongVId", HC "VId") => "([], " ^ s ^ ")"
    | (HC "LongTyCon", HC "TyCon") => "([], " ^ s ^ ")"
    | (HC "LongStrId", HC "StrId") => "([], " ^ s ^ ")"
    | (HL e, HL a) => if e = a then s else (case coerce (e, a, "x") of "x" => s | body => "(MAP (\\x. " ^ body ^ ") " ^ s ^ ")")
    | _ => s
  fun known (h : hty) = (case h of HU => false | _ => true)
  fun pick (expected : hty, actual : hty) = if known actual then actual else expected

  fun tr (exp0 : hty, t : term) : string =
    let val exp = expandAlias exp0 in
    case t of
      Con (n, []) =>
        if isMeta t then coerce (exp, htyOfMeta (metaName t), varName (metaName t))
        else (case n of
                "<>" => "NONE"
              | "@exn" => "exn"
              | _ => (case constClass n of
                        SOME c => coerce (exp, HC c, ctorOfAlt (c, n))
                      | NONE => fail ("hol: no translation for the constant " ^ n)))
    | Con ("<>", [x]) => "(SOME " ^ tr ((case exp of HO h => h | _ => HU), x) ^ ")"
    | Con ("tuple", xs) =>
        let val cs = (case exp of HT cs => if List.length cs = List.length xs then cs else List.map (fn _ => HU) xs | _ => List.map (fn _ => HU) xs)
        in "(" ^ String.concatWith ", " (ListPair.map tr (cs, xs)) ^ ")" end
    | Map [] => (case exp of HC "Env" => "(Env [] [] [])" | HC "Type" => "(Type_rec [])" | _ => "[]")
    | Con ("@map", kvs) =>
        let val (k, v) = mapKV exp
            fun go (key :: value :: rest) = ("(" ^ tr (k, key) ^ ", " ^ tr (v, value) ^ ")") :: go rest | go _ = []
        in "[" ^ String.concatWith "; " (go kvs) ^ "]" end
    | Con ("@set", xs) => "[" ^ String.concatWith "; " (List.map (fn x => tr (setElem exp, x)) xs) ^ "]"
    | Con ("tys", xs) => "[" ^ String.concatWith "; " (List.map (fn x => tr ((case exp of HL a => a | _ => HU), x)) xs) ^ "]"
    | Con ("@+", [a, b]) =>
        let val ca = pick (exp, clsOf a) val cb = clsOf b
        in if isMapOrSet ca then "(plusMap " ^ tr (ca, a) ^ " " ^ tr (ca, b) ^ ")"
           else "(plus_" ^ clsName ca ^ "_" ^ clsName cb ^ " " ^ tr (ca, a) ^ " " ^ tr (cb, b) ^ ")"
        end
    | Con ("@(+)", [a, b]) =>
        let val ca = pick (exp, clsOf a) val cb = clsOf b
        in "(oplus_" ^ clsName ca ^ "_" ^ clsName cb ^ " " ^ tr (ca, a) ^ " " ^ tr (cb, b) ^ ")" end
    | Con ("@of", [Str comp, x]) =>
        let val cx = clsOf x in "(" ^ comp ^ "_of_" ^ clsName cx ^ " " ^ tr (cx, x) ^ ")" end
    | Con ("@lookup", [Str kcls, e, k]) =>
        let val ce = clsOf e in "(THE (lookup_" ^ kcls ^ "_" ^ clsName ce ^ " " ^ tr (ce, e) ^ " " ^ tr (HC kcls, k) ^ "))" end
    | Con ("@tynames", [x]) => let val cx = clsOf x in "(tynames_" ^ clsName cx ^ " " ^ tr (cx, x) ^ ")" end
    | Con ("@tyvars", [x]) => let val cx = clsOf x in "(tyvars_" ^ clsName cx ^ " " ^ tr (cx, x) ^ ")" end
    | Con ("@Dom", [m]) => "(Dom " ^ tr (clsOf m, m) ^ ")"
    | Con ("@Ran", [m]) => "(Ran " ^ tr (clsOf m, m) ^ ")"
    | Con ("@inter", [a, b]) => let val c = pick (exp, pick (clsOf a, clsOf b)) in "(interSet " ^ tr (c, a) ^ " " ^ tr (c, b) ^ ")" end
    | Con ("@union", [a, b]) => let val c = pick (exp, pick (clsOf a, clsOf b)) in "(unionSet " ^ tr (c, a) ^ " " ^ tr (c, b) ^ ")" end
    | Con ("@\\", [a, b]) => let val c = pick (exp, pick (clsOf a, clsOf b)) in "(diffSet " ^ tr (c, a) ^ " " ^ tr (c, b) ^ ")" end
    | Con ("@Clos_", [c, vb, ve]) => "(Clos_C_valbind " ^ tr (HC "Context", c) ^ " " ^ tr (HC "valbind", vb) ^ " " ^ tr (HC "ValEnv", ve) ^ ")"
    | Con ("@Clos", [ve]) => "(Clos_ValEnv " ^ tr (HC "ValEnv", ve) ^ ")"
    | Con ("@type", [s]) => "(type_of_scon " ^ tr (HC "SCon", s) ^ ")"
    | Con ("@arity", [x]) => "(arity " ^ tr (HC "TyName", x) ^ ")"
    | Con ("@tyapp", [tys, theta]) => "(apply_TypeFcn " ^ tr (HC "TypeFcn", theta) ^ " " ^ tr (HL (HC "Type"), tys) ^ ")"
    | Con (n, args) =>
        if List.exists (fn ch => ch = #"/") (String.explode n) then
          let val pr = prodOf n
              val cs = argClasses (#syms pr)
              val cs = if List.length cs = List.length args then cs else List.map (fn _ => HU) args
          in "(" ^ ctorOfProd pr ^ String.concat (ListPair.map (fn (c, a) => " " ^ tr (c, a)) (cs, args)) ^ ")" end
        else (case altOf n of
                SOME (c, cs) =>
                  let val cs = if List.length cs = List.length args then cs else List.map (fn _ => HU) args
                  in coerce (exp, HC c, "(" ^ ctorOfAlt (c, n) ^ String.concat (ListPair.map (fn (c', a) => " " ^ tr (c', a)) (cs, args)) ^ ")") end
              | NONE =>
                (case defOf n of
                   SOME (DTuple cs) =>
                     let val cs = if List.length cs = List.length args then cs else List.map (fn _ => HU) args
                     in "(" ^ n ^ String.concat (ListPair.map (fn (c', a) => " " ^ tr (c', a)) (cs, args)) ^ ")" end
                 | _ => fail ("hol: no translation for " ^ toString t)))
    | Str s => (case exp of HC c => if isLongClass c then "([], \"" ^ s ^ "\")" else "\"" ^ s ^ "\"" | _ => "\"" ^ s ^ "\"")
    | Int n => Int.toString n
    | _ => fail ("hol: no translation for " ^ toString t)
    end

  (* a side condition *)
  fun cond (c : term) : string =
    case c of
      Con ("@=", [Con ("@lookup", [Str kcls, e, k]), r]) =>
        let val ce = clsOf e
        in "(lookup_" ^ kcls ^ "_" ^ clsName ce ^ " " ^ tr (ce, e) ^ " " ^ tr (HC kcls, k) ^ " = SOME " ^ tr (lookupVal (kcls, ce), r) ^ ")" end
    | Con ("@=", [l, r]) => let val cl = pick (clsOf l, clsOf r) in "(" ^ tr (cl, l) ^ " = " ^ tr (cl, r) ^ ")" end
    | Con ("@<>", [l, r]) => let val cl = pick (clsOf l, clsOf r) in "(" ^ tr (cl, l) ^ " <> " ^ tr (cl, r) ^ ")" end
    | Con ("@notin", [x, Con ("@Dom", [m])]) =>
        let val cm = clsOf m val cx = clsOf x
        in case cm of
             HC "Context" => "(lookup_" ^ clsName cx ^ "_Context " ^ tr (cm, m) ^ " " ^ tr (cx, x) ^ " = NONE)"
           | HC "Env" => "(lookup_" ^ clsName cx ^ "_Env " ^ tr (cm, m) ^ " " ^ tr (cx, x) ^ " = NONE)"
           | _ => "(~MEM " ^ tr (cx, x) ^ " (Dom " ^ tr (cm, m) ^ "))"
        end
    | Con ("@notin", [x, s]) => "(~MEM " ^ tr (setElem (clsOf s), x) ^ " " ^ tr (clsOf s, s) ^ ")"
    | Con ("@in", [x, s]) => "(MEM " ^ tr (setElem (clsOf s), x) ^ " " ^ tr (clsOf s, s) ^ ")"
    | Con ("@subset", [a, b]) => let val cs = pick (clsOf a, clsOf b) in "(subsetSet " ^ tr (cs, a) ^ " " ^ tr (cs, b) ^ ")" end
    | Con ("@>", [sigma, tau]) => "(generalises " ^ tr (HC "TypeScheme", sigma) ^ " " ^ tr (HC "Type", tau) ^ ")"
    | Con ("@maximises", [te]) => "(maximises_TyEnv " ^ tr (HC "TyEnv", te) ^ ")"
    | Con ("@or", [a, b]) => "(" ^ cond a ^ " \\/ " ^ cond b ^ ")"
    | Con ("@not", [a]) => "(~" ^ cond a ^ ")"
    | Con ("@admits", [x]) => let val cx = clsOf x in "(admits_eq_" ^ clsName cx ^ " " ^ tr (cx, x) ^ ")" end
    | Con ("@implies", [a, b]) => "(" ^ cond a ^ " ==> " ^ cond b ^ ")"
    | Con ("@forall", [pat, set, body]) =>
        (* forall (t, VE') in Ran TE, phi: EVERY over the set; a pattern component whose class is a subclass of the
           element's (t a TyName where the type structure holds a TypeFcn) is bound by the coercion *)
        let val elem = (case set of
                          Con ("@Ran", [m]) => #2 (mapKV (clsOf m))
                        | Con ("@Dom", [m]) => #1 (mapKV (clsOf m))
                        | _ => setElem (clsOf set))
            val pats = (case pat of Con ("tuple", xs) => xs | x => [x])
            val elems = (case elem of HT cs => if List.length cs = List.length pats then cs else List.map (fn _ => HU) pats | h => [h])
            val binds = ListPair.map (fn (p, e) =>
                          let val m = metaName p val v = varName m val cp = htyOfMeta m
                              val bound = tyNameOf (clsName e) ^ "_"
                          in if known e andalso e <> cp andalso coerce (e, cp, v) <> v
                             then (bound, SOME ("!" ^ v ^ ". " ^ bound ^ " = " ^ coerce (e, cp, v) ^ " ==> "))
                             else (v, NONE)
                          end) (pats, elems)
            val lam = (case binds of [(v, _)] => v | _ => "(" ^ String.concatWith ", " (List.map #1 binds) ^ ")")
            val guards = String.concat (List.mapPartial #2 binds)
        in "(EVERY (\\" ^ lam ^ ". " ^ guards ^ cond body ^ ") " ^ tr (HU, set) ^ ")" end
    | Con ("@wellformed", [e]) => let val ce = clsOf e in "(wellformed_" ^ clsName ce ^ " " ^ tr (ce, e) ^ ")" end
    | Con ("@iterate", _) => fail "hol: an iterated side condition (rule 22) is not exported"
    | _ => fail ("hol: no translation for the side condition " ^ toString c)

  (* a judgement call: the relation applied to its inputs, the phrase and its outputs, in the declared classes *)
  fun jtypes (key : string) : hty list * hty * hty list =
    case P.findJudg key of
      SOME j => (List.map clsOf (#ins j), HC (#cls j), List.map clsOf (#outs j))
    | NONE => fail ("hol: no judgement " ^ key)
  fun call (c : jcall) : string =
    let val (ins, ph, outs) = jtypes (#key c)
        val _ = if isSome (#st c) then fail ("hol: a judgement with an explicit state is not exported (" ^ #key c ^ ")") else ()
        val _ = if #neg c then fail "hol: a negated premise (rule 187) is not exported" else ()
        val ins = if List.length ins = List.length (#ins c) then ins else List.map (fn _ => HU) (#ins c)
        val outs = if List.length outs = List.length (#outs c) then outs else List.map (fn _ => HU) (#outs c)
    in relName (#key c) ^ String.concat (ListPair.map (fn (h, t) => " " ^ tr (h, t)) (ins, #ins c)) ^
       " " ^ tr (ph, #phrase c) ^ String.concat (ListPair.map (fn (h, t) => " " ^ tr (h, t)) (outs, #outs c))
    end

  fun prem (p : prem) : string =
    case p of
      PJ {call = c, ...} => call c
    | PFam _ => fail "hol: an indexed family of premises (rule 46) is not exported"
    | PS {cond = c, ...} => cond c

  fun metasOfCond (c : term) : string list =    (* the pattern variables of a forall are bound inside its EVERY *)
    case c of
      Con ("@forall", [pat, set, body]) =>
        let val bound = metasOf pat in metasOf set @ List.filter (fn m => not (List.exists (fn b => b = m) bound)) (metasOfCond body) end
    | Con (_, args) => List.concat (List.map metasOfCond args)
    | _ => metasOf c
  fun metasOfRule (r : rule) : string list =
    let fun ofCall (c : jcall) = List.concat (List.map metasOf (#ins c)) @ metasOf (#phrase c) @ List.concat (List.map metasOf (#outs c))
        val ms = ofCall (#concl r) @ List.concat (List.map (fn PJ {call = c, ...} => ofCall c | PFam {call = c, ...} => ofCall c | PS {cond = c, ...} => metasOfCond c) (#prems r))
    in List.foldl (fn (m, acc) => if List.exists (fn x => x = m) acc then acc else acc @ [m]) [] ms end

  fun clause (r : rule) : string =
    let val vars = List.map varName (metasOfRule r)
        val vars = List.foldl (fn (v, acc) => if List.exists (fn x => x = v) acc then acc else acc @ [v]) [] vars
        val text = String.concatWith "\n" (List.map (fn l => "     " ^ l) (List.filter (fn l => not (String.isPrefix "----" l)) (#lines r)))
        val head = "  (* rule " ^ #label r ^ (if #inst r > 0 then "." ^ Int.toString (#inst r) else "") ^ " \"" ^ #name r ^ "\"" ^
                   (if #inst r > 0 then " (the options as instance " ^ Int.toString (#inst r) ^ ")" else "") ^ "\n" ^ text ^ " *)\n"
        val ps = List.map prem (#prems r)
        val concl = call (#concl r)
    in head ^ "  (!" ^ String.concatWith " " vars ^ ".\n" ^
       (if List.null ps then "" else "     " ^ String.concatWith " /\\\n     " ps ^ " ==>\n") ^
       "     " ^ concl ^ ")"
    end

  (* ---------- reachability ---------- *)
  fun addU (x, xs) = if List.exists (fn y => y = x) xs then xs else xs @ [x]
  fun classesOfHty (h : hty) : string list =
    case h of HC c => [c] | HT hs => List.concat (List.map classesOfHty hs) | HL a => classesOfHty a | HO a => classesOfHty a | HU => []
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
          | go (c :: rest, seen) = if List.exists (fn x => x = c) seen then go (rest, seen) else go (rest @ refsOfClass c, seen @ [c])
    in go (roots, []) end

  (* ---------- the object datatypes ---------- *)
  fun isDatatype (c : string) = (case defOf c of SOME (DAttr _) => true | SOME (DData _) => true | SOME (DTuple _) => true | _ => false)
  fun isAbbrev (c : string) = (case defOf c of SOME (DMap _) => true | SOME (DSet _) => true | SOME (DVec _) => true | SOME (DAlias _) => true | _ => false)
  (* datatype classes reachable from a datatype class through the abbreviations (not through other datatypes) *)
  fun directDeps (c : string) : string list =
    let fun go ([], seen, acc) = acc
          | go (x :: rest, seen, acc) =
              if List.exists (fn y => y = x) seen then go (rest, seen, acc)
              else if isDatatype x then go (rest, x :: seen, addU (x, acc))
              else go (rest @ refsOfClass x, x :: seen, acc)
    in go (refsOfClass c, [], []) end
  fun reach (c : string) : string list =
    let fun go ([], seen) = seen
          | go (x :: rest, seen) = if List.exists (fn y => y = x) seen then go (rest, seen) else go (rest @ directDeps x, seen @ [x])
    in go (directDeps c, []) end
  fun datatypeBlocks (classes : string list) : string list list =
    let val ds = List.filter isDatatype classes
        fun block c = List.filter (fn d => d = c orelse (List.exists (fn x => x = d) (reach c) andalso List.exists (fn x => x = c) (reach d))) ds
        val blocks = List.foldl (fn (c, acc) => if List.exists (fn b => List.exists (fn x => x = c) b) acc then acc else acc @ [block c]) [] ds
        fun external b = List.filter (fn d => not (List.exists (fn x => x = d) b)) (List.concat (List.map directDeps b))
        fun order ([], done) = done
          | order (pending, done) =
              (case List.find (fn b => List.all (fn d => List.exists (fn x => List.exists (fn y => y = d) x) done) (external b)) pending of
                 SOME b => order (List.filter (fn b' => b' <> b) pending, done @ [b])
               | NONE => done @ pending)
    in order (blocks, []) end
  fun objectLine (c : string) : string =    (* the spec's line, for the comment *)
    let val bodies = List.mapPartial (fn (k, body) => if k = "objects" then SOME body else NONE) (!P.textSections)
        val lines = List.concat (List.map (fn b => String.fields (fn ch => ch = #"\n") b) bodies)
    in case List.find (fn l => case P.lexLine l of (P.Id x, _) :: _ => x = c | _ => false) lines of
         SOME l => String.concatWith " " (String.tokens Char.isSpace l) | NONE => c
    end
  fun datatypeDecl (c : string) : string =
    case defOf c of
      SOME (DAttr attrs) => tyNameOf c ^ " = " ^ c ^ " atom" ^ String.concat (List.map (fn (_, h) => " " ^ holTy h) attrs)
    | SOME (DData alts) =>
        tyNameOf c ^ " =\n      " ^ String.concatWith "\n    | " (List.map (fn (h, args) => ctorOfAlt (c, h) ^ String.concat (List.map (fn a => " " ^ holTy a) args)) alts)
    | SOME (DTuple hs) => tyNameOf c ^ " = " ^ c ^ String.concat (List.map (fn h => " " ^ holTy h) hs)
    | _ => fail ("hol: not a datatype: " ^ c)
  fun attrDefs (c : string) : string =
    case defOf c of
      SOME (DAttr attrs) =>
        let val vars = "s" :: List.tabulate (List.length attrs, fn i => "a" ^ Int.toString i)
            val pat = "(" ^ c ^ " " ^ String.concatWith " " vars ^ ")"
        in "Definition stamp_def:\n  stamp " ^ pat ^ " = s\nEnd\n" ^
           String.concat (ListPair.map (fn ((a, _), i) => "Definition " ^ a ^ "_def:\n  " ^ a ^ " " ^ pat ^ " = a" ^ Int.toString i ^ "\nEnd\n") (attrs, List.tabulate (List.length attrs, fn i => i)))
        end
    | _ => ""

  (* ---------- the texts ---------- *)
  val preludeText = String.concatWith "\n" [
    "(* SpecPreludeScript.sml -- generated by runespec-proto --hol: the prelude of the HOL4 backend (D8).",
    "   Finite sets as lists (4.2 Fin A, equal up to order and repetition), finite maps as association lists",
    "   (A -fin-> B, the first entry of a key wins), atoms as numbers (D2: TyName, ExName and Addr are atoms",
    "   with a stamp; a type name carries its attributes beside the stamp, SpecObjScript). *)",
    "open HolKernel Parse boolLib bossLib;",
    "open listTheory optionTheory pairTheory stringTheory;",
    "",
    "val _ = new_theory \"SpecPrelude\";",
    "",
    "Type atom = ``:num``;",
    "",
    "(* ---- sets as lists ---- *)",
    "Definition insertSet_def:",
    "  insertSet x s = if MEM x s then s else x :: s",
    "End",
    "Definition unionSet_def:",
    "  unionSet s t = FOLDL (\\acc x. insertSet x acc) t s",
    "End",
    "Definition interSet_def:",
    "  interSet s t = FILTER (\\x. MEM x t) s",
    "End",
    "Definition diffSet_def:",
    "  diffSet s t = FILTER (\\x. ~MEM x t) s",
    "End",
    "Definition subsetSet_def:",
    "  subsetSet s t <=> EVERY (\\x. MEM x t) s",
    "End",
    "Definition setOfList_def:",
    "  setOfList xs = FOLDL (\\acc x. insertSet x acc) [] xs",
    "End",
    "",
    "(* ---- finite maps as association lists (4.2) ---- *)",
    "Definition lookupMap_def:",
    "  lookupMap [] k = NONE /\\",
    "  lookupMap ((k', v) :: rest) k = (if k = k' then SOME v else lookupMap rest k)",
    "End",
    "Definition Dom_def:",
    "  Dom m = MAP FST m",
    "End",
    "Definition Ran_def:",
    "  Ran m = MAP SND m",
    "End",
    "(* f + g, f modified by g: Dom (f + g) = Dom f union Dom g, (f + g)(a) = g(a) if a in Dom g, f(a) otherwise *)",
    "Definition plusMap_def:",
    "  plusMap f g = g ++ FILTER (\\(k, v). ~MEM k (MAP FST g)) f",
    "End",
    "",
    "val _ = export_theory();",
    ""]

  (* the operations of 4.2-4.9 the static Core rules use: one definition per define, the body as the book's
     `where` text says, over the generated constructors (Type_tyvar, Type_rec, Type_arrow, Type_con,
     TypeScheme_forall, TypeFcn_Lambda, IdStatus_c/e/v, Env, Context, TyName and the phrase constructors) *)
  val opsText = String.concatWith "\n" [
    "(* ---- the builtins of the define section this prelude leaves uninterpreted (D8): ----",
    "     type(scon)  the type of a special constant (4.1; Appendix E overloads it)",
    "     exn         the type name exn of the initial basis (Appendix C)",
    "     ref         the type name ref of the initial basis (4.4: (tau) ref admits equality) *)",
    "val _ = new_constant (\"type_of_scon\", ``:scon -> semtype``);",
    "val _ = new_constant (\"exn\", ``:semtype``);",
    "val _ = new_constant (\"tyname_ref\", ``:tyname``);",
    "",
    "(* ---- 4.3 projection, injection and modification ---- *)",
    "Definition T_of_Context_def:",
    "  T_of_Context (Context T_ U E) = T_",
    "End",
    "Definition U_of_Context_def:",
    "  U_of_Context (Context T_ U E) = U",
    "End",
    "Definition E_of_Context_def:",
    "  E_of_Context (Context T_ U E) = E",
    "End",
    "Definition SE_of_Env_def:",
    "  SE_of_Env (Env SE TE VE) = SE",
    "End",
    "Definition TE_of_Env_def:",
    "  TE_of_Env (Env SE TE VE) = TE",
    "End",
    "Definition VE_of_Env_def:",
    "  VE_of_Env (Env SE TE VE) = VE",
    "End",
    "Definition scheme_of_Type_def:",
    "  scheme_of_Type tau = TypeScheme_forall [] tau",
    "End   (* 4.5: tau is forall (). tau *)",
    "Definition same_tyname_def:",
    "  same_tyname t t' <=> stamp t = stamp t'",
    "End   (* a name is its stamp; the attributes ride along *)",
    "",
    "(* lookup: E(strid1.....stridk.vid) = (VE of (SE of ... (SE of E)(strid1) ...)(stridk))(vid); C(x) = (E of C)(x) *)",
    "Definition lookup_strpath_def:",
    "  lookup_strpath E [] = SOME E /\\",
    "  lookup_strpath E (strid :: path) =",
    "    (case lookupMap (SE_of_Env E) strid of NONE => NONE | SOME E' => lookup_strpath E' path)",
    "End",
    "Definition lookup_LongVId_Env_def:",
    "  lookup_LongVId_Env E (path, vid) =",
    "    (case lookup_strpath E path of NONE => NONE | SOME E' => lookupMap (VE_of_Env E') vid)",
    "End",
    "Definition lookup_LongVId_Context_def:",
    "  lookup_LongVId_Context C_ lv = lookup_LongVId_Env (E_of_Context C_) lv",
    "End",
    "Definition lookup_VId_Context_def:",
    "  lookup_VId_Context C_ vid = lookupMap (VE_of_Env (E_of_Context C_)) vid",
    "End",
    "Definition lookup_LongTyCon_Context_def:",
    "  lookup_LongTyCon_Context C_ (path, tycon) =",
    "    (case lookup_strpath (E_of_Context C_) path of NONE => NONE | SOME E' => lookupMap (TE_of_Env E') tycon)",
    "End",
    "",
    "(* ---- 4.2 tyvars A, tynames A: the type variables and type names free in A (forall and Lambda bind) ---- *)",
    "Definition tyvars_Type_def:",
    "  tyvars_Type (Type_tyvar a) = [a] /\\",
    "  tyvars_Type (Type_rec []) = [] /\\",
    "  tyvars_Type (Type_rec ((lab, tau) :: row)) = unionSet (tyvars_Type tau) (tyvars_Type (Type_rec row)) /\\",
    "  tyvars_Type (Type_arrow tau tau') = unionSet (tyvars_Type tau) (tyvars_Type tau') /\\",
    "  tyvars_Type (Type_con [] t) = [] /\\",
    "  tyvars_Type (Type_con (tau :: taus) t) = unionSet (tyvars_Type tau) (tyvars_Type (Type_con taus t))",
    "End",
    "Definition tynames_Type_def:",
    "  tynames_Type (Type_tyvar a) = [] /\\",
    "  tynames_Type (Type_rec []) = [] /\\",
    "  tynames_Type (Type_rec ((lab, tau) :: row)) = unionSet (tynames_Type tau) (tynames_Type (Type_rec row)) /\\",
    "  tynames_Type (Type_arrow tau tau') = unionSet (tynames_Type tau) (tynames_Type tau') /\\",
    "  tynames_Type (Type_con [] t) = [t] /\\",
    "  tynames_Type (Type_con (tau :: taus) t) = unionSet (tynames_Type tau) (tynames_Type (Type_con taus t))",
    "End",
    "Definition tyvars_TypeScheme_def:",
    "  tyvars_TypeScheme (TypeScheme_forall alphas tau) = diffSet (tyvars_Type tau) alphas",
    "End",
    "Definition tynames_TypeScheme_def:",
    "  tynames_TypeScheme (TypeScheme_forall alphas tau) = tynames_Type tau",
    "End",
    "Definition tyvars_TypeFcn_def:",
    "  tyvars_TypeFcn (TypeFcn_Lambda alphas tau) = diffSet (tyvars_Type tau) alphas",
    "End",
    "Definition tynames_TypeFcn_def:",
    "  tynames_TypeFcn (TypeFcn_Lambda alphas tau) = tynames_Type tau",
    "End",
    "Definition tyvars_ValEnv_def:",
    "  tyvars_ValEnv [] = [] /\\",
    "  tyvars_ValEnv ((vid, (sigma, is)) :: rest) = unionSet (tyvars_TypeScheme sigma) (tyvars_ValEnv rest)",
    "End",
    "Definition tynames_ValEnv_def:",
    "  tynames_ValEnv [] = [] /\\",
    "  tynames_ValEnv ((vid, (sigma, is)) :: rest) = unionSet (tynames_TypeScheme sigma) (tynames_ValEnv rest)",
    "End",
    "Definition tyvars_TyEnv_def:",
    "  tyvars_TyEnv [] = [] /\\",
    "  tyvars_TyEnv ((tycon, (theta, VE)) :: rest) = unionSet (unionSet (tyvars_TypeFcn theta) (tyvars_ValEnv VE)) (tyvars_TyEnv rest)",
    "End",
    "Definition tynames_TyEnv_def:",
    "  tynames_TyEnv [] = [] /\\",
    "  tynames_TyEnv ((tycon, (theta, VE)) :: rest) = unionSet (unionSet (tynames_TypeFcn theta) (tynames_ValEnv VE)) (tynames_TyEnv rest)",
    "End",
    "Definition tyvars_Env_def:",
    "  tyvars_Env (Env [] TE VE) = unionSet (tyvars_TyEnv TE) (tyvars_ValEnv VE) /\\",
    "  tyvars_Env (Env ((strid, E) :: SE) TE VE) = unionSet (tyvars_Env E) (tyvars_Env (Env SE TE VE))",
    "End",
    "Definition tynames_Env_def:",
    "  tynames_Env (Env [] TE VE) = unionSet (tynames_TyEnv TE) (tynames_ValEnv VE) /\\",
    "  tynames_Env (Env ((strid, E) :: SE) TE VE) = unionSet (tynames_Env E) (tynames_Env (Env SE TE VE))",
    "End",
    "Definition tyvars_Context_def:",
    "  tyvars_Context (Context T_ U E) = unionSet U (tyvars_Env E)",
    "End",
    "Definition tynames_Context_def:",
    "  tynames_Context (Context T_ U E) = unionSet T_ (tynames_Env E)",
    "End",
    "Definition tyvars_tyvarseq_def:",
    "  tyvars_tyvarseq tyvarseq = setOfList tyvarseq",
    "End",
    "",
    "(* ---- 4.3 modification: E + VE, C + U, C + VE, C (+) TE, C (+) E (the empty components implicit) ---- *)",
    "Definition plus_Env_Env_def:",
    "  plus_Env_Env (Env SE TE VE) (Env SE' TE' VE') = Env (plusMap SE SE') (plusMap TE TE') (plusMap VE VE')",
    "End",
    "Definition plus_Env_ValEnv_def:",
    "  plus_Env_ValEnv E VE = plus_Env_Env E (Env [] [] VE)",
    "End",
    "Definition plus_Context_ValEnv_def:",
    "  plus_Context_ValEnv (Context T_ U E) VE = Context T_ U (plus_Env_ValEnv E VE)",
    "End",
    "Definition plus_Context_TyVarSet_def:",
    "  plus_Context_TyVarSet (Context T_ U E) U' = Context T_ (unionSet U U') E",
    "End",
    "Definition oplus_Context_Env_def:   (* C (+) E = C + (tynames E, E) *)",
    "  oplus_Context_Env (Context T_ U E) E' = Context (unionSet T_ (tynames_Env E')) U (plus_Env_Env E E')",
    "End",
    "Definition oplus_Context_TyEnv_def:",
    "  oplus_Context_TyEnv C_ TE = oplus_Context_Env C_ (Env [] TE [])",
    "End",
    "Definition oplus_Context_ValEnvTyEnv_def:",
    "  oplus_Context_ValEnvTyEnv C_ (VE, TE) = oplus_Context_Env C_ (Env [] TE VE)",
    "End",
    "",
    "(* ---- 4.4 equality types, type functions, substitution ---- *)",
    "Definition tyvar_admits_eq_def:   (* an equality type variable starts with two primes (2.4) *)",
    "  tyvar_admits_eq a <=> TAKE 2 a = \"''\"",
    "End",
    "Definition eq_tyvar_def:   (* the equality version of a type variable *)",
    "  eq_tyvar a = if tyvar_admits_eq a then a else STRCAT \"'\" a",
    "End",
    "Definition admits_eq_Type_def:",
    "  (admits_eq_Type (Type_tyvar a) <=> tyvar_admits_eq a) /\\",
    "  (admits_eq_Type (Type_rec []) <=> T) /\\",
    "  (admits_eq_Type (Type_rec ((lab, tau) :: row)) <=> admits_eq_Type tau /\\ admits_eq_Type (Type_rec row)) /\\",
    "  (admits_eq_Type (Type_arrow tau tau') <=> F) /\\",
    "  (admits_eq_Type (Type_con [] t) <=> equality t) /\\",
    "  (admits_eq_Type (Type_con (tau :: taus) t) <=>",
    "     same_tyname t tyname_ref \\/ (admits_eq_Type tau /\\ admits_eq_Type (Type_con taus t)))",
    "End",
    "Definition subst_Type_def:   (* tau{tau^(k)/alpha^(k)} *)",
    "  subst_Type sub (Type_tyvar a) = (case lookupMap sub a of NONE => Type_tyvar a | SOME tau => tau) /\\",
    "  subst_Type sub (Type_rec []) = Type_rec [] /\\",
    "  subst_Type sub (Type_rec ((lab, tau) :: row)) =",
    "    (case subst_Type sub (Type_rec row) of Type_rec row' => Type_rec ((lab, subst_Type sub tau) :: row') | other => other) /\\",
    "  subst_Type sub (Type_arrow tau tau') = Type_arrow (subst_Type sub tau) (subst_Type sub tau') /\\",
    "  subst_Type sub (Type_con [] t) = Type_con [] t /\\",
    "  subst_Type sub (Type_con (tau :: taus) t) =",
    "    (case subst_Type sub (Type_con taus t) of Type_con taus' t' => Type_con (subst_Type sub tau :: taus') t' | other => other)",
    "End",
    "Definition map_tynames_Type_def:   (* f applied to every type name of tau *)",
    "  map_tynames_Type f (Type_tyvar a) = Type_tyvar a /\\",
    "  map_tynames_Type f (Type_rec []) = Type_rec [] /\\",
    "  map_tynames_Type f (Type_rec ((lab, tau) :: row)) =",
    "    (case map_tynames_Type f (Type_rec row) of Type_rec row' => Type_rec ((lab, map_tynames_Type f tau) :: row') | other => other) /\\",
    "  map_tynames_Type f (Type_arrow tau tau') = Type_arrow (map_tynames_Type f tau) (map_tynames_Type f tau') /\\",
    "  map_tynames_Type f (Type_con [] t) = Type_con [] (f t) /\\",
    "  map_tynames_Type f (Type_con (tau :: taus) t) =",
    "    (case map_tynames_Type f (Type_con taus t) of Type_con taus' t' => Type_con (map_tynames_Type f tau :: taus') t' | other => other)",
    "End",
    "Definition admits_eq_TypeFcn_def:   (* Lambda alpha^(k). tau admits equality iff tau does when the alpha are chosen to *)",
    "  admits_eq_TypeFcn (TypeFcn_Lambda alphas tau) <=>",
    "    admits_eq_Type (subst_Type (ZIP (alphas, MAP (\\a. Type_tyvar (eq_tyvar a)) alphas)) tau)",
    "End",
    "Definition TypeFcn_of_TyName_def:   (* t = Lambda alpha^(k). alpha^(k) t, arity t = k *)",
    "  TypeFcn_of_TyName t =",
    "    let alphas = GENLIST (\\i. STRCAT \"'\" (num_to_dec_string i)) (arity t)",
    "    in TypeFcn_Lambda alphas (Type_con (MAP Type_tyvar alphas) t)",
    "End",
    "Definition apply_TypeFcn_def:   (* tau^(k) (Lambda alpha^(k). tau') = tau'{tau^(k)/alpha^(k)} *)",
    "  apply_TypeFcn (TypeFcn_Lambda alphas tau) taus = subst_Type (ZIP (alphas, taus)) tau",
    "End",
    "",
    "(* ---- 4.5 sigma > tau': tau' = tau{tau^(k)/alpha^(k)} for some tau^(k), each admitting equality if its alpha does ---- *)",
    "Definition generalises_def:",
    "  generalises (TypeScheme_forall alphas tau) tau' <=>",
    "    ?taus. LENGTH taus = LENGTH alphas /\\ tau' = subst_Type (ZIP (alphas, taus)) tau /\\",
    "           EVERY (\\(a, u). tyvar_admits_eq a ==> admits_eq_Type u) (ZIP (alphas, taus))",
    "End",
    "",
    "(* ---- 4.7 non-expansive expressions: nexp ::= scon | <op> longvid | { <nexprow> } | ( nexp ) | conexp nexp",
    "        | nexp : ty | fn match;  conexp ::= ( conexp <: ty> ) | <op> longvid, longvid <> ref, is of C(longvid) in {c, e} ---- *)",
    "Inductive nonexpansive:",
    "  (!C_ scon. nonexpansive_atexp C_ (Atexp_scon scon)) /\\",
    "  (!C_ longvid. nonexpansive_atexp C_ (Atexp_longvid longvid)) /\\",
    "  (!C_. nonexpansive_atexp C_ (Atexp_lb_exprow_rb NONE)) /\\",
    "  (!C_ exprow. nonexpansive_exprow C_ exprow ==> nonexpansive_atexp C_ (Atexp_lb_exprow_rb (SOME exprow))) /\\",
    "  (!C_ exp. nonexpansive C_ exp ==> nonexpansive_atexp C_ (Atexp_lp_exp_rp exp)) /\\",
    "  (!C_ lab exp. nonexpansive C_ exp ==> nonexpansive_exprow C_ (Exprow_lab_eq_exp_comma_exprow lab exp NONE)) /\\",
    "  (!C_ lab exp exprow. nonexpansive C_ exp /\\ nonexpansive_exprow C_ exprow ==>",
    "     nonexpansive_exprow C_ (Exprow_lab_eq_exp_comma_exprow lab exp (SOME exprow))) /\\",
    "  (!C_ atexp. nonexpansive_atexp C_ atexp ==> nonexpansive C_ (Exp_atexp atexp)) /\\",
    "  (!C_ exp atexp. conexp C_ exp /\\ nonexpansive_atexp C_ atexp ==> nonexpansive C_ (Exp_exp_atexp exp atexp)) /\\",
    "  (!C_ exp ty. nonexpansive C_ exp ==> nonexpansive C_ (Exp_exp_colon_ty exp ty)) /\\",
    "  (!C_ match. nonexpansive C_ (Exp_fn_match match)) /\\",
    "  (!C_ longvid sigma is. longvid <> ([], \"ref\") /\\ lookup_LongVId_Context C_ longvid = SOME (sigma, is) /\\ is <> IdStatus_v ==>",
    "     conexp C_ (Exp_atexp (Atexp_longvid longvid))) /\\",
    "  (!C_ exp. conexp C_ exp ==> conexp C_ (Exp_atexp (Atexp_lp_exp_rp exp))) /\\",
    "  (!C_ exp ty. conexp C_ exp ==> conexp C_ (Exp_atexp (Atexp_lp_exp_rp (Exp_exp_colon_ty exp ty))))",
    "End",
    "",
    "(* ---- 4.8 closure: Clos_A tau, Clos VE, Clos_{C,valbind} VE ---- *)",
    "Definition clos_scheme_def:   (* Clos_A tau = forall alpha^(k). tau, alpha^(k) = tyvars tau \\ tyvars A, over the scheme's body *)",
    "  clos_scheme U (TypeScheme_forall alphas tau) = TypeScheme_forall (diffSet (tyvars_Type tau) U) tau",
    "End",
    "Definition Clos_ValEnv_def:   (* the total closure *)",
    "  Clos_ValEnv VE = MAP (\\(vid, (sigma, is)). (vid, (clos_scheme [] sigma, is))) VE",
    "End",
    "Inductive pat_binds:   (* the variables a pattern binds (the vids it mentions; a constructor is not in VE anyway) *)",
    "  (!vid. pat_binds_atpat (Atpat_longvid ([], vid)) vid) /\\",
    "  (!patrow vid. pat_binds_patrow patrow vid ==> pat_binds_atpat (Atpat_lb_patrow_rb (SOME patrow)) vid) /\\",
    "  (!pat vid. pat_binds pat vid ==> pat_binds_atpat (Atpat_lp_pat_rp pat) vid) /\\",
    "  (!lab pat patrow vid. pat_binds pat vid ==> pat_binds_patrow (Patrow_lab_eq_pat_comma_patrow lab pat patrow) vid) /\\",
    "  (!lab pat patrow vid. pat_binds_patrow patrow vid ==> pat_binds_patrow (Patrow_lab_eq_pat_comma_patrow lab pat (SOME patrow)) vid) /\\",
    "  (!atpat vid. pat_binds_atpat atpat vid ==> pat_binds (Pat_atpat atpat) vid) /\\",
    "  (!longvid atpat vid. pat_binds_atpat atpat vid ==> pat_binds (Pat_longvid_atpat longvid atpat) vid) /\\",
    "  (!pat1 v pat2 vid. pat_binds pat1 vid ==> pat_binds (Pat_pat_vid_pat pat1 v pat2) vid) /\\",
    "  (!pat1 v pat2 vid. pat_binds pat2 vid ==> pat_binds (Pat_pat_vid_pat pat1 v pat2) vid) /\\",
    "  (!pat ty vid. pat_binds pat vid ==> pat_binds (Pat_pat_colon_ty pat ty) vid) /\\",
    "  (!vid ty pat. pat_binds (Pat_vid_colon_ty_as_pat vid ty pat) vid) /\\",
    "  (!v ty pat vid. pat_binds pat vid ==> pat_binds (Pat_vid_colon_ty_as_pat v ty pat) vid)",
    "End",
    "Inductive binds_exp:   (* the exp binding vid in valbind *)",
    "  (!pat exp rest vid. pat_binds pat vid ==> binds_exp (Valbind_pat_eq_exp_and_valbind pat exp rest) vid exp) /\\",
    "  (!pat exp rest vid e. ~pat_binds pat vid /\\ binds_exp rest vid e ==> binds_exp (Valbind_pat_eq_exp_and_valbind pat exp (SOME rest)) vid e) /\\",
    "  (!valbind vid e. binds_exp valbind vid e ==> binds_exp (Valbind_rec_valbind valbind) vid e)",
    "End",
    "Definition Clos_C_valbind_def:   (* generalise iff the exp binding vid is non-expansive in C *)",
    "  Clos_C_valbind C_ valbind VE =",
    "    MAP (\\(vid, (sigma, is)).",
    "           (vid, ((if ?e. binds_exp valbind vid e /\\ nonexpansive C_ e then clos_scheme (tyvars_Context C_) sigma else sigma), is))) VE",
    "End",
    "",
    "(* ---- 4.9 type structures: (t, VE) respects equality; TE maximises equality ---- *)",
    "Definition respects_entry_def:   (* for VE(vid) = (forall alpha^(k). tau -> alpha^(k) t, is), Lambda alpha^(k). tau admits equality *)",
    "  respects_entry t (TypeScheme_forall alphas body) <=>",
    "    case body of",
    "      Type_arrow tau (Type_con taus t') =>",
    "        (if same_tyname t t' /\\ taus = MAP Type_tyvar alphas then admits_eq_TypeFcn (TypeFcn_Lambda alphas tau) else T)",
    "    | _ => T",
    "End",
    "Definition respects_TyStr_def:   (* t admits equality implies t = ref or every constructor respects it *)",
    "  respects_TyStr (theta, VE) <=>",
    "    case theta of",
    "      TypeFcn_Lambda alphas (Type_con taus t) =>",
    "        (if taus = MAP Type_tyvar alphas then",
    "           ~equality t \\/ same_tyname t tyname_ref \\/ EVERY (\\(vid, (sigma, is)). respects_entry t sigma) VE",
    "         else T)",
    "    | _ => T",
    "End",
    "Definition respects_TyEnv_def:",
    "  respects_TyEnv TE <=> EVERY (\\(tycon, tystr). respects_TyStr tystr) TE",
    "End",
    "Definition names_of_TyEnv_def:   (* the t with (t, VE) in TE, VE <> {} *)",
    "  names_of_TyEnv TE =",
    "    FLAT (MAP (\\(tycon, (theta, VE)). case theta of TypeFcn_Lambda alphas (Type_con taus t) => (if VE = [] then [] else [t]) | _ => []) TE)",
    "End",
    "Definition set_equality_def:   (* the names ns given the equality attribute, the other attributes unchanged *)",
    "  set_equality ns (TyName s k e) = TyName s k (if EXISTS (same_tyname (TyName s k e)) ns then T else e)",
    "End",
    "Definition with_equality_def:   (* TE with the names ns admitting equality, throughout *)",
    "  with_equality ns TE =",
    "    MAP (\\(tycon, (theta, VE)).",
    "           (tycon, ((case theta of TypeFcn_Lambda alphas tau => TypeFcn_Lambda alphas (map_tynames_Type (set_equality ns) tau)),",
    "                    MAP (\\(vid, (sigma, is)). (vid, ((case sigma of TypeScheme_forall alphas tau => TypeScheme_forall alphas (map_tynames_Type (set_equality ns) tau)), is))) VE))) TE",
    "End",
    "Definition maximises_TyEnv_def:   (* TE respects equality and no larger set of its names admitting equality leaves it respecting *)",
    "  maximises_TyEnv TE <=>",
    "    respects_TyEnv TE /\\",
    "    !ns. ns <> [] /\\ EVERY (\\t. MEM t (names_of_TyEnv TE) /\\ ~equality t) ns ==> ~respects_TyEnv (with_equality ns TE)",
    "End",
    ""]

  (* ---------- the export ---------- *)
  fun writeFile (path : string, text : string) =
    let val out = TextIO.openOut path in TextIO.output (out, text); TextIO.closeOut out end

  fun parseRuleSet (s : string) : int list =
    List.concat (List.map (fn part =>
      case String.fields (fn c => c = #"-") part of
        [a] => [valOf (Int.fromString a)]
      | [a, b] => let val (lo, hi) = (valOf (Int.fromString a), valOf (Int.fromString b)) in List.tabulate (hi - lo + 1, fn i => lo + i) end
      | _ => fail ("hol: cannot read the rule set " ^ s)) (String.fields (fn c => c = #",") s))
    handle Option => fail ("hol: cannot read the rule set " ^ s)

  fun export (ruleSet : string, dir : string) : string =
    let
      val numbers = parseRuleSet ruleSet
      val chosen = List.filter (fn r => List.exists (fn n => n = #number r) numbers) (!P.rules)
      val _ = if List.null chosen then fail "hol: no rule of the set is loaded" else ()
      val _ = List.app (fn r => if #sem r <> "static" then fail ("hol: rule " ^ #label r ^ " is a " ^ #sem r ^ " rule: the state and exception conventions are exported as M9 decides") else ()) chosen
      val _ = parseObjects ()
      (* the judgements: defined by a chosen rule, or referenced by one *)
      val defined = List.foldl (fn (r, acc) => addU (#key (#concl r), acc)) [] chosen
      val referenced = List.foldl (fn (r, acc) => List.foldl (fn (p, a) => case p of PJ {call, ...} => addU (#key call, a) | PFam {call, ...} => addU (#key call, a) | _ => a) acc (#prems r)) [] chosen
      val parameters = List.filter (fn k => not (List.exists (fn d => d = k) defined)) referenced
      val keys = defined @ parameters
      (* the classes: the judgements' declared objects, the context, the phrase classes and their closure *)
      val roots = List.concat (List.map (fn k => let val (ins, ph, outs) = jtypes k in List.concat (List.map classesOfHty (ins @ [ph] @ outs)) end) keys)
      val roots = roots @ ["Context"] @ List.concat (List.map (fn r => List.map (fn m => case htyOfMeta m of HC c => c | HL (HC c) => c | _ => "") (metasOfRule r)) chosen)
      val classes = closure (List.filter (fn c => c <> "" andalso c <> "nat" andalso c <> "bool") roots)
      val objectClasses = List.filter (fn c => not (isPhrase c) andalso not (isXseq c) andalso not (P.isIdClass c) andalso c <> "SCon" andalso c <> "Digit" andalso isSome (defOf c)) classes
      val phraseClasses = List.filter isPhrase classes
      val idClasses = List.filter (fn c => P.isIdClass c orelse c = "SCon") classes
      val blocks = datatypeBlocks objectClasses
      (* ---- SpecObjScript.sml ---- *)
      val objHeader = String.concatWith "\n" [
        "(* SpecObjScript.sml -- generated by runespec-proto --hol from " ^ String.concatWith " " (!P.files) ^ ":",
        "   the semantic objects of the `objects` section the chosen rules reach (" ^ String.concatWith ", " objectClasses ^ "),",
        "   the phrase classes of the grammar they reach (" ^ String.concatWith ", " phraseClasses ^ "),",
        "   then the operations of 4.2-4.9 those rules use, one definition per define, the body as the book's `where`",
        "   text says.  Identifiers are strings; a long identifier is its structure path and its identifier; a special",
        "   constant is its kind and its text; an Xseq is a list.  A constructor of an object datatype is Class_head",
        "   (the engine's head), of a phrase datatype Class_symbols (the production's symbols spelt out, an option",
        "   as an option). *)",
        "open HolKernel Parse boolLib bossLib;",
        "open listTheory optionTheory pairTheory stringTheory ASCIInumbersTheory;",
        "open SpecPreludeTheory;",
        "",
        "val _ = new_theory \"SpecObj\";",
        ""]
      val idDecls = String.concat (List.map (fn c =>
                      "Type " ^ tyNameOf c ^ " = ``:" ^ holTy (HC c) ^ "``;\n") idClasses)
      val objDecls = String.concat (List.map (fn b =>
                      String.concat (List.map (fn c => "(* " ^ objectLine c ^ " *)\n") b) ^
                      "Datatype:\n  " ^ String.concatWith "\n  ;\n  " (List.map datatypeDecl b) ^ "\nEnd\n" ^
                      String.concat (List.map attrDefs b) ^ "\n") blocks)
      val abbrevs = List.filter isAbbrev objectClasses
      val abbrevDecls = String.concat (List.map (fn c => "(* " ^ objectLine c ^ " *)\nType " ^ tyNameOf c ^ " = ``:" ^ holTy (HC c) ^ "``;\n") abbrevs)
      val phraseDecl =
        "(* the grammar (2.8, Figures 3 and 4) *)\nDatatype:\n  " ^
        String.concatWith "\n  ;\n  " (List.map (fn c =>
          c ^ " =\n      " ^ String.concatWith "\n    | " (List.map (fn pr =>
            ctorOfProd pr ^ String.concat (List.map (fn h => " " ^ holTy h) (argClasses (#syms pr))) ^
            (if #title pr = "" then "" else "   (* " ^ #title pr ^ " *)")) (List.filter (fn pr => #cls pr = c) (!P.prods)))) phraseClasses) ^
        "\nEnd\n" ^
        String.concat (List.map (fn c => "Type " ^ c ^ " = ``:" ^ holTy (HC c) ^ "``;\n") (List.filter isXseq classes)) ^ "\n"
      val objText = objHeader ^ "(* the identifier classes (2.4) *)\n" ^ idDecls ^ "\n" ^ objDecls ^ abbrevDecls ^ "\n" ^ phraseDecl ^ opsText ^ "\nval _ = export_theory();\n"
      (* ---- SpecRulesScript.sml ---- *)
      fun jtype (k : string) =
        let val (ins, ph, outs) = jtypes k
        in String.concatWith " -> " (List.map holTyNamed (ins @ [ph] @ outs)) ^ " -> bool" end
      val rulesHeader = String.concatWith "\n" [
        "(* SpecRulesScript.sml -- generated by runespec-proto --hol " ^ ruleSet ^ " from " ^ String.concatWith " " (!P.files) ^ ":",
        "   the rule instances of rules " ^ ruleSet ^ " (" ^ Int.toString (List.length chosen) ^ " instances after option expansion) as the",
        "   constructors of one inductive definition over the datatypes of SpecObjScript.  A judgement premise is",
        "   the relation applied to its inputs, the phrase and its outputs; a side condition is a HOL term over the",
        "   operations of SpecObjScript; the book's text of each rule is the comment above its clause.  Modes,",
        "   readings and the premise kinds (generator, fresh, recursive, after) are not exported: a prover sees the",
        "   rule as the book writes it (D8).",
        "   The relations defined: " ^ String.concatWith ", " (List.map relName defined) ^ ".",
        "   The judgements referenced by a premise whose rules are not among the chosen are parameters",
        "   (new_constant): " ^ (if List.null parameters then "none" else String.concatWith ", " (List.map relName parameters)) ^ ".",
        "   The builtins left uninterpreted are SpecObjScript's: type_of_scon, exn, tyname_ref. *)",
        "open HolKernel Parse boolLib bossLib;",
        "open listTheory optionTheory pairTheory stringTheory;",
        "open SpecPreludeTheory SpecObjTheory;",
        "",
        "val _ = new_theory \"SpecRules\";",
        ""]
      val paramDecls = String.concat (List.map (fn k => "val _ = new_constant (\"" ^ relName k ^ "\", ``:" ^ jtype k ^ "``);   (* " ^ k ^ ", no rule chosen *)\n") parameters)
      val clauses = List.map clause chosen
      val inductive = "Inductive elab:\n" ^ String.concatWith " /\\\n\n" clauses ^ "\nEnd\n"
      val rulesText = rulesHeader ^ paramDecls ^ "\n" ^ inductive ^ "\nval _ = export_theory();\n"
      val _ = (OS.FileSys.mkDir dir handle OS.SysErr _ => ())
      val _ = writeFile (dir ^ "/SpecPreludeScript.sml", preludeText)
      val _ = writeFile (dir ^ "/SpecObjScript.sml", objText)
      val _ = writeFile (dir ^ "/SpecRulesScript.sml", rulesText)
    in
      "hol: " ^ Int.toString (List.length chosen) ^ " instances of " ^ Int.toString (List.length numbers) ^ " rules; " ^
      Int.toString (List.length defined) ^ " relations, " ^ Int.toString (List.length parameters) ^ " parameters; " ^
      Int.toString (List.length objectClasses) ^ " object classes (" ^ Int.toString (List.length blocks) ^ " datatype blocks), " ^
      Int.toString (List.length phraseClasses) ^ " phrase classes, " ^ Int.toString (List.length idClasses) ^ " identifier classes; written to " ^ dir
    end
end
