(* pir.sml -- the prover-independent form of the export (D8 of docs/plans/specification.md, M9) and its four
   printers.  prover.sml turns the loaded specification (the objects, the grammar, the operations and every rule
   instance with the two conventions of 6.7 expanded) into the declarations below; a printer writes them in one
   prover's idiom, with the name table of spec/provers/README.md: HOL4 (Trindemossen), Rocq (9.3), Lean 4 and
   Isabelle/HOL.  What differs per prover is syntax, the base-type names, which conditions are propositions and
   which booleans (Rocq and Lean distinguish them: a boolean operation in a premise is lifted with `= true`; a
   predicate that quantifies is a Prop), the binders of a clause (quantified and annotated in Rocq and Lean, left
   to HOL4 and Isabelle), and the shape of a recursion through a nested list (HOL4, Lean and Isabelle take a
   mutual group with list auxiliaries; Rocq's guard wants each auxiliary as an inner `fix` of the main function,
   spec/provers/README.md section 3). *)
structure PIR =
struct
  (* ---------- the form ---------- *)
  datatype ty =
      TName of string                 (* a declared type (the lowercased class: context, semtype, exp, ...) or a base type: nat, int, bool, string, atom *)
    | TList of ty | TOpt of ty | TProd of ty list
    | TOut of ty                      (* 'a outcome: Out_val 'a | Out_pack pack | Out_fail (the unions v/p, v/p/FAIL, VE/FAIL of 6.7) *)
    | TVar of string                  (* a type variable of a polymorphic declaration ('a) *)
    | TFun of ty list * ty            (* a function type: the result of a definition that binds a parameter in its body *)

  datatype pat =
      PV of string | PW
    | PC of string * pat list         (* a datatype constructor *)
    | PT of pat list                  (* a tuple *)
    | PNil | PCons of pat * pat | PNone | PSome of pat

  datatype exp =
      V of string
    | K of string * exp list          (* a datatype constructor applied *)
    | A of string * exp list          (* a defined function or a prelude operation applied *)
    | S of string | N of int | B of bool
    | T of exp list | L of exp list | Cons of exp * exp | NoneE | SomeE of exp
    | Case of exp * (pat * exp) list
    | If of exp * exp * exp
    | Let of string * exp * exp
    | Lam of pat list * exp
    | Eq of exp * exp | Ne of exp * exp | And of exp * exp | Or of exp * exp | Not of exp | Imp of exp * exp
    | All of pat * exp * exp          (* every element of a list satisfies: EVERY / forallb / Forall *)
    | Ex of (string * ty) list * exp  (* there exist (a proposition) *)
    | Ann of exp * ty                 (* a term with its type (the replay's instantiations) *)

  datatype sort = Fun | Bool | Prop   (* of a defined operation: data, a computable boolean, a proposition *)

  type fdef = {name : string, params : (string * ty) list, main : int, res : ty, eqs : (pat * exp) list, aux : bool}
    (* a recursive function by equations on its `main` parameter (the others are the names in params); `aux`: a walker
       over a list of the nested datatype, which Rocq inlines as an inner fix *)
  datatype def =
      DFun of {name : string, params : (string * ty) list, res : ty, body : exp}
    | DRecs of fdef list              (* a mutual group (a singleton for a plain recursive function) *)
    | DParam of string * ty list * ty (* an uninterpreted operation (a builtin the export leaves as a parameter) *)

  type clause = {name : string, comment : string list, vars : (string * ty) list, prems : exp list, concl : exp}
  type inductive = {name : string, rels : (string * ty list) list, clauses : clause list}
  type datadef = {name : string, tyvars : string list, ctors : (string * ty list) list, comment : string}
  datatype prover = HOL | Rocq | Lean | Isabelle
  datatype decl =
      DTypes of datadef list          (* a mutual block of datatypes *)
    | DAbbrev of string * ty
    | DDef of def
    | DInd of inductive
    | DComment of string list
    | DInhabited of string * exp      (* Lean only: an Inhabited instance a parameter's result type needs *)
    | DRaw of prover * string         (* text for one prover alone (a decidable-equality instance) *)

  fun proverName HOL = "hol" | proverName Rocq = "rocq" | proverName Lean = "lean" | proverName Isabelle = "isabelle"

  (* the sorts of the operations: filled by prover.sml before printing *)
  val sorts : (string * sort) list ref = ref []
  fun sortOf f = (case List.find (fn (g, _) => g = f) (!sorts) of SOME (_, s) => s | NONE => Fun)

  (* the names a prover reserves or defines, which a clause variable may not use *)
  val rocqReserved = ["is", "match", "fix", "fun", "forall", "exists", "let", "in", "if", "then", "else", "end", "as", "at", "with",
                      "return", "Type", "Prop", "Set", "I", "O", "S", "exp", "fst", "snd", "id", "app", "length", "map", "tl", "hd", "In", "sig", "cons"]
  val leanReserved = ["match", "fun", "let", "in", "if", "then", "else", "end", "at", "with", "do", "by", "have", "show", "from", "open",
                      "Type", "Prop", "Nat", "Int", "String", "Bool", "List", "Option", "exp", "id", "max", "min", "Sigma", "sigma", "Exists"]
  val isabelleReserved = ["is", "in", "if", "then", "else", "let", "case", "of", "fun", "o", "O", "op", "THE", "SOME", "True", "False", "exp", "Sigma", "fst", "snd", "id", "map", "set", "hd", "tl"]
  val typeNames : string list ref = ref []     (* the declared type names, for the collision check of Rocq's and Lean's binders *)

  fun varOf (p : prover, v : string) : string =
    let fun clash (reserved) = List.exists (fn r => r = v) reserved orelse List.exists (fn t => t = v) (!typeNames)
    in case p of
         HOL => v
       | Rocq => if clash rocqReserved then v ^ "_v" else v
       | Lean => if clash leanReserved then v ^ "_v" else v
       | Isabelle => if String.isSuffix "_" v then v ^ "v"       (* C_, T_, F_, I_, is_: a trailing underscore is a bad name *)
                     else if List.exists (fn r => r = v) isabelleReserved then v ^ "_v" else v
    end
  (* the name of a declared type in one prover *)
  fun tyNameIn (p : prover, n : string) : string =
    case (p, n) of
      (Isabelle, "context") => "ctxt"        (* context is a keyword; a trailing underscore is a bad name for the datatype package *)
    | (Isabelle, "spec") => "sigspec"
    | (Isabelle, "match_") => "match"        (* match_ (Rocq's and Lean's keyword avoided) is a bad name there too *)
    | (Lean, "state") => "state_"
    | _ => n

  (* ---------- types ---------- *)
  fun baseTy (p : prover, n : string) : string =
    case (p, n) of
      (HOL, "nat") => "num" | (HOL, "int") => "int" | (HOL, "string") => "string" | (HOL, "bool") => "bool" | (HOL, "atom") => "atom"
    | (Rocq, "nat") => "nat" | (Rocq, "int") => "Z" | (Rocq, "string") => "string" | (Rocq, "bool") => "bool" | (Rocq, "atom") => "atom"
    | (Lean, "nat") => "Nat" | (Lean, "int") => "Int" | (Lean, "string") => "String" | (Lean, "bool") => "Bool" | (Lean, "atom") => "atom"
    | (Isabelle, "nat") => "nat" | (Isabelle, "int") => "int" | (Isabelle, "string") => "string" | (Isabelle, "bool") => "bool" | (Isabelle, "atom") => "atom"
    | _ => tyNameIn (p, n)
  fun isBase n = List.exists (fn b => b = n) ["nat", "int", "string", "bool", "atom"]

  (* a type in a signature position: the arrow *)
  fun arrow (p : prover) = (case p of HOL => " -> " | Rocq => " -> " | Lean => " \226\134\146 " | Isabelle => " \\<Rightarrow> ")
  fun ty (p : prover, t : ty) : string =
    case t of
      TName n => baseTy (p, n)
    | TVar a => (case p of Lean => "\206\177" | Rocq => "A" | _ => "'" ^ a)
    | TList a => (case p of HOL => "(" ^ ty (p, a) ^ " list)" | Rocq => "(list " ^ ty (p, a) ^ ")" | Lean => "(List " ^ ty (p, a) ^ ")" | Isabelle => "(" ^ ty (p, a) ^ " list)")
    | TOpt a => (case p of HOL => "(" ^ ty (p, a) ^ " option)" | Rocq => "(option " ^ ty (p, a) ^ ")" | Lean => "(Option " ^ ty (p, a) ^ ")" | Isabelle => "(" ^ ty (p, a) ^ " option)")
    | TOut a => (case p of HOL => "(" ^ ty (p, a) ^ " outcome)" | Rocq => "(outcome " ^ ty (p, a) ^ ")" | Lean => "(outcome " ^ ty (p, a) ^ ")" | Isabelle => "(" ^ ty (p, a) ^ " outcome)")
    | TProd ts => "(" ^ String.concatWith (case p of HOL => " # " | Rocq => " * " | Lean => " \195\151 " | Isabelle => " \\<times> ") (List.map (fn a => ty (p, a)) ts) ^ ")"
    | TFun (args, res) => "(" ^ String.concatWith (arrow p) (List.map (fn a => ty (p, a)) args @ [ty (p, res)]) ^ ")"
  fun sigTy (p : prover, args : ty list, res : ty) : string = String.concatWith (arrow p) (List.map (fn a => ty (p, a)) args @ [ty (p, res)])
  fun propTy (p : prover) = (case p of HOL => "bool" | Rocq => "Prop" | Lean => "Prop" | Isabelle => "bool")

  (* ---------- strings ---------- *)
  fun escape (p : prover, s : string) : string =
    let fun ch c = (case (p, c) of
                      (_, #"\\") => "\\\\"
                    | (Rocq, #"\"") => "\"\""
                    | (_, #"\"") => "\\\""
                    | (_, #"\n") => "\\n"
                    | _ => String.str c)
    in String.concat (List.map ch (String.explode s)) end
  fun strLit (p : prover, s : string) : string =
    case p of
      Isabelle =>
        (* a prime cannot stand in an Isabelle string literal: such a string is its characters *)
        if List.exists (fn c => c = #"'" orelse c = #"\"" orelse c = #"\\") (String.explode s) then
          "[" ^ String.concatWith ", " (List.map (fn c => "CHR 0x" ^ (if Char.ord c < 16 then "0" else "") ^ Int.fmt StringCvt.HEX (Char.ord c)) (String.explode s)) ^ "]"
        else "''" ^ s ^ "''"
    | _ => "\"" ^ escape (p, s) ^ "\""

  (* ---------- patterns ---------- *)
  fun pat (p : prover, q : pat) : string =
    case q of
      PV v => varOf (p, v)
    | PW => "_"
    | PC (c, []) => c
    | PC (c, ps) => "(" ^ c ^ String.concat (List.map (fn x => " " ^ pat (p, x)) ps) ^ ")"
    | PT ps => "(" ^ String.concatWith ", " (List.map (fn x => pat (p, x)) ps) ^ ")"
    | PNil => "[]"
    | PCons (h, t) => "(" ^ pat (p, h) ^ (case p of Isabelle => " # " | _ => " :: ") ^ pat (p, t) ^ ")"
    | PNone => (case p of HOL => "NONE" | Lean => "none" | _ => "None")
    | PSome x => "(" ^ (case p of HOL => "SOME " | Lean => "some " | _ => "Some ") ^ pat (p, x) ^ ")"
  (* a lambda's pattern: Rocq writes a tuple pattern as '(a, b) *)
  fun lamPat (p : prover, q : pat) : string =
    case (p, q) of (Rocq, PT _) => "'" ^ pat (p, q) | _ => pat (p, q)

  (* ---------- expressions ---------- *)
  (* prop: the expression is a proposition (a premise of a rule); false: a value or a computable boolean *)
  fun exp (p : prover, prop : bool, e : exp) : string =
    let
      fun ex e = exp (p, false, e)         (* a subterm that is data *)
      fun pr e = exp (p, prop, e)          (* a subterm of the same kind *)
      fun app (f, args) = if List.null args then f else "(" ^ f ^ String.concat (List.map (fn a => " " ^ ex a) args) ^ ")"
      fun lifted s = if prop andalso (p = Rocq orelse p = Lean) then "(" ^ s ^ " = true)" else s
      fun bin (opHol, opRocqP, opRocqB, opLeanP, opLeanB, opIsa) (a, b) =
        "(" ^ pr a ^ (case (p, prop) of (HOL, _) => opHol | (Rocq, true) => opRocqP | (Rocq, false) => opRocqB | (Lean, true) => opLeanP | (Lean, false) => opLeanB | (Isabelle, _) => opIsa) ^ pr b ^ ")"
    in
      case e of
        V v => varOf (p, v)
      | K (c, args) => app (c, args)
      | A ("mapList", [f, l]) => "(" ^ (case p of HOL => "MAP" | Rocq => "map" | Lean => "List.map" | Isabelle => "map") ^ " " ^ ex f ^ " " ^ ex l ^ ")"
      | A ("filterList", [f, l]) => "(" ^ (case p of HOL => "FILTER" | Rocq => "filter" | Lean => "List.filter" | Isabelle => "filter") ^ " " ^ ex f ^ " " ^ ex l ^ ")"
      | A ("existsList", [f, l]) => lifted (case p of HOL => "(EXISTS " ^ ex f ^ " " ^ ex l ^ ")" | Rocq => "(existsb " ^ ex f ^ " " ^ ex l ^ ")" | Lean => "(List.any " ^ ex l ^ " " ^ ex f ^ ")" | Isabelle => "(list_ex " ^ ex f ^ " " ^ ex l ^ ")")
      | A ("zip", [a, b]) => (case p of HOL => "(ZIP (" ^ ex a ^ ", " ^ ex b ^ "))" | Rocq => "(combine " ^ ex a ^ " " ^ ex b ^ ")" | Lean => "(List.zip " ^ ex a ^ " " ^ ex b ^ ")" | Isabelle => "(zip " ^ ex a ^ " " ^ ex b ^ ")")
      | A ("length", [l]) => "(" ^ (case p of HOL => "LENGTH" | Rocq => "List.length" | Lean => "List.length" | Isabelle => "length") ^ " " ^ ex l ^ ")"
      | A ("append", [a, b]) => (case p of Isabelle => "(" ^ ex a ^ " @ " ^ ex b ^ ")" | Rocq => "(" ^ ex a ^ " ++ " ^ ex b ^ ")%list" | _ => "(" ^ ex a ^ " ++ " ^ ex b ^ ")")
      | A ("flat", [l]) => "(" ^ (case p of HOL => "FLAT" | Rocq => "List.concat" | Lean => "List.flatten" | Isabelle => "concat") ^ " " ^ ex l ^ ")"
      | A ("rev", [l]) => "(" ^ (case p of HOL => "REVERSE" | Rocq => "rev" | Lean => "List.reverse" | Isabelle => "rev") ^ " " ^ ex l ^ ")"
      | A ("ltNat", [a, b]) => (case (p, prop) of (Rocq, false) => "(Nat.ltb " ^ ex a ^ " " ^ ex b ^ ")" | _ => "(" ^ ex a ^ " < " ^ ex b ^ ")")
      | A ("fst", [a]) => "(" ^ (case p of HOL => "FST" | Lean => "Prod.fst" | _ => "fst") ^ " " ^ ex a ^ ")"
      | A ("snd", [a]) => "(" ^ (case p of HOL => "SND" | Lean => "Prod.snd" | _ => "snd") ^ " " ^ ex a ^ ")"
      | A ("memSet", [x, s]) => (case p of HOL => "(MEM " ^ ex x ^ " " ^ ex s ^ ")" | _ => lifted' (p, prop, "memSet", [x, s]))
      | A ("notin", [x, s]) => (case p of HOL => "(~MEM " ^ ex x ^ " " ^ ex s ^ ")" | _ => lifted' (p, prop, "notin", [x, s]))
      | A ("subsetSet", [a, b]) => (case p of HOL => "(subsetSet " ^ ex a ^ " " ^ ex b ^ ")" | _ => lifted' (p, prop, "subsetSet", [a, b]))
      | A (f, args) => (case sortOf f of Bool => lifted (app (f, args)) | _ => app (f, args))
      | S s => strLit (p, s)
      | N n => Int.toString n
      | B b => (case (p, prop) of
                  (HOL, _) => (if b then "T" else "F")
                | (Isabelle, _) => (if b then "True" else "False")
                | (_, true) => (if b then "True" else "False")        (* a proposition in Rocq and Lean *)
                | (_, false) => (if b then "true" else "false"))
      | T es => "(" ^ String.concatWith ", " (List.map ex es) ^ ")"
      | L es => "[" ^ String.concatWith (case p of Lean => ", " | Isabelle => ", " | _ => "; ") (List.map ex es) ^ "]"
      | Cons (h, t) => "(" ^ ex h ^ (case p of Isabelle => " # " | _ => " :: ") ^ ex t ^ ")"
      | NoneE => (case p of HOL => "NONE" | Lean => "none" | _ => "None")
      | SomeE x => "(" ^ (case p of HOL => "SOME " | Lean => "some " | _ => "Some ") ^ ex x ^ ")"
      | Case (s, alts) =>
          (case p of
             HOL => "(case " ^ ex s ^ " of " ^ String.concatWith " | " (List.map (fn (q, b) => pat (p, q) ^ " => " ^ pr b) alts) ^ ")"
           | Rocq => "(match " ^ ex s ^ " with " ^ String.concat (List.map (fn (q, b) => "| " ^ pat (p, q) ^ " => " ^ pr b ^ " ") alts) ^ "end)"
           | Lean => "(match " ^ ex s ^ " with " ^ String.concat (List.map (fn (q, b) => "| " ^ pat (p, q) ^ " => " ^ pr b ^ " ") alts) ^ ")"
           | Isabelle => "(case " ^ ex s ^ " of " ^ String.concatWith " | " (List.map (fn (q, b) => pat (p, q) ^ " \\<Rightarrow> " ^ pr b) alts) ^ ")")
      | If (c, a, b) => "(if " ^ ex c ^ " then " ^ pr a ^ " else " ^ pr b ^ ")"
      | Let (x, a, b) =>
          (case p of
             Rocq => "(let " ^ varOf (p, x) ^ " := " ^ ex a ^ " in " ^ pr b ^ ")"
           | Lean => "(let " ^ varOf (p, x) ^ " := " ^ ex a ^ "; " ^ pr b ^ ")"
           | _ => "(let " ^ varOf (p, x) ^ " = " ^ ex a ^ " in " ^ pr b ^ ")")
      | Lam (ps, b) =>
          (case p of
             HOL => "(\\" ^ String.concatWith " " (List.map (fn q => pat (p, q)) ps) ^ ". " ^ pr b ^ ")"
           | Rocq => "(fun " ^ String.concatWith " " (List.map (fn q => lamPat (p, q)) ps) ^ " => " ^ pr b ^ ")"
           | Lean => "(fun " ^ String.concatWith " " (List.map (fn q => pat (p, q)) ps) ^ " => " ^ pr b ^ ")"
           | Isabelle => "(\\<lambda>" ^ String.concatWith " " (List.map (fn q => pat (p, q)) ps) ^ ". " ^ pr b ^ ")")
      | Eq (a, b) => (case (p, prop) of
                        (Rocq, false) => "(eqb " ^ ex a ^ " " ^ ex b ^ ")"
                      | (Lean, false) => "(" ^ ex a ^ " == " ^ ex b ^ ")"
                      | _ => "(" ^ ex a ^ " = " ^ ex b ^ ")")
      | Ne (a, b) => (case (p, prop) of
                        (Rocq, false) => "(negb (eqb " ^ ex a ^ " " ^ ex b ^ "))"
                      | (Lean, false) => "(" ^ ex a ^ " != " ^ ex b ^ ")"
                      | (HOL, _) => "(" ^ ex a ^ " <> " ^ ex b ^ ")"
                      | (Rocq, true) => "(" ^ ex a ^ " <> " ^ ex b ^ ")"
                      | (Lean, true) => "(" ^ ex a ^ " \226\137\160 " ^ ex b ^ ")"
                      | (Isabelle, _) => "(" ^ ex a ^ " \\<noteq> " ^ ex b ^ ")")
      | And (a, b) => bin (" /\\ ", " /\\ ", " && ", " \226\136\167 ", " && ", " \\<and> ") (a, b)
      | Or (a, b) => bin (" \\/ ", " \\/ ", " || ", " \226\136\168 ", " || ", " \\<or> ") (a, b)
      | Imp (a, b) => (case (p, prop) of
                         (Rocq, false) => "(implb " ^ ex a ^ " " ^ ex b ^ ")"
                       | (Lean, false) => "(!" ^ ex a ^ " || " ^ ex b ^ ")"
                       | _ => bin (" ==> ", " -> ", "", " \226\134\146 ", "", " \\<longrightarrow> ") (a, b))
      | Not a => (case (p, prop) of
                    (HOL, _) => "(~" ^ pr a ^ ")"
                  | (Rocq, true) => "(~ " ^ pr a ^ ")"
                  | (Rocq, false) => "(negb " ^ pr a ^ ")"
                  | (Lean, true) => "(\194\172 " ^ pr a ^ ")"
                  | (Lean, false) => "(!" ^ pr a ^ ")"
                  | (Isabelle, _) => "(\\<not> " ^ pr a ^ ")")
      | All (q, l, b) =>
          (case (p, prop) of
             (HOL, _) => "(EVERY (\\" ^ pat (p, q) ^ ". " ^ pr b ^ ") " ^ ex l ^ ")"
           | (Rocq, true) => "(Forall (fun " ^ lamPat (p, q) ^ " => " ^ pr b ^ ") " ^ ex l ^ ")"
           | (Rocq, false) => "(forallb (fun " ^ lamPat (p, q) ^ " => " ^ pr b ^ ") " ^ ex l ^ ")"
           | (Lean, true) => "(\226\136\128 x_ \226\136\136 " ^ ex l ^ ", (fun " ^ pat (p, q) ^ " => " ^ pr b ^ ") x_)"
           | (Lean, false) => "(List.all " ^ ex l ^ " (fun " ^ pat (p, q) ^ " => " ^ pr b ^ "))"
           | (Isabelle, _) => "(list_all (\\<lambda>" ^ pat (p, q) ^ ". " ^ pr b ^ ") " ^ ex l ^ ")")
      | Ann (a, t) => "(" ^ pr a ^ " : " ^ ty (p, t) ^ ")"
      | Ex (vs, b) =>
          (case p of
             HOL => "(?" ^ String.concatWith " " (List.map (fn (v, _) => v) vs) ^ ". " ^ pr b ^ ")"
           | Rocq => "(exists " ^ String.concatWith " " (List.map (fn (v, t) => "(" ^ varOf (p, v) ^ " : " ^ ty (p, t) ^ ")") vs) ^ ", " ^ pr b ^ ")"
           | Lean => "(\226\136\131 " ^ String.concatWith " " (List.map (fn (v, t) => "(" ^ varOf (p, v) ^ " : " ^ ty (p, t) ^ ")") vs) ^ ", " ^ pr b ^ ")"
           | Isabelle => "(\\<exists>" ^ String.concatWith " " (List.map (fn (v, _) => varOf (p, v)) vs) ^ ". " ^ pr b ^ ")")
    end
  and lifted' (p, prop, f, args) =
    let val s = "(" ^ f ^ String.concat (List.map (fn a => " " ^ exp (p, false, a)) args) ^ ")"
    in if prop then s else (case p of Rocq => "(memb_dec " ^ s ^ ")" | _ => s) end   (* memSet/notin are Props in Rocq and Lean; a boolean use goes through a decision (unused) *)

  (* ---------- comments ---------- *)
  fun comment (p : prover, lines : string list) : string =
    case lines of
      [] => ""
    | _ => (case p of
              Lean => "/- " ^ String.concatWith "\n   " lines ^ " -/\n"
            | _ => "(* " ^ String.concatWith "\n   " lines ^ " *)\n")

  (* ---------- declarations ---------- *)
  fun ctorsOf (p : prover, d : datadef) : string list =
    List.map (fn (c, args) =>
      case p of
        HOL => c ^ String.concat (List.map (fn a => " " ^ ty (p, a)) args)
      | Rocq => c ^ " : " ^ String.concat (List.map (fn a => ty (p, a) ^ " -> ") args) ^ d_name (p, d)
      | Lean => c ^ " : " ^ String.concat (List.map (fn a => ty (p, a) ^ " \226\134\146 ") args) ^ d_name (p, d)
      | Isabelle => c ^ String.concat (List.map (fn a => " " ^ isaArg (ty (p, a))) args)) (#ctors d)
  and d_name (p, d : datadef) = tyNameIn (p, #name d) ^ (case (#tyvars d, p) of ([], _) => "" | (vs, Rocq) => " " ^ String.concatWith " " (List.map (fn _ => "A") vs) | (vs, Lean) => " " ^ String.concatWith " " (List.map (fn _ => "\206\177") vs) | _ => "")
  and isaArg s = if List.exists (fn c => c = #" ") (String.explode s) then "\"" ^ s ^ "\"" else s

  fun dataBlock (p : prover, ds : datadef list) : string =
    case p of
      HOL =>
        String.concat (List.map (fn d => if #comment d = "" then "" else "(* " ^ #comment d ^ " *)\n") ds) ^
        "Datatype:\n  " ^ String.concatWith "\n  ;\n  " (List.map (fn d => #name d ^ " =\n      " ^ String.concatWith "\n    | " (ctorsOf (p, d))) ds) ^ "\nEnd\n"
    | Rocq =>
        String.concat (List.map (fn d => if #comment d = "" then "" else "(* " ^ #comment d ^ " *)\n") ds) ^
        "Inductive " ^ String.concatWith "\nwith " (List.map (fn d =>
            d_name (p, d) ^ (if List.null (#tyvars d) then "" else "") ^ " : Type :=\n  | " ^ String.concatWith "\n  | " (ctorsOf (p, d))) (List.map (fn d => rocqParams d) ds)) ^ ".\n" ^
        String.concat (List.map (fn d => if List.null (#tyvars d) then "" else String.concat (List.map (fn (c, args) => "Arguments " ^ c ^ " {A}" ^ String.concat (List.map (fn _ => " _") args) ^ ".\n") (#ctors d))) ds)
    | Lean =>
        String.concat (List.map (fn d => if #comment d = "" then "" else "-- " ^ #comment d ^ "\n") ds) ^
        (if List.length ds > 1 then "mutual\n" else "") ^
        String.concat (List.map (fn d => "inductive " ^ tyNameIn (p, #name d) ^ (if List.null (#tyvars d) then "" else " (\206\177 : Type)") ^ " : Type\n  | " ^ String.concatWith "\n  | " (ctorsOf (p, d)) ^ "\n") ds) ^
        (if List.length ds > 1 then "end\n" else "") ^
        (* the constructors unqualified, in this file and in the files importing it (open is file-local) *)
        String.concat (List.map (fn d => "export " ^ tyNameIn (p, #name d) ^ " (" ^ String.concatWith " " (List.map #1 (#ctors d)) ^ ")\n") ds)
    | Isabelle =>
        String.concat (List.map (fn d => if #comment d = "" then "" else "text \\<open>" ^ #comment d ^ "\\<close>\n") ds) ^
        "datatype " ^ String.concatWith "\nand " (List.map (fn d => (if List.null (#tyvars d) then "" else "'a ") ^ tyNameIn (p, #name d) ^ " =\n    " ^ String.concatWith "\n  | " (ctorsOf (p, d))) ds) ^ "\n"
  and rocqParams (d : datadef) : datadef = if List.null (#tyvars d) then d else {name = #name d ^ " (A : Type)", tyvars = [], ctors = #ctors d, comment = #comment d}

  fun abbrev (p : prover, n : string, t : ty) : string =
    case p of
      HOL => "Type " ^ n ^ " = ``:" ^ ty (p, t) ^ "``;\n"
    | Rocq => "Definition " ^ n ^ " : Type := " ^ ty (p, t) ^ ".\n"
    | Lean => "abbrev " ^ n ^ " : Type := " ^ ty (p, t) ^ "\n"
    | Isabelle => "type_synonym " ^ tyNameIn (p, n) ^ " = \"" ^ ty (p, t) ^ "\"\n"

  (* HOL4 has no signature for a definition and generalises an unconstrained type, so every parameter is annotated *)
  fun tyVarsOf (t : ty) : string list =
    case t of
      TVar a => [a]
    | TList t => tyVarsOf t | TOpt t => tyVarsOf t | TOut t => tyVarsOf t
    | TProd ts => List.concat (List.map tyVarsOf ts)
    | TFun (ts, r) => List.concat (List.map tyVarsOf ts) @ tyVarsOf r
    | TName _ => []
  (* Rocq and Lean bind a type variable of a definition as an implicit argument before the parameters *)
  fun tyBinders (p : prover, ps : (string * ty) list) : string =
    let val vs = List.foldl (fn (a, acc) => if List.exists (fn b => b = a) acc then acc else acc @ [a]) [] (List.concat (List.map (fn (_, t) => tyVarsOf t) ps))
    in case p of
         Rocq => String.concat (List.map (fn a => " {" ^ ty (p, TVar a) ^ " : Type}") vs)
       | Lean => String.concat (List.map (fn a => " {" ^ ty (p, TVar a) ^ " : Type}") vs)
       | _ => ""
    end
  fun params (p : prover, ps : (string * ty) list) : string =
    tyBinders (p, ps) ^ String.concat (List.map (fn (v, t) => case p of Isabelle => " " ^ varOf (p, v) | _ => " (" ^ varOf (p, v) ^ " : " ^ ty (p, t) ^ ")") ps)
  fun finalRes (t : ty) = (case t of TFun (_, r) => finalRes r | _ => t)
  fun isBool (t : ty) = (case finalRes t of TName "bool" => true | _ => false)
  fun resOf (p : prover, name : string, t : ty) : string =
    case t of
      TFun (args, r) => "(" ^ String.concatWith (arrow p) (List.map (fn a => ty (p, a)) args @ [resOf (p, name, r)]) ^ ")"
    | _ => if isBool t andalso sortOf name = Prop then propTy p else ty (p, t)

  fun defFun (p : prover, name, ps, res, body) : string =
    let val prop = isBool res andalso sortOf name = Prop
        val b = exp (p, prop, body)
    in case p of
         HOL => "Definition " ^ name ^ "_def:\n  " ^ name ^ params (p, ps) ^ (if isBool res andalso (case res of TFun _ => false | _ => true) then " <=> " else " = ") ^
                (if List.null ps then "(" ^ b ^ " : " ^ ty (p, res) ^ ")" else b) ^ "\nEnd\n"
       | Rocq => "Definition " ^ name ^ params (p, ps) ^ " : " ^ resOf (p, name, res) ^ " := " ^ b ^ ".\n"
       | Lean => "def " ^ name ^ params (p, ps) ^ " : " ^ resOf (p, name, res) ^ " := " ^ b ^ "\n"
       | Isabelle => "definition " ^ name ^ " :: \"" ^ sigTy (p, List.map #2 ps, res) ^ "\" where\n  \"" ^ name ^ params (p, ps) ^ (if isBool res then " \\<longleftrightarrow> " else " = ") ^ b ^ "\"\n"
    end

  (* the equations of a recursive function: the pattern at the main parameter, the names at the others *)
  fun eqnLhs (p : prover, f : fdef, q : pat) : string =
    #name f ^ String.concat (List.map (fn (i, (v, t)) =>
      let val x = if i = #main f then (case q of PW => varOf (p, v) | _ => pat (p, q)) else varOf (p, v)
      in case p of HOL => " (" ^ x ^ " : " ^ ty (p, t) ^ ")" | _ => " " ^ x end) (ListPair.zip (List.tabulate (List.length (#params f), fn i => i), #params f)))
  (* does the expression mention one of the names *)
  fun mentions (names : string list, e : exp) : bool =
    case e of
      A (g, args) => List.exists (fn n => n = g) names orelse List.exists (fn a => mentions (names, a)) args
    | K (_, args) => List.exists (fn a => mentions (names, a)) args
    | T es => List.exists (fn a => mentions (names, a)) es | L es => List.exists (fn a => mentions (names, a)) es
    | Cons (a, b) => mentions (names, a) orelse mentions (names, b) | SomeE a => mentions (names, a)
    | Case (s, alts) => mentions (names, s) orelse List.exists (fn (_, b) => mentions (names, b)) alts
    | If (c, a, b) => mentions (names, c) orelse mentions (names, a) orelse mentions (names, b)
    | Let (_, a, b) => mentions (names, a) orelse mentions (names, b)
    | Lam (_, b) => mentions (names, b)
    | Eq (a, b) => mentions (names, a) orelse mentions (names, b) | Ne (a, b) => mentions (names, a) orelse mentions (names, b)
    | And (a, b) => mentions (names, a) orelse mentions (names, b) | Or (a, b) => mentions (names, a) orelse mentions (names, b)
    | Not a => mentions (names, a) | Imp (a, b) => mentions (names, a) orelse mentions (names, b)
    | All (_, l, b) => mentions (names, l) orelse mentions (names, b) | Ex (_, b) => mentions (names, b)
    | Ann (a, _) => mentions (names, a)
    | _ => false
  (* the strongly connected components of a group's call graph, dependencies first: HOL4 and Isabelle define a
     block of functions together only when they are mutually recursive *)
  fun sccs (fs : fdef list) : fdef list list =
    let fun calls (f : fdef, g : fdef) = List.exists (fn (_, b) => mentions ([#name g], b)) (#eqs f)
        fun reach (f : fdef, g : fdef, seen : string list) : bool =
          calls (f, g) orelse List.exists (fn h => not (List.exists (fn n => n = #name h) seen) andalso calls (f, h) andalso reach (h, g, #name h :: seen)) fs
        fun same (f, g) = #name f = #name g orelse (reach (f, g, [#name f]) andalso reach (g, f, [#name g]))
        val comps = List.foldl (fn (f, acc) => if List.exists (fn c => List.exists (fn g => same (f, g)) c) acc then acc else acc @ [List.filter (fn g => same (f, g)) fs]) [] fs
        fun depends (c : fdef list, d : fdef list) = c <> d andalso List.exists (fn f => List.exists (fn g => reach (f, g, [#name f])) d) c
        fun order ([], done) = done
          | order (pending, done) =
              (case List.find (fn c => List.all (fn d => not (depends (c, d))) (List.filter (fn d => d <> c) pending)) pending of
                 SOME c => order (List.filter (fn d => d <> c) pending, done @ [c])
               | NONE => done @ pending)
    in order (comps, []) end
  fun recGroup (p : prover, fs : fdef list) : string =
    if (p = HOL orelse p = Isabelle) andalso List.length (sccs fs) > 1 then String.concat (List.map (fn c => recGroup (p, c)) (sccs fs)) else
    let
      fun propOf (f : fdef) = isBool (#res f) andalso sortOf (#name f) = Prop
      fun eqn (f : fdef) (q, b) = eqnLhs (p, f, q) ^ (case p of HOL => (if isBool (#res f) andalso (case #res f of TFun _ => false | _ => true) then " <=> " else " = ") | _ => " = ") ^ exp (p, propOf f, b)
      fun mainName (f : fdef) = varOf (p, #1 (List.nth (#params f, #main f)))
      fun matchBody (f : fdef) = "match " ^ mainName f ^ " with" ^ String.concat (List.map (fn (q, b) => " | " ^ pat (p, q) ^ " => " ^ exp (p, propOf f, b)) (#eqs f)) ^ (case p of Rocq => " end" | _ => "")
    in
      case p of
        HOL =>
          "Definition " ^ #name (List.hd fs) ^ "_def:\n  " ^ String.concatWith " /\\\n  " (List.concat (List.map (fn f => List.map (fn e => "(" ^ eqn f e ^ ")") (#eqs f)) fs)) ^ "\nEnd\n"
      | Isabelle =>
          "fun " ^ String.concatWith " and " (List.map (fn f => #name f ^ " :: \"" ^ sigTy (p, List.map #2 (#params f), #res f) ^ "\"") fs) ^ " where\n  " ^
          String.concatWith "\n| " (List.concat (List.map (fn f => List.map (fn e => "\"" ^ eqn f e ^ "\"") (#eqs f)) fs)) ^ "\n"
      | Lean =>
          (if List.length fs > 1 then "mutual\n" else "") ^
          String.concat (List.map (fn f => "def " ^ #name f ^ params (p, #params f) ^ " : " ^ resOf (p, #name f, #res f) ^ " :=\n  " ^ matchBody f ^ "\n") fs) ^
          (if List.length fs > 1 then "end\n" else "")
      | Rocq =>
          let
            val (auxs, mains) = List.partition #aux fs
            (* an auxiliary called from a main function is an inner fix: its body with its calls to auxiliaries inlined likewise *)
            (* the auxiliaries inlined as inner fixes, except the one whose body is being printed (its own calls are
               the fix's name) *)
            fun inlineAux (e : exp) : exp = inlineAuxExcept ([], e)
            and inlineAuxExcept (except : string list, e : exp) : exp =
              let fun inlineAux e = inlineAuxExcept (except, e) in
              case e of
                A (g, args) =>
                  (case List.find (fn a => #name a = g andalso not (List.exists (fn x => x = g) except)) auxs of
                     SOME a => A ("(" ^ innerFixExcept (except, a) ^ ")", List.map inlineAux args)
                   | NONE => A (g, List.map inlineAux args))
              | K (c, args) => K (c, List.map inlineAux args)
              | T es => T (List.map inlineAux es) | L es => L (List.map inlineAux es)
              | Cons (a, b) => Cons (inlineAux a, inlineAux b) | SomeE a => SomeE (inlineAux a)
              | Case (s, alts) => Case (inlineAux s, List.map (fn (q, b) => (q, inlineAux b)) alts)
              | If (c, a, b) => If (inlineAux c, inlineAux a, inlineAux b)
              | Let (x, a, b) => Let (x, inlineAux a, inlineAux b)
              | Lam (ps, b) => Lam (ps, inlineAux b)
              | Eq (a, b) => Eq (inlineAux a, inlineAux b) | Ne (a, b) => Ne (inlineAux a, inlineAux b)
              | And (a, b) => And (inlineAux a, inlineAux b) | Or (a, b) => Or (inlineAux a, inlineAux b)
              | Not a => Not (inlineAux a) | Imp (a, b) => Imp (inlineAux a, inlineAux b)
              | All (q, l, b) => All (q, inlineAux l, inlineAux b) | Ex (vs, b) => Ex (vs, inlineAux b)
              | Ann (a, t) => Ann (inlineAux a, t)
              | _ => e
              end
            and innerFix (a : fdef) : string = innerFixExcept ([], a)
            and innerFixExcept (except : string list, a : fdef) : string =
              "fix " ^ #name a ^ params (p, #params a) ^ " {struct " ^ mainName a ^ "} : " ^ resOf (p, #name a, #res a) ^ " := " ^
              "match " ^ mainName a ^ " with" ^ String.concat (List.map (fn (q, b) => " | " ^ pat (p, q) ^ " => " ^ exp (p, propOf a, inlineAuxExcept (#name a :: except, b))) (#eqs a)) ^ " end"
            val mainNames = List.map #name mains
            (* recursive when a main function is called from the group, directly or from an inlined auxiliary *)
            val recursive = List.exists (fn f => List.exists (fn (_, b) => mentions (mainNames, b)) (#eqs f)) fs
            fun mainDef (f : fdef) =
              #name f ^ params (p, #params f) ^ (if recursive then " {struct " ^ mainName f ^ "}" else "") ^ " : " ^ resOf (p, #name f, #res f) ^ " :=\n  match " ^ mainName f ^ " with" ^
              String.concat (List.map (fn (q, b) => "\n  | " ^ pat (p, q) ^ " => " ^ exp (p, propOf f, inlineAux b)) (#eqs f)) ^ "\n  end"
            val mainText = (case mains of
                              [] => ""
                            | _ => (if recursive then "Fixpoint " else "Definition ") ^ String.concatWith "\nwith " (List.map mainDef mains) ^ ".\n")
            val auxText = String.concat (List.map (fn a =>
                            "Definition " ^ #name a ^ params (p, #params a) ^ " : " ^ resOf (p, #name a, #res a) ^ " := (" ^ innerFix a ^ ")" ^
                            String.concat (List.map (fn (v, _) => " " ^ varOf (p, v)) (#params a)) ^ ".\n") auxs)
          in mainText ^ auxText end
    end

  fun param (p : prover, name, args, res) : string =
    case p of
      HOL => "val _ = new_constant (\"" ^ name ^ "\", ``:" ^ sigTy (p, args, res) ^ "``);\n"
    | Rocq => "Parameter " ^ name ^ " : " ^ sigTy (p, args, res) ^ ".\n"
    | Lean => "axiom " ^ name ^ " : " ^ sigTy (p, args, res) ^ "\n"
    | Isabelle => "consts " ^ name ^ " :: \"" ^ sigTy (p, args, res) ^ "\"\n"

  (* an inductive block: the clause names are the theorems of the replay (HOL4: rule_N saved from the conjuncts) *)
  fun inductive (p : prover, ind : inductive) : string =
    let
      fun clauseVars (c : clause) = #vars c
      fun relTy (args : ty list) = sigTy (p, args, TName "bool")   (* bool: the printers write Prop where the prover has it *)
      fun relTyP (args : ty list) = String.concatWith (arrow p) (List.map (fn a => ty (p, a)) args @ [propTy p])
    in
      case p of
        HOL =>
          "Inductive " ^ #name ind ^ ":\n" ^
          String.concatWith " /\\\n\n" (List.map (fn c =>
            comment (p, #comment c) ^
            "  (!" ^ String.concatWith " " (List.map #1 (clauseVars c)) ^ ".\n" ^
            (if List.null (#prems c) then "" else "     " ^ String.concatWith " /\\\n     " (List.map (fn e => exp (p, true, e)) (#prems c)) ^ " ==>\n") ^
            "     " ^ exp (p, true, #concl c) ^ ")") (#clauses ind)) ^ "\nEnd\n" ^
          String.concat (List.map (fn (i, c) => "val " ^ #name c ^ " = save_thm (\"" ^ #name c ^ "\", el " ^ Int.toString (i + 1) ^ " (CONJUNCTS " ^ #name ind ^ "_rules));\n")
                           (ListPair.zip (List.tabulate (List.length (#clauses ind), fn i => i), #clauses ind)))
      | Isabelle =>
          "inductive " ^ String.concatWith "\n  and " (List.map (fn (r, args) => r ^ " :: \"" ^ relTy args ^ "\"") (#rels ind)) ^ " where\n  " ^
          String.concatWith "\n| " (List.map (fn c =>
            comment (p, #comment c) ^
            "  " ^ #name c ^ ": \"" ^
            (if List.null (#prems c) then "" else "\\<lbrakk> " ^ String.concatWith "; " (List.map (fn e => exp (p, true, e)) (#prems c)) ^ " \\<rbrakk> \\<Longrightarrow> ") ^
            exp (p, true, #concl c) ^ "\"") (#clauses ind)) ^ "\n"
      | _ =>
          let
            fun relOf (c : clause) = (case #concl c of A (r, _) => r | _ => "")
            fun clausesOf r = List.filter (fn c => relOf c = r) (#clauses ind)
            fun binders (c : clause) = String.concatWith " " (List.map (fn (v, t) => "(" ^ varOf (p, v) ^ " : " ^ ty (p, t) ^ ")") (clauseVars c))
            fun body (c : clause) = String.concat (List.map (fn e => exp (p, true, e) ^ (case p of Rocq => " ->\n      " | _ => " \226\134\146\n      ")) (#prems c)) ^ exp (p, true, #concl c)
            fun clause (c : clause) =
              comment (p, #comment c) ^
              "  | " ^ #name c ^ " : " ^ (if List.null (clauseVars c) then "" else (case p of Rocq => "forall " | _ => "\226\136\128 ") ^ binders c ^ ",\n      ") ^ body c
            val rels = #rels ind
          in
            case p of
              Rocq =>
                "Inductive " ^ String.concatWith "\nwith " (List.map (fn (r, args) => r ^ " : " ^ relTyP args ^ " :=\n" ^ String.concatWith "\n" (List.map clause (clausesOf r))) rels) ^ ".\n"
            | _ =>
                (if List.length rels > 1 then "mutual\n" else "") ^
                String.concat (List.map (fn (r, args) => "inductive " ^ r ^ " : " ^ relTyP args ^ "\n" ^ String.concatWith "\n" (List.map clause (clausesOf r)) ^ "\n") rels) ^
                (if List.length rels > 1 then "end\n" else "")
          end
    end

  fun decl (p : prover, d : decl) : string =
    case d of
      DTypes ds => dataBlock (p, ds)
    | DAbbrev (n, t) => abbrev (p, n, t)
    | DDef (DFun {name, params = ps, res, body}) => defFun (p, name, ps, res, body)
    | DDef (DRecs fs) => recGroup (p, fs)
    | DDef (DParam (n, args, res)) => param (p, n, args, res)
    | DInd ind => inductive (p, ind)
    | DComment ls => comment (p, ls)
    | DInhabited (t, e) => (case p of Lean => "instance : Inhabited " ^ tyNameIn (p, t) ^ " := \226\159\168" ^ exp (p, false, e) ^ "\226\159\169\n" | _ => "")
    | DRaw (q, text) => if q = p then text ^ "\n" else ""
  fun decls (p : prover, ds : decl list) : string = String.concatWith "\n" (List.map (fn d => decl (p, d)) ds)
end
