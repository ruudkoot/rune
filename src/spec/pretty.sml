(* pretty.sml -- print phrase terms in SML-like syntax (for derivation lines). *)
structure Pretty =
struct
  open Term
  fun cut (s, n) = if String.size s > n then String.substring (s, 0, n - 3) ^ "..." else s
  fun opt (t, f) = case deref t of Con ("<>", [x]) => f x | _ => ""
  fun id t = case deref t of Con ("long", xs) => String.concatWith "." (List.map id xs) | Str s => s | Int n => IntInf.toString n | t' => toString t'
  fun scon t = case deref t of
      Con ("scon", [Str "string", Str s]) => "\"" ^ String.toString s ^ "\""
    | Con ("scon", [Str "char", Int c]) => "#\"" ^ String.str (Char.chr (IntInf.toInt c)) ^ "\""
    | Con ("scon", [Str "word", Int w]) => "0w" ^ IntInf.toString w
    | Con ("scon", [Str "wstring", Con ("codes", cs)]) => "\"" ^ Scon.text (List.map (fn c => case deref c of Int n => IntInf.toInt n | _ => 0) cs) ^ "\""
    | Con ("scon", [Str "wchar", Int c]) => "#\"" ^ Scon.escape (IntInf.toInt c) ^ "\""
    | Con ("scon", [Str _, v]) => id v
    | Con ("scon", [k, v, _]) => scon (Con ("scon", [k, v]))      (* a constant a function of the library has read: its text *)
    | t' => toString t'
  fun phrase (t : term) : string =
    case deref t of
      Con (c, args) =>
        (case (c, args) of
           ("atexp/scon", [s]) => scon s
         | ("atexp/longvid", [v]) => id v
         | ("atexp/{ <exprow> }", [oo]) => "{" ^ opt (oo, phrase) ^ "}"
         | ("atexp/let dec in exp end", [d, e]) => "let " ^ phrase d ^ " in " ^ phrase e ^ " end"
         | ("atexp/( exp )", [e]) => "(" ^ phrase e ^ ")"
         | ("exprow/lab = exp <, exprow>", [l, e, oo]) => id l ^ " = " ^ phrase e ^ opt (oo, fn r => ", " ^ phrase r)
         | ("exp/atexp", [a]) => phrase a
         | ("exp/exp atexp", [f, a]) => phrase f ^ " " ^ phrase a
         | ("exp/exp : ty", [e, ty]) => phrase e ^ " : " ^ phrase ty
         | ("exp/exp handle match", [e, m]) => phrase e ^ " handle " ^ phrase m
         | ("exp/raise exp", [e]) => "raise " ^ phrase e
         | ("exp/fn match", [m]) => "fn " ^ phrase m
         | ("match/mrule <| match>", [r, oo]) => phrase r ^ opt (oo, fn m => " | " ^ phrase m)
         | ("mrule/pat => exp", [p, e]) => phrase p ^ " => " ^ phrase e
         | ("dec/val tyvarseq valbind", [tvs, vb]) => "val " ^ tyvarseq tvs ^ phrase vb
         | ("dec/datatype datbind", [db]) => "datatype " ^ phrase db
         | ("dec/exception exbind", [eb]) => "exception " ^ phrase eb
         | ("dec/local dec in dec end", [a, b]) => "local " ^ phrase a ^ " in " ^ phrase b ^ " end"
         | ("dec/open longstrid ... longstridn", [s]) => "open " ^ (case deref s of Con ("seq", xs) => String.concatWith " " (List.map id xs) | _ => phrase s)
         | ("dec/abstype datbind with dec end", [db, d]) => "abstype " ^ phrase db ^ " with " ^ phrase d ^ " end"
         | ("dec/datatype tycon = datatype longtycon", [tc, ltc]) => "datatype " ^ id tc ^ " = datatype " ^ id ltc
         | ("exbind/vid = longvid <and exbind>", [v, lv, oo]) => id v ^ " = " ^ id lv ^ opt (oo, fn eb => " and " ^ phrase eb)
         | ("ty/_", []) => "_"
         | ("dec/dec <;> dec", [a, b]) => phrase a ^ "; " ^ phrase b
         | ("dec/", []) => ""
         | ("valbind/pat = exp <and valbind>", [p, e, oo]) => phrase p ^ " = " ^ phrase e ^ opt (oo, fn v => " and " ^ phrase v)
         | ("valbind/rec valbind", [vb]) => "rec " ^ phrase vb
         | ("datbind/tyvarseq tycon = conbind <and datbind>", [tvs, tc, cb, oo]) => tyvarseq tvs ^ id tc ^ " = " ^ phrase cb ^ opt (oo, fn d => " and " ^ phrase d)
         | ("conbind/vid <of ty> <| conbind>", [v, oty, oo]) => id v ^ opt (oty, fn ty => " of " ^ phrase ty) ^ opt (oo, fn cb => " | " ^ phrase cb)
         | ("exbind/vid <of ty> <and exbind>", [v, oty, oo]) => id v ^ opt (oty, fn ty => " of " ^ phrase ty) ^ opt (oo, fn eb => " and " ^ phrase eb)
         | ("atpat/_", []) => "_"
         | ("atpat/scon", [s]) => scon s
         | ("atpat/longvid", [v]) => id v
         | ("atpat/{ <patrow> }", [oo]) => "{" ^ opt (oo, phrase) ^ "}"
         | ("atpat/( pat )", [p]) => "(" ^ phrase p ^ ")"
         | ("patrow/...", []) => "..."
         | ("patrow/lab = pat <, patrow>", [l, p, oo]) => id l ^ " = " ^ phrase p ^ opt (oo, fn r => ", " ^ phrase r)
         | ("pat/atpat", [a]) => phrase a
         | ("pat/longvid atpat", [v, a]) => id v ^ " " ^ phrase a
         | ("pat/pat : ty", [p, ty]) => phrase p ^ " : " ^ phrase ty
         | ("pat/vid <: ty> as pat", [v, oty, p]) => id v ^ opt (oty, fn ty => " : " ^ phrase ty) ^ " as " ^ phrase p
         | ("pat/$ atpat", [a]) => "$ " ^ phrase a
         | ("exp/$ atexp", [a]) => "$ " ^ phrase a
         | ("ty/tyvar", [v]) => toString v
         | ("ty/tyseq longtycon", [ts, tc]) => (case deref ts of Con ("tys", []) => "" | Con ("tys", [x]) => phrase x ^ " " | Con ("tys", xs) => "(" ^ String.concatWith ", " (List.map phrase xs) ^ ") " | _ => "") ^ id tc
         | ("ty/{ <tyrow> }", [oo]) => "{" ^ opt (oo, phrase) ^ "}"
         | ("ty/ty -> ty", [a, b]) => phrase a ^ " -> " ^ phrase b
         | ("ty/( ty )", [a]) => "(" ^ phrase a ^ ")"
         | ("tyrow/lab : ty <, tyrow>", [l, ty, oo]) => id l ^ " : " ^ phrase ty ^ opt (oo, fn r => ", " ^ phrase r)
         | ("strexp/struct strdec end", [d]) => "struct " ^ phrase d ^ " end"
         | ("strexp/longstrid", [s]) => id s
         | ("strexp/strexp : sigexp", [s, g]) => phrase s ^ " : " ^ phrase g
         | ("strexp/funid ( strexp )", [f, s]) => id f ^ " (" ^ phrase s ^ ")"
         | ("strdec/dec", [d]) => phrase d
         | ("strdec/structure strbind", [b]) => "structure " ^ phrase b
         | ("strdec/strdec <;> strdec", [a, b]) => phrase a ^ "; " ^ phrase b
         | ("strdec/", []) => ""
         | ("strbind/strid = strexp <and strbind>", [s, e, oo]) => id s ^ " = " ^ phrase e ^ opt (oo, fn b => " and " ^ phrase b)
         | ("funbind/funid ( strid : sigexp ) = strexp <and funbind>", [f, s, g, e, oo]) => id f ^ " (" ^ id s ^ " : " ^ phrase g ^ ") = " ^ phrase e ^ opt (oo, fn b => " and " ^ phrase b)
         | ("sigexp/sig spec end", [sp]) => "sig " ^ phrase sp ^ " end"
         | ("spec/val vid : ty <and spec>", [v, ty, oo]) => "val " ^ id v ^ " : " ^ phrase ty ^ opt (oo, fn s => " and " ^ phrase s)
         | ("spec/type tyvarseq tycon <and spec>", [tvs, tc, oo]) => "type " ^ tyvarseq tvs ^ id tc ^ opt (oo, fn s => " and " ^ phrase s)
         | ("spec/", []) => ""
         | ("spec/val valdesc", [d]) => "val " ^ phrase d
         | ("spec/type typdesc", [d]) => "type " ^ phrase d
         | ("spec/spec <;> spec", [a, b]) => phrase a ^ "; " ^ phrase b
         | ("valdesc/vid : ty <and valdesc>", [v, t, oo]) => id v ^ " : " ^ phrase t ^ opt (oo, fn d => " and " ^ phrase d)
         | ("typdesc/tyvarseq tycon <and typdesc>", [tvs, tc, oo]) => tyvarseq tvs ^ id tc ^ opt (oo, fn d => " and " ^ phrase d)
         | ("dec/type typbind", [tb]) => "type " ^ phrase tb
         | ("typbind/tyvarseq tycon = ty <and typbind>", [tvs, tc, t, oo]) => tyvarseq tvs ^ id tc ^ " = " ^ phrase t ^ opt (oo, fn d => " and " ^ phrase d)
         | ("tys", xs) => "(" ^ String.concatWith ", " (List.map phrase xs) ^ ")"
         | _ => toString t)
    | t' => toString t'
  and tyvarseq t = case deref t of Con ("tys", []) => "" | Con ("tys", [x]) => toString x ^ " " | Con ("tys", xs) => "(" ^ String.concatWith ", " (List.map toString xs) ^ ") " | _ => ""
end
