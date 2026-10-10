(* latex.sml -- print a loaded rule with the book's macro names (mac.tex). *)
structure Latex =
struct
  open Term Rules

  fun meta (n : string) : string =
    let
      val base = baseName n
      val deco = String.extract (n, String.size base, NONE)
      val deco = if String.isSuffix "^(k)" deco then String.substring (deco, 0, String.size deco - 4) ^ "^{(k)}" else deco
      val m = (case base of
                 "tau" => "\\tau" | "sigma" => "\\sigma" | "alpha" => "\\alpha" | "rho" => "\\varrho" | "theta" => "\\theta"
               | "Sigma" => "\\Sigma" | "Phi" => "\\Phi"
               | "C" => "\\C" | "E" => "\\E" | "VE" => "\\VE" | "TE" => "\\TE" | "SE" => "\\SE" | "T" => "\\T" | "U" => "\\U" | "B" => "\\B" | "F" => "\\F"
               | "tyvarseq" => "\\tyvarseq" | "valbind" => "\\valbind" | "strexp" => "\\strexp" | "funid" => "\\funid" | "dec" => "\\dec" | "exp" => "\\exp"
               | "sigexp" => "\\sigexp" | "strid" => "\\strid" | "funbind" => "\\funbind"
               | b => "\\mbox{\\it " ^ b ^ "}")
    in m ^ deco end

  fun paren t = (case t of Con ("@union", _) => "(" ^ lt t ^ ")" | Con ("@\\", _) => "(" ^ lt t ^ ")" | _ => lt t)
  and lt (t : term) : string =
    case t of
      Con (n, []) => if String.isPrefix "$" n then meta (String.extract (n, 1, NONE)) else n
    | Map ME => "\\emptyset"
    | Con ("@+", [a, b]) => "\\plusmap{" ^ lt a ^ "}{" ^ lt b ^ "}"
    | Con ("@(+)", [a, b]) => lt a ^ "\\oplus " ^ lt b
    | Con ("@Clos_", [c, vb, ve]) => "\\cl{" ^ lt c ^ "," ^ lt vb ^ "}{" ^ lt ve ^ "}"
    | Con ("@Clos", [ve]) => "\\cl{}{" ^ lt ve ^ "}"
    | Con ("@tyvars", [x]) => (case x of Con (n, []) => if String.isPrefix "$" n andalso String.isPrefix "tyvarseq" (String.extract (n, 1, NONE)) then "\\TyVarsFcn(" ^ lt x ^ ")" else "\\TyVarFcn" ^ lt x | _ => "\\TyVarFcn" ^ lt x)
    | Con ("@tynames", [x]) => "\\TyNamesFcn " ^ lt x
    | Con ("@inter", [a, b]) => paren a ^ "\\cap " ^ paren b
    | Con ("@union", [a, b]) => lt a ^ "\\cup " ^ lt b
    | Con ("@=", [a, b]) => lt a ^ "=" ^ lt b
    | Con ("@of", [Str c, x]) => "\\of{\\" ^ c ^ "}{" ^ lt x ^ "}"
    | Con ("@lookup", [_, x, y]) => lt x ^ "(" ^ lt y ^ ")"
    | Con ("@funsiginst", [phi, pat, e, e'']) => "\\funsiginst{" ^ lt phi ^ "}{}{" ^ lt pat ^ "}\\ ,\\ " ^ lt e ^ "\\succ " ^ lt e''
    | Con ("Sig", [tset, e]) => "(" ^ lt tset ^ ")" ^ lt e
    | Con ("Env", [Map ME, Map ME, x]) => lt x ^ "\\ \\In\\ \\Env"
    | Con ("tuple", xs) => "(" ^ String.concatWith "," (List.map lt xs) ^ ")"
    | Con ("@subset", [a, b]) => lt a ^ "\\subseteq " ^ lt b
    | Con ("@notin", [a, b]) => lt a ^ "\\notin " ^ lt b
    | Con (c, args) =>
        if String.isPrefix "dec/val tyvarseq valbind" c then "\\boxml{val $" ^ lt (List.nth (args, 0)) ^ "$ $" ^ lt (List.nth (args, 1)) ^ "$}"
        else if String.isPrefix "strexp/funid ( strexp )" c then "\\funappstr"
        else if Char.contains c #"/" then String.concatWith "\\ " (List.map lt args)
        else c ^ "(" ^ String.concatWith "," (List.map lt args) ^ ")"
    | _ => toString t

  fun judg (j : jcall) : string =
    String.concatWith "," (List.map lt (#ins j)) ^ "\\ts " ^ lt (#phrase j) ^ "\\ra " ^ String.concatWith "," (List.map lt (#outs j))

  (* the premises are laid out as the spec's lines: one array row per text line *)
  fun rule (r : Rules.rule) : string =
    let
      val premText = List.map (fn p => case p of PJ {text, ...} => text | PFam {text, ...} => text | PS {text, ...} => text) (#prems r)
      fun premLatex p = (case p of PJ {call, ...} => judg call | PFam {call, ...} => judg call ^ "\\ (1\\leq i\\leq k)" | PS {cond, ...} => lt cond)
      (* group premises by the source line they came from *)
      val lines = List.filter (fn l => l <> "----" andalso not (String.isPrefix "----" (String.concat (String.tokens Char.isSpace l)))) (#lines r)
      val premLines = List.take (lines, List.length lines - 1) handle Subscript => []
      fun onLine (text, line) = String.isSubstring (String.concat (String.tokens Char.isSpace (String.substring (text, 0, Int.min (12, String.size text))))) (String.concat (String.tokens Char.isSpace line))
      val rows = List.map (fn line => String.concatWith "\\qquad\n      " (List.mapPartial (fn p => let val t = (case p of PJ {text, ...} => text | PFam {text, ...} => text | PS {text, ...} => text) in if onLine (t, line) then SOME (premLatex p) else NONE end) (#prems r))) premLines
      val rows = List.filter (fn s => s <> "") rows
    in
      "\\begin{equation}        % " ^ #name r ^ "\n\\frac{\\begin{array}{l}\n      " ^ String.concatWith "\\\\\n      " rows ^
      "\n      \\end{array}}\n     {" ^ judg (#concl r) ^ "}\n\\end{equation}\n"
    end
end
