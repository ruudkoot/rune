(* The grammar of The Definition of Standard ML (Revised) as data: the full
   Core of Appendix B (Figures 20-23), Modules (Figures 6-8) with the derived
   forms of Figures 18-19, and Programs (Chapter 8 with Figure 18's `exp ;`).

   Each production is (name, "lhs ::= sym1 ... symn").  A symbol that is the
   left-hand side of some production is a nonterminal; every other symbol is a
   terminal class, matched against Rune's tokens by Classes.matches below.
   The book's optional phrases <...> are expanded into one production per
   choice and its iterated phrases x1 ... xn into helper nonterminals named
   after the row (exps1, pats1, ...); names ending in 1 are n >= 1, in 2 are
   n >= 2, in 0 are n >= 0.

   Readings that this transcription makes (each is stated in REPORT.md):
   - `infexp ::= infexp1 vid infexp2` is written as the book writes it; the
     terminal class infixvid is every vid unless the filter F-fixity is on.
   - fvalbind's infix clause forms come from the note under Figure 21; the
     <: ty> is per clause (Rossberg, Appendix A Fig. 17).
   - `=` is a vid in expressions only (Section 2.4: it may not be re-bound).
   - The spec derived forms `type ... = ty` and `type ... = ty and ...` of
     Figure 19 are one production over typbind (the `and` row is the n >= 2
     case of the first).
   - `sigexp where type ... and type ...` (Figure 19) is one production that
     consumes every `and type`. *)
structure Grammar =
struct
  val productions : (string * string) list = [
    (* Figure 20: expressions and matches *)
    ("atexp.scon",        "atexp ::= scon"),
    ("atexp.vid",         "atexp ::= nonfixlongvid"),
    ("atexp.opvid",       "atexp ::= op longvid"),
    ("atexp.record0",     "atexp ::= { }"),
    ("atexp.record",      "atexp ::= { exprow }"),
    ("atexp.select",      "atexp ::= # lab"),
    ("atexp.unit",        "atexp ::= ( )"),
    ("atexp.tuple",       "atexp ::= ( exp , exps1 )"),
    ("atexp.list0",       "atexp ::= [ ]"),
    ("atexp.list",        "atexp ::= [ exps1 ]"),
    ("atexp.seq",         "atexp ::= ( exp ; expseq1 )"),
    ("atexp.let",         "atexp ::= let dec in expseq1 end"),
    ("atexp.paren",       "atexp ::= ( exp )"),
    ("exps1.one",         "exps1 ::= exp"),
    ("exps1.more",        "exps1 ::= exp , exps1"),
    ("expseq1.one",       "expseq1 ::= exp"),
    ("expseq1.more",      "expseq1 ::= exp ; expseq1"),
    ("exprow.one",        "exprow ::= lab = exp"),
    ("exprow.more",       "exprow ::= lab = exp , exprow"),
    ("appexp.atexp",      "appexp ::= atexp"),
    ("appexp.app",        "appexp ::= appexp atexp"),
    ("infexp.appexp",     "infexp ::= appexp"),
    ("infexp.infix",      "infexp ::= infexp infixvid infexp"),
    ("exp.infexp",        "exp ::= infexp"),
    ("exp.typed",         "exp ::= exp : ty"),
    ("exp.andalso",       "exp ::= exp andalso exp"),
    ("exp.orelse",        "exp ::= exp orelse exp"),
    ("exp.handle",        "exp ::= exp handle match"),
    ("exp.raise",         "exp ::= raise exp"),
    ("exp.if",            "exp ::= if exp then exp else exp"),
    ("exp.while",         "exp ::= while exp do exp"),
    ("exp.case",          "exp ::= case exp of match"),
    ("exp.fn",            "exp ::= fn match"),
    ("match.one",         "match ::= mrule"),
    ("match.bar",         "match ::= mrule | match"),
    ("mrule",             "mrule ::= pat => exp"),
    (* Figure 21: declarations and bindings *)
    ("dec.val",           "dec ::= val tyvarseq valbind"),
    ("dec.fun",           "dec ::= fun tyvarseq fvalbind"),
    ("dec.type",          "dec ::= type typbind"),
    ("dec.datatype",      "dec ::= datatype datbind"),
    ("dec.datatype.withtype", "dec ::= datatype datbind withtype typbind"),
    ("dec.datatype.repl", "dec ::= datatype tycon = datatype longtycon"),
    ("dec.abstype",       "dec ::= abstype datbind with dec end"),
    ("dec.abstype.withtype", "dec ::= abstype datbind withtype typbind with dec end"),
    ("dec.exception",     "dec ::= exception exnbind"),
    ("dec.local",         "dec ::= local dec in dec end"),
    ("dec.open",          "dec ::= open longstrids1"),
    ("dec.empty",         "dec ::="),
    ("dec.seq",           "dec ::= dec dec"),
    ("dec.seqsemi",       "dec ::= dec ; dec"),
    ("dec.infix",         "dec ::= infix vids1"),
    ("dec.infixd",        "dec ::= infix digit vids1"),
    ("dec.infixr",        "dec ::= infixr vids1"),
    ("dec.infixrd",       "dec ::= infixr digit vids1"),
    ("dec.nonfix",        "dec ::= nonfix vids1"),
    ("longstrids1.one",   "longstrids1 ::= longstrid"),
    ("longstrids1.more",  "longstrids1 ::= longstrid longstrids1"),
    ("vids1.one",         "vids1 ::= pvid"),
    ("vids1.more",        "vids1 ::= pvid vids1"),
    ("valbind.plain",     "valbind ::= pat = exp"),
    ("valbind.and",       "valbind ::= pat = exp and valbind"),
    ("valbind.rec",       "valbind ::= rec valbind"),
    ("fvalbind.one",      "fvalbind ::= fclauses"),
    ("fvalbind.and",      "fvalbind ::= fclauses and fvalbind"),
    ("fclauses.one",      "fclauses ::= fclause"),
    ("fclauses.bar",      "fclauses ::= fclause | fclauses"),
    ("fclause.prefix",    "fclause ::= pnonfixvid atpats1 = exp"),
    ("fclause.prefix.ty", "fclause ::= pnonfixvid atpats1 : ty = exp"),
    ("fclause.opprefix",  "fclause ::= op pvid atpats1 = exp"),
    ("fclause.opprefix.ty", "fclause ::= op pvid atpats1 : ty = exp"),
    ("fclause.infix",     "fclause ::= atpat pinfixvid atpat = exp"),
    ("fclause.infix.ty",  "fclause ::= atpat pinfixvid atpat : ty = exp"),
    ("fclause.pinfix",    "fclause ::= ( atpat pinfixvid atpat ) atpats0 = exp"),
    ("fclause.pinfix.ty", "fclause ::= ( atpat pinfixvid atpat ) atpats0 : ty = exp"),
    ("atpats1.one",       "atpats1 ::= atpat"),
    ("atpats1.more",      "atpats1 ::= atpat atpats1"),
    ("atpats0.none",      "atpats0 ::="),
    ("atpats0.more",      "atpats0 ::= atpat atpats0"),
    ("typbind.one",       "typbind ::= tyvarseq tycon = ty"),
    ("typbind.and",       "typbind ::= tyvarseq tycon = ty and typbind"),
    ("datbind.one",       "datbind ::= tyvarseq tycon = constrs"),
    ("datbind.and",       "datbind ::= tyvarseq tycon = constrs and datbind"),
    ("constrs.one",       "constrs ::= conbind"),
    ("constrs.bar",       "constrs ::= conbind | constrs"),
    ("conbind.plain",     "conbind ::= opvid"),
    ("conbind.of",        "conbind ::= opvid of ty"),
    ("opvid.plain",       "opvid ::= pvid"),
    ("opvid.op",          "opvid ::= op pvid"),
    ("exnbind.one",       "exnbind ::= exnb"),
    ("exnbind.and",       "exnbind ::= exnb and exnbind"),
    ("exnb.plain",        "exnb ::= opvid"),
    ("exnb.of",           "exnb ::= opvid of ty"),
    ("exnb.eq",           "exnb ::= opvid = oplongpvid"),
    (* Figure 22: patterns *)
    ("atpat.wild",        "atpat ::= _"),
    ("atpat.scon",        "atpat ::= scon"),
    ("atpat.vid",         "atpat ::= oplongpvid"),
    ("atpat.record0",     "atpat ::= { }"),
    ("atpat.record",      "atpat ::= { patrow }"),
    ("atpat.unit",        "atpat ::= ( )"),
    ("atpat.tuple",       "atpat ::= ( pat , pats1 )"),
    ("atpat.list0",       "atpat ::= [ ]"),
    ("atpat.list",        "atpat ::= [ pats1 ]"),
    ("atpat.paren",       "atpat ::= ( pat )"),
    ("pats1.one",         "pats1 ::= pat"),
    ("pats1.more",        "pats1 ::= pat , pats1"),
    ("patrow.wild",       "patrow ::= ..."),
    ("patrow.field",      "patrow ::= lab = pat"),
    ("patrow.field.more", "patrow ::= lab = pat , patrow"),
    ("patrow.var",        "patrow ::= pvid"),
    ("patrow.var.more",   "patrow ::= pvid , patrow"),
    ("patrow.var.ty",     "patrow ::= pvid : ty"),
    ("patrow.var.ty.more", "patrow ::= pvid : ty , patrow"),
    ("patrow.var.as",     "patrow ::= pvid as pat"),
    ("patrow.var.as.more", "patrow ::= pvid as pat , patrow"),
    ("patrow.var.ty.as",  "patrow ::= pvid : ty as pat"),
    ("patrow.var.ty.as.more", "patrow ::= pvid : ty as pat , patrow"),
    ("pat.atpat",         "pat ::= atpat"),
    ("pat.con",           "pat ::= oplongpvid atpat"),
    ("pat.infix",         "pat ::= pat pinfixvid pat"),
    ("pat.typed",         "pat ::= pat : ty"),
    ("pat.layered",       "pat ::= opvid as pat"),
    ("pat.layered.ty",    "pat ::= opvid : ty as pat"),
    ("oplongpvid.plain",  "oplongpvid ::= pnonfixlongvid"),
    ("oplongpvid.op",     "oplongpvid ::= op plongvid"),
    (* Figure 23: type expressions *)
    ("ty.tyvar",          "ty ::= tyvar"),
    ("ty.record0",        "ty ::= { }"),
    ("ty.record",         "ty ::= { tyrow }"),
    ("ty.con",            "ty ::= tyseq longtycon"),
    ("ty.tuple",          "ty ::= ty * tystar"),
    ("tystar.one",        "tystar ::= ty"),
    ("tystar.more",       "tystar ::= ty * tystar"),
    ("ty.fun",            "ty ::= ty -> ty"),
    ("ty.paren",          "ty ::= ( ty )"),
    ("tyrow.one",         "tyrow ::= lab : ty"),
    ("tyrow.more",        "tyrow ::= lab : ty , tyrow"),
    ("tyseq.empty",       "tyseq ::="),
    ("tyseq.one",         "tyseq ::= ty"),
    ("tyseq.paren1",      "tyseq ::= ( ty )"),
    ("tyseq.paren",       "tyseq ::= ( ty , tys1 )"),
    ("tys1.one",          "tys1 ::= ty"),
    ("tys1.more",         "tys1 ::= ty , tys1"),
    ("tyvarseq.empty",    "tyvarseq ::="),
    ("tyvarseq.one",      "tyvarseq ::= tyvar"),
    ("tyvarseq.paren",    "tyvarseq ::= ( tyvars1 )"),
    ("tyvars1.one",       "tyvars1 ::= tyvar"),
    ("tyvars1.more",      "tyvars1 ::= tyvar , tyvars1"),
    (* Figure 6: structure and signature expressions, with Figure 18/19 *)
    ("strexp.struct",     "strexp ::= struct strdec end"),
    ("strexp.longstrid",  "strexp ::= longstrid"),
    ("strexp.transp",     "strexp ::= strexp : sigexp"),
    ("strexp.opaque",     "strexp ::= strexp :> sigexp"),
    ("strexp.app",        "strexp ::= funid ( strexp )"),
    ("strexp.appdec",     "strexp ::= funid ( strdec )"),
    ("strexp.let",        "strexp ::= let strdec in strexp end"),
    ("strdec.dec",        "strdec ::= dec"),
    ("strdec.structure",  "strdec ::= structure strbind"),
    ("strdec.local",      "strdec ::= local strdec in strdec end"),
    ("strdec.empty",      "strdec ::="),
    ("strdec.seq",        "strdec ::= strdec strdec"),
    ("strdec.seqsemi",    "strdec ::= strdec ; strdec"),
    ("strbind.one",       "strbind ::= strb"),
    ("strbind.and",       "strbind ::= strb and strbind"),
    ("strb.plain",        "strb ::= strid = strexp"),
    ("strb.transp",       "strb ::= strid : sigexp = strexp"),
    ("strb.opaque",       "strb ::= strid :> sigexp = strexp"),
    ("sigexp.sig",        "sigexp ::= sig spec end"),
    ("sigexp.sigid",      "sigexp ::= sigid"),
    ("sigexp.where",      "sigexp ::= sigexp where type tyreal"),
    ("sigexp.whereand",   "sigexp ::= sigexp where type tyreal and type tyreals1"),
    ("tyreal",            "tyreal ::= tyvarseq longtycon = ty"),
    ("tyreals1.one",      "tyreals1 ::= tyreal"),
    ("tyreals1.more",     "tyreals1 ::= tyreal and type tyreals1"),
    ("sigdec",            "sigdec ::= signature sigbind"),
    ("sigbind.one",       "sigbind ::= sigid = sigexp"),
    ("sigbind.and",       "sigbind ::= sigid = sigexp and sigbind"),
    (* Figure 7: specifications, with Figure 19 *)
    ("spec.val",          "spec ::= val valdesc"),
    ("spec.type",         "spec ::= type typdesc"),
    ("spec.eqtype",       "spec ::= eqtype typdesc"),
    ("spec.datatype",     "spec ::= datatype datdesc"),
    ("spec.datatype.repl", "spec ::= datatype tycon = datatype longtycon"),
    ("spec.exception",    "spec ::= exception exndesc"),
    ("spec.structure",    "spec ::= structure strdesc"),
    ("spec.include",      "spec ::= include sigexp"),
    ("spec.include.ids",  "spec ::= include sigids1"),
    ("spec.empty",        "spec ::="),
    ("spec.seq",          "spec ::= spec spec"),
    ("spec.seqsemi",      "spec ::= spec ; spec"),
    ("spec.sharing",      "spec ::= spec sharing type longtycons2"),
    ("spec.sharingstr",   "spec ::= spec sharing longstrids2"),
    ("spec.typeabbr",     "spec ::= type typbind"),
    ("sigids1.one",       "sigids1 ::= sigid"),
    ("sigids1.more",      "sigids1 ::= sigid sigids1"),
    ("longtycons2.two",   "longtycons2 ::= longtycon = longtycon"),
    ("longtycons2.more",  "longtycons2 ::= longtycon = longtycons2"),
    ("longstrids2.two",   "longstrids2 ::= longstrid = longstrid"),
    ("longstrids2.more",  "longstrids2 ::= longstrid = longstrids2"),
    ("valdesc.one",       "valdesc ::= pvid : ty"),
    ("valdesc.and",       "valdesc ::= pvid : ty and valdesc"),
    ("typdesc.one",       "typdesc ::= tyvarseq tycon"),
    ("typdesc.and",       "typdesc ::= tyvarseq tycon and typdesc"),
    ("datdesc.one",       "datdesc ::= tyvarseq tycon = condesc"),
    ("datdesc.and",       "datdesc ::= tyvarseq tycon = condesc and datdesc"),
    ("condesc.one",       "condesc ::= cond"),
    ("condesc.bar",       "condesc ::= cond | condesc"),
    ("cond.plain",        "cond ::= pvid"),
    ("cond.of",           "cond ::= pvid of ty"),
    ("exndesc.one",       "exndesc ::= exnd"),
    ("exndesc.and",       "exndesc ::= exnd and exndesc"),
    ("exnd.plain",        "exnd ::= pvid"),
    ("exnd.of",           "exnd ::= pvid of ty"),
    ("strdesc.one",       "strdesc ::= strid : sigexp"),
    ("strdesc.and",       "strdesc ::= strid : sigexp and strdesc"),
    (* Figure 8: functors and top-level declarations, with Figure 18 *)
    ("fundec",            "fundec ::= functor funbind"),
    ("funbind.one",       "funbind ::= funb"),
    ("funbind.and",       "funbind ::= funb and funbind"),
    ("funb.plain",        "funb ::= funid ( strid : sigexp ) = strexp"),
    ("funb.transp",       "funb ::= funid ( strid : sigexp ) : sigexp = strexp"),
    ("funb.opaque",       "funb ::= funid ( strid : sigexp ) :> sigexp = strexp"),
    ("funb.spec",         "funb ::= funid ( spec ) = strexp"),
    ("funb.spec.transp",  "funb ::= funid ( spec ) : sigexp = strexp"),
    ("funb.spec.opaque",  "funb ::= funid ( spec ) :> sigexp = strexp"),
    ("topdec.strdec",     "topdec ::= strdec"),
    ("topdec.strdec.seq", "topdec ::= strdec topdec"),
    ("topdec.sigdec",     "topdec ::= sigdec"),
    ("topdec.sigdec.seq", "topdec ::= sigdec topdec"),
    ("topdec.fundec",     "topdec ::= fundec"),
    ("topdec.fundec.seq", "topdec ::= fundec topdec"),
    (* Chapter 8: programs, with Figure 18's `exp ;` *)
    ("program.topdec",    "program ::= topdec ;"),
    ("program.topdec.more", "program ::= topdec ; program"),
    ("program.exp",       "program ::= exp ;"),
    ("program.exp.more",  "program ::= exp ; program"),
    ("start",             "start ::= program")]

  (* ---- Attributes of derivations ---------------------------------------
     A derivation carries a small integer attribute, computed left to right
     over its children by `step`; the filters below test it.  The bits:
       exp and match: bits 0-3 the form's level in Figure 20's order of
         decreasing precedence (infexp 0, typed 1, andalso 2, orelse 3,
         handle 4, raise 5, if 6, while 7, case 8, fn 9); OPEN (16) when the
         right spine ends in a form that extends as far right as possible;
         ENDSMATCH (32) when it ends in a match.
       infexp and pat (infix): the class of the operator, 0 for none, else
         1 + 2 * precedence + (1 if right-associative).
       ty: 1 tuple, 2 function, 3 type construction, 0 other.
       dec, strdec, spec sequences: RIGHTEMPTY (1) when the right member is
         the empty declaration; HASSEMI (2) when a `;` joins the sequence at
         its top level. *)
  val OPEN = 16
  val ENDSMATCH = 32
  val RIGHTEMPTY = 1
  val HASSEMI = 2
  val ANY = ~1   (* the attribute of an infinite family of derivations *)

  fun level a = a mod 16
  fun isOpen a = a div 16 mod 2 = 1
  fun endsMatch a = a div 32 mod 2 = 1
  fun opPrec c = (c - 1) div 2
  fun opRight c = (c - 1) mod 2 = 1

  datatype child = NT of string * int   (* production name, attribute *)
                 | TT of int            (* the operator class of a terminal *)

  fun attrOf (NT (_, a)) = a | attrOf (TT c) = c
  fun isProd (NT (p, _), q) = p = q | isProd _ = false

  (* stepFor production = fn (child index, accumulated attribute, child) =>
     the attribute after that child; the production name is matched once. *)
  fun bits a = a div 16 * 16                       (* the OPEN and ENDSMATCH bits *)
  fun matchBit a = if endsMatch a then ENDSMATCH else 0
  fun hasSemi a = a div 2 mod 2 = 1
  fun seqStep (empty, last) (i, acc, c) =
    let val a = attrOf c in
      if a = ANY orelse acc = ANY then ANY
      else if i = 0 then (if last = 2 orelse hasSemi a then HASSEMI else 0)
      else if i = last then
        (if hasSemi acc orelse hasSemi a then HASSEMI else 0) + (if isProd (c, empty) then RIGHTEMPTY else 0)
      else acc
    end
  fun guard f (i, acc, c) = if attrOf c = ANY orelse acc = ANY then ANY else f (i, acc, c)
  fun stepFor (p : string) : int * int * child -> int =
    case p of
      "exp.infexp" => guard (fn _ => 0)
    | "exp.typed" => guard (fn _ => 1)
    | "exp.andalso" => guard (fn (i, acc, c) => if i = 2 then 2 + bits (attrOf c) else acc)
    | "exp.orelse" => guard (fn (i, acc, c) => if i = 2 then 3 + bits (attrOf c) else acc)
    | "exp.handle" => guard (fn _ => 4 + OPEN + ENDSMATCH)
    | "exp.raise" => guard (fn (i, acc, c) => if i = 1 then 5 + OPEN + matchBit (attrOf c) else acc)
    | "exp.if" => guard (fn (i, acc, c) => if i = 5 then 6 + OPEN + matchBit (attrOf c) else acc)
    | "exp.while" => guard (fn (i, acc, c) => if i = 3 then 7 + OPEN + matchBit (attrOf c) else acc)
    | "exp.case" => guard (fn _ => 8 + OPEN + ENDSMATCH)
    | "exp.fn" => guard (fn _ => 9 + OPEN + ENDSMATCH)
    | "match.one" => guard (fn (_, _, c) => attrOf c)
    | "match.bar" => guard (fn (i, acc, c) => if i = 2 then attrOf c else acc)
    | "mrule" => guard (fn (i, acc, c) => if i = 2 then attrOf c else acc)
    | "infexp.infix" => guard (fn (i, acc, c) => case i of 0 => attrOf c | 1 => acc + attrOf c * 32 | _ => acc div 32)
    | "pat.infix" => guard (fn (i, acc, c) => case i of 0 => attrOf c | 1 => acc + attrOf c * 32 | _ => acc div 32)
    | "ty.tuple" => guard (fn _ => 1)
    | "ty.fun" => guard (fn _ => 2)
    | "ty.con" => guard (fn _ => 3)
    | "dec.seq" => seqStep ("dec.empty", 1)
    | "dec.seqsemi" => seqStep ("dec.empty", 2)
    | "strdec.seq" => seqStep ("strdec.empty", 1)
    | "strdec.seqsemi" => seqStep ("strdec.empty", 2)
    | "spec.seq" => seqStep ("spec.empty", 1)
    | "spec.seqsemi" => seqStep ("spec.empty", 2)
    | "strdec.dec" => guard (fn (_, _, c) => if hasSemi (attrOf c) then HASSEMI else 0)
    | _ => guard (fn _ => 0)

  (* ---- The named filters ------------------------------------------------
     prune: (parent production, child index, forbidden child productions),
       a restriction on the grammar's trees applied while the chart is built;
     pruneEmpty: (parent production, child index) where a child over an empty
       span is forbidden, also applied while the chart is built;
     disable: productions removed from the grammar;
     attr: (parent, child index, predicate over (accumulated attribute,
       child attribute)), applied to derivations while counting;
     fixity: whether the terminal classes infixvid/nonfixvid consult the
       fixity environment. *)
  type filter = {name : string, desc : string,
                 prune : (string * int * string list) list,
                 pruneEmpty : (string * int) list,
                 disable : string list,
                 attr : (string * int * (int * int -> bool)) list,
                 fixity : bool}

  fun seqPrune nt = [
    (nt ^ ".seq", 1, [nt ^ ".seq", nt ^ ".seqsemi"]),
    (nt ^ ".seqsemi", 2, [nt ^ ".seq", nt ^ ".seqsemi"])]
  fun seqEmpty nt = [(nt ^ ".seq", 0), (nt ^ ".seq", 1)]
  fun seqAttr nt = [(nt ^ ".seq", 0, fn (_, a) => a = ANY orelse a mod 2 = 0)]

  fun okLeft (c, opc) =
    c = 0 orelse opPrec c > opPrec opc
    orelse (opPrec c = opPrec opc andalso not (opRight c) andalso not (opRight opc))
  fun okRight (c, opc) =
    c = 0 orelse opPrec c > opPrec opc
    orelse (opPrec c = opPrec opc andalso opRight c andalso opRight opc)
  fun precOK (acc, a) =
    acc = ANY orelse a = ANY orelse
    let val c0 = acc mod 32 and opc = acc div 32 in okLeft (c0, opc) andalso okRight (a, opc) end

  fun closedBelow l (_, a) = a = ANY orelse (not (isOpen a) andalso level a < l)
  fun closedUpTo l (_, a) = a = ANY orelse (not (isOpen a) andalso level a <= l)
  fun rightOperand l (_, a) = a = ANY orelse isOpen a orelse level a <= l

  val filters : filter list = [
    {name = "F-fixity",
     desc = "an identifier is an infix operator only if it has infix status: the initial basis plus every infix/infixr/nonfix directive earlier in the file, scoping ignored; a non-infixed occurrence of an infix identifier needs op",
     prune = [], pruneEmpty = [], disable = [], attr = [], fixity = true},
    {name = "F-prec",
     desc = "the precedences and associativities of the fixity environment over the flat infix sequence (Section 2.6), for expressions and patterns",
     prune = [], pruneEmpty = [], disable = [],
     attr = [("infexp.infix", 2, precOK), ("pat.infix", 2, precOK)], fixity = false},
    {name = "F-longest",
     desc = "the conventions of Appendix B: alternatives in decreasing precedence, L/R, and each iterated construct (match, prefix forms, types) extends as far right as possible",
     prune = [("ty.tuple", 0, ["ty.tuple", "ty.fun"]), ("tystar.one", 0, ["ty.tuple", "ty.fun"]),
              ("tystar.more", 0, ["ty.tuple", "ty.fun"]), ("ty.fun", 0, ["ty.fun"]),
              ("tyseq.one", 0, ["ty.tuple", "ty.fun"]),
              ("pat.infix", 0, ["pat.typed", "pat.layered", "pat.layered.ty"]), ("pat.infix", 2, ["pat.typed"]),
              ("pat.typed", 0, ["pat.layered", "pat.layered.ty"])],
     pruneEmpty = [], disable = [],
     attr = [("exp.typed", 0, closedUpTo 1),
             ("exp.andalso", 0, closedBelow 2), ("exp.andalso", 2, rightOperand 2),
             ("exp.orelse", 0, closedBelow 3), ("exp.orelse", 2, rightOperand 3),
             ("exp.handle", 0, fn (_, a) => a = ANY orelse not (isOpen a)),
             ("match.bar", 0, fn (_, a) => a = ANY orelse not (endsMatch a))],
     fixity = false},
    {name = "F-seq",
     desc = "dec, strdec, spec and topdec sequences associate to the left; the empty declaration stands alone or beside a `;` (no member of a juxtaposed sequence, and no member of a topdec sequence, is empty)",
     prune = seqPrune "dec" @ seqPrune "strdec" @ seqPrune "spec",
     pruneEmpty = seqEmpty "dec" @ seqEmpty "strdec" @ seqEmpty "spec"
                  @ [("topdec.strdec.seq", 0), ("topdec.strdec.seq", 1), ("topdec.sigdec.seq", 1), ("topdec.fundec.seq", 1)],
     disable = [],
     attr = seqAttr "dec" @ seqAttr "strdec" @ seqAttr "spec", fixity = false},
    {name = "F-topsemi",
     desc = "Figure 8's restriction: no topdec contains, as an initial segment, a strdec followed by a semicolon",
     prune = [], pruneEmpty = [], disable = [],
     attr = [("topdec.strdec", 0, fn (_, a) => a = ANY orelse a div 2 mod 2 = 0),
             ("topdec.strdec.seq", 0, fn (_, a) => a = ANY orelse a div 2 mod 2 = 0)],
     fixity = false},
    {name = "F-sharing",
     desc = "Rossberg's rule for Figure 7: sequential and sharing specifications are left-associative at one level (the spec2 of a sequence is not a sharing spec), and a sharing spec's spec is not empty",
     prune = [("spec.seq", 1, ["spec.sharing", "spec.sharingstr"]), ("spec.seqsemi", 2, ["spec.sharing", "spec.sharingstr"]),
              ("spec.sharing", 0, ["spec.empty"]), ("spec.sharingstr", 0, ["spec.empty"])],
     pruneEmpty = [], disable = [], attr = [], fixity = false},
    {name = "F-derived",
     desc = "where two productions accept the same text with one meaning the base one is kept: `include sigid` is include sigexp, not the n = 1 case of Figure 19's include sigid1 ... sigidn; `( ty )` in a tyseq is a parenthesised type, not a one-element sequence",
     prune = [("spec.include.ids", 1, ["sigids1.one"])],
     pruneEmpty = [], disable = ["tyseq.paren1"], attr = [], fixity = false},
    {name = "F-level",
     desc = "a core declaration at structure level is a strdec of its own (strdec ::= dec is not a sequence, the empty dec or local), and a strdec at top level is a topdec of its own",
     prune = [("strdec.dec", 0, ["dec.seq", "dec.seqsemi", "dec.empty", "dec.local"]),
              ("topdec.strdec", 0, ["strdec.seq", "strdec.seqsemi"]),
              ("topdec.strdec.seq", 0, ["strdec.seq", "strdec.seqsemi"])],
     pruneEmpty = [], disable = [], attr = [], fixity = false}]
end

(* The terminal classes over Rune's tokens.  `fix pos name` gives the fixity
   of name at token position pos: NONE for nonfix, SOME (precedence, right)
   otherwise; `fixityOn` says whether F-fixity is active. *)
structure Classes =
struct
  open Token
  fun isAlphaId s = s <> "" andalso Char.isAlpha (String.sub (s, 0))

  fun isReserved t =
    case t of
      ID _ => false | LONGID _ => false | TYVAR _ => false | INT _ => false | WORD _ => false
    | REAL _ => false | STRING _ => false | WIDESTRING _ => false | CHAR _ => false
    | PRIM => false | OVERLOAD => false | EOF => false | _ => true

  val classes = ["scon", "tyvar", "vid", "pvid", "infixvid", "pinfixvid", "nonfixvid", "pnonfixvid",
                 "longvid", "plongvid", "nonfixlongvid", "pnonfixlongvid", "tycon", "longtycon",
                 "strid", "sigid", "funid", "longstrid", "lab", "*", "digit"]

  fun matches (fixityOn : bool, fix : int -> string -> (int * bool) option) (cls : string, t : token, pos : int) : bool =
    let
      fun infixAt s = not fixityOn orelse isSome (fix pos s)
      fun nonfixAt s = not fixityOn orelse not (isSome (fix pos s))
    in
      case (cls, t) of
        ("scon", INT _) => true | ("scon", WORD _) => true | ("scon", REAL _) => true
      | ("scon", STRING _) => true | ("scon", WIDESTRING _) => true | ("scon", CHAR _) => true
      | ("tyvar", TYVAR _) => true
      | ("vid", ID _) => true | ("vid", EQUALS) => true
      | ("pvid", ID _) => true
      | ("infixvid", ID s) => infixAt s | ("infixvid", EQUALS) => infixAt "="
      | ("pinfixvid", ID s) => infixAt s
      | ("nonfixvid", ID s) => nonfixAt s | ("nonfixvid", EQUALS) => nonfixAt "="
      | ("pnonfixvid", ID s) => nonfixAt s
      | ("longvid", ID _) => true | ("longvid", EQUALS) => true | ("longvid", LONGID _) => true
      | ("plongvid", ID _) => true | ("plongvid", LONGID _) => true
      | ("nonfixlongvid", ID s) => nonfixAt s | ("nonfixlongvid", EQUALS) => nonfixAt "="
      | ("nonfixlongvid", LONGID _) => true
      | ("pnonfixlongvid", ID s) => nonfixAt s | ("pnonfixlongvid", LONGID _) => true
      | ("tycon", ID s) => s <> "*"
      | ("longtycon", ID s) => s <> "*" | ("longtycon", LONGID (_, s)) => s <> "*"
      | ("strid", ID s) => isAlphaId s | ("sigid", ID s) => isAlphaId s | ("funid", ID s) => isAlphaId s
      | ("longstrid", ID s) => isAlphaId s | ("longstrid", LONGID (_, s)) => isAlphaId s
      | ("lab", ID _) => true | ("lab", INT i) => i > 0
      | ("*", ID "*") => true
      | ("digit", INT i) => i >= 0 andalso i <= 9
      | _ => isReserved t andalso cls = Token.toString t
    end

  (* The class of an operator token: 1 + 2 * precedence + right. *)
  fun opClass (fix : int -> string -> (int * bool) option) (t : token, pos : int) : int =
    let val name = case t of ID s => s | EQUALS => "=" | _ => ""
    in case fix pos name of SOME (p, r) => 1 + 2 * p + (if r then 1 else 0) | NONE => 1 end
end
