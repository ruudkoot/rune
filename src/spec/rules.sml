(* rules.sml -- the rule language as data.  Rule text is stored as terms:
   metavariables are Con("$name", []), applications of the book's operations
   are Con("@op", args), everything else is a constructor pattern. *)
structure Rules =
struct
  open Term

  datatype kind =
      KGen                       (* sigma > tau: instantiate with fresh unification variables *)
    | KFresh of string           (* X notin S: X is a new name *)
    | KFun of bool               (* L = R: evaluate the right side (true) or the left (false), unify with the other *)
    | KCheck                     (* a test on determined objects *)
    | KDelayed                   (* a check whose inputs are not yet determined where it stands *)

  type jdecl = {sem : string, cls : string, ins : term list, outs : term list,
                state : bool, packets : bool, title : string, key : string, file : string}

  (* The compiled form of a rule's terms (engine.sml, the gate's remedy (b)): a metavariable is its slot in the rule's
     environment, an operation of the book is resolved to its implementation, a ground subterm is shared, and the
     ellipsis forms of rules 22, 78 and 121 are left to the interpretive instantiation over the text.  A rule's
     metavariables are numbered once (rinfo); a judgement call's code is built on first use (jcode). *)
  datatype ct =
      CMeta of int
    | CLit of term
    | CCon of string * ct list
    | COp of string * (term list -> term) * ct list
    | CMap of (ct * ct) list
    | CRaw of term
  type rinfo = {names : string vector, sorts : int vector, vectors : int list, k : int}
  type jcode = {ins : ct list, phrase : ct, seq : bool, outs : ct list, st : (ct * ct) option}

  type jcall = {key : string, ins : term list, phrase : term, outs : term list,
                st : (term * term) option,       (* explicit state (s, s') *)
                neg : bool,                      (* a negative premise: B |-STAT topdec =/=> (rule 187) *)
                code : jcode option ref}         (* the compiled call, built on first use by the engine *)

  datatype prem =
      PJ of {call : jcall, after : bool, recursive : (string * string) option, text : string}
    | PFam of {call : jcall, text : string}      (* C |- ty_i => tau_i (1 <= i <= k) *)
    | PS of {cond : term, kind : kind, after : bool, text : string}

  type rule = {number : int, label : string, name : string, inst : int, sem : string, prems : prem list,
               concl : jcall, comment : string, lines : string list, exempt : bool,
               outFresh : string list,           (* metavariables of the conclusion's outputs never determined: fresh variables *)
               tail : bool,                      (* the tail-call schema applies (execution `tail rule N`, and the rule has the shape; engine.sml runTail) *)
               file : string,
               info : rinfo option ref}          (* the numbering of the rule's metavariables, built on first use by the engine *)

  datatype sym = T of string | N of string | Opt of sym list
  (* ops: the indices of the symbols the text wrote with an optional `op` before them (`<op> longvid`), which the loader
     drops from the production since the rules are written without op (2.6); the reference parser (specgrammar.sml)
     puts the option back *)
  type production = {cls : string, syms : sym list, name : string, title : string, ops : int list}

  fun symName (T s) = s
    | symName (N c) = c
    | symName (Opt ss) = "<" ^ String.concatWith " " (List.map symName ss) ^ ">"
  fun prodName (cls, syms) = cls ^ "/" ^ String.concatWith " " (List.map symName syms)
  fun hasNonterm (T _) = false
    | hasNonterm (N _) = true
    | hasNonterm (Opt ss) = List.exists hasNonterm ss

  (* metavariable names *)
  fun isMeta t = case t of Con (n, []) => String.isPrefix "$" n | _ => false
  fun metaName t = case t of Con (n, []) => String.extract (n, 1, NONE) | _ => ""
  fun meta n = Con ("$" ^ n, [])

  (* base name of a decorated metavariable: tau' -> tau, VE1 -> VE, E'' -> E, tau^(k) -> tau *)
  fun baseName (n : string) : string =
    let
      val n = (case String.fields (fn c => c = #"/") n of x :: _ => x | [] => n)   (* v'/p -> v' *)
      val n = if String.isSuffix "^(k)" n orelse String.isSuffix "^(1)" n then String.substring (n, 0, String.size n - 4) else n   (* B_STAT^(1): a superscript, not a vector *)
      fun strip s =
        if String.size s > 1 andalso (let val c = String.sub (s, String.size s - 1) in c = #"'" orelse Char.isDigit c end)
        then strip (String.substring (s, 0, String.size s - 1)) else s
    in strip n end
  fun isVector n = String.isSuffix "^(k)" n
  fun unionParts n = String.fields (fn c => c = #"/") n

  (* all metavariables of a term *)
  fun metasOf t : string list =
    let fun go (t, acc) =
          case t of
            Con (n, []) => if String.isPrefix "$" n then (let val m = String.extract (n, 1, NONE) in if List.exists (fn x => x = m) acc then acc else m :: acc end) else acc
          | Con (_, xs) => List.foldl go acc xs
          | Map kvs => mapFoldl (fn ((k, v), a) => go (v, go (k, a))) acc kvs
          | _ => acc
    in List.rev (go (t, [])) end

  fun kindName k = case k of KGen => "generator" | KFresh x => "fresh " ^ x | KFun true => "function"
                           | KFun false => "function(rev)" | KCheck => "check" | KDelayed => "check(delayed)"

  (* the other sections, kept as data for the backends and the census *)
  type basisEntry = {sem : string, kind : string, name : string, value : term option, text : string}
  type restriction = {name : string, warning : bool, text : string}
  (* a derived form (docs/spec.md, `derived`): its class, its text, and whether its header marks it `context`: a form the
     reference parser rewrites in context, over productions the grammar has, adding no production of its own *)
  type derivedForm = {cls : string, text : string, context : bool}
  (* a line of the `parsing` section (docs/spec.md): its kind word (precedence, longest, sequence, level, sharing,
     prefer), the rest of the line (continuation lines joined), and the file *)
  type parsingLine = {kind : string, text : string, file : string}
  type reading = {name : string, title : string, text : string,
                  engine : string,                 (* the form the engine takes, from a first body line `engine WORD` ("" when none) *)
                  section : string,                (* the book's section or rule it decides, from a body line `section TEXT` ("" when none) *)
                  programs : string,               (* the programs that show it, from a body line `programs NAMES` ("" when none) *)
                  book : string,                   (* for a reading a layer adds: the book's own position, from a body line `book TEXT` *)
                  layer : string}                  (* the layer that declared it (D12) *)
  type defineDecl = {head : string, builtin : bool, text : string}
end
