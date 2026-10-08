// =====================================================================
// N-P3-k.k -- specimen N of The Definition of Standard ML (Revised)
// in the K Framework (P3, rewriting).  TEXT ONLY: not kompiled.
//
// Reading guide
//   // [n]      the lines that encode the book's rule (n); nothing else
//              counts as "rule text" in measure-P3.md
//   // [n:I]    rule (n) is absorbed by a K sort injection (no text)
//   // [eng]    engine text the book does not have (unification, frames,
//              restores, heating contexts, the packet-unwinding rule)
//   //?         syntax I am not certain current K (7.x) accepts
//
// The definition is two K definitions sharing one syntax module:
//   kompile N-P3-k.k --main-module SML-N-STATIC   --syntax-module SML-N-SYNTAX
//   kompile N-P3-k.k --main-module SML-N-DYNAMIC  --syntax-module SML-N-SYNTAX
// (K has one configuration per definition; a big-step "static then
// dynamic" pipeline is two krun's.)
// =====================================================================

requires "domains.md"

// ---------------------------------------------------------------------
// 2  Syntax of the Core, Figures 2-4 (plus 6-8 for the Modules slice)
// ---------------------------------------------------------------------
module SML-N-SYNTAX
  imports DOMAINS-SYNTAX

  // 2.4 identifier classes.  K has one token sort Id; the classes are
  // subsorts of it, so `x` parses as VId, TyCon, StrId ... by context.
  syntax SymId    ::= r"[-+*/<>=^:!@#$%&~`\\|?]+"    [token]       //? symbolic ids
  syntax VId      ::= Id | SymId
  syntax Lab      ::= Id | Int
  syntax TyCon    ::= Id
  syntax TyVar    ::= r"'[a-zA-Z0-9_']+"             [token]
  syntax StrId    ::= Id
  syntax FunId    ::= Id
  syntax LongVId   ::= VId   | StrId "." LongVId
  syntax LongTyCon ::= TyCon | StrId "." LongTyCon
  syntax LongStrId ::= StrId | StrId "." LongStrId
  syntax SCon     ::= Int | String

  // Figure 2/4: expressions, matches, declarations, bindings.
  // `[strict]`/`[seqstrict]` here = the evaluation order both semantics
  // share (left-to-right, Section 6.7 state convention).  Where the two
  // semantics evaluate different subphrases (handle, fn, mrule, val,
  // valbind) the strictness is a `context` in the semantic module.
  syntax AtExp  ::= SCon
                  | LongVId
                  | "op" LongVId                         [macro]
                  | "{" "}"
                  | "{" ExpRow "}"                       [strict]
                  | "let" Dec "in" Exp "end"             [strict(1)]
                  | "(" Exp ")"                          [strict]
  syntax ExpRow ::= Lab "=" Exp                          [strict(2)]
                  | Lab "=" Exp "," ExpRow               [seqstrict(2,3)]
  syntax Exp    ::= AtExp
                  | Exp AtExp                            [seqstrict, left]
                  > "raise" Exp                          [strict]
                  > "fn" Match
                  > Exp "handle" Match
  syntax Match  ::= MRule | MRule "|" Match              [right]
  syntax MRule  ::= Pat "=>" Exp
  syntax Dec    ::= "val" TyVarSeq ValBind
                  | "datatype" DatBind
                  | "exception" ExBind
                  | Dec ";" Dec                          [strict(1), left]
                  | Dec Dec                              [macro, left]
                  | ".Dec"                                             //? empty production
  syntax ValBind ::= Pat "=" Exp "and" ValBind
                   | Pat "=" Exp                         [macro]     // <and valbind> absent
                   | "rec" ValBind
                   | ".ValBind"
  syntax DatBind ::= TyVarSeq TyCon "=" ConBind "and" DatBind
                   | TyVarSeq TyCon "=" ConBind          [macro]
                   | ".DatBind"
  syntax ConBind ::= "op" VId                           [macro]
                   | "op" VId "of" Ty                   [macro]
                   | VId | VId "of" Ty
                   | VId "|" ConBind | VId "of" Ty "|" ConBind
  syntax ExBind  ::= VId | VId "of" Ty
                   | VId "and" ExBind | VId "of" Ty "and" ExBind
                   | "op" VId                           [macro]
                   | "op" VId "of" Ty                   [macro]
  // Figure 3: patterns.  (`_` is K's anonymous variable, hence a klabel.)
  syntax AtPat  ::= "_"                                  [klabel(wildPat), symbol] //?
                  | SCon
                  | LongVId
                  | "op" LongVId                         [macro]
                  | "{" "}" | "{" PatRow "}"
                  | "(" Pat ")"
  syntax PatRow ::= "..." | Lab "=" Pat | Lab "=" Pat "," PatRow
  syntax Pat    ::= AtPat
                  | LongVId AtPat
                  | Pat ":" Ty
                  | VId "as" Pat | VId ":" Ty "as" Pat
                  | "op" LongVId AtPat                   [macro]
                  | "op" VId "as" Pat                    [macro]
  syntax Ty     ::= TyVar
                  | TySeq LongTyCon
                  | Ty "->" Ty                           [right]
                  | "(" Ty ")"                           [bracket]
  syntax TySeq  ::= Ty | "" | "(" Tys ")"                                //? empty
  syntax Tys    ::= Ty "," Ty | Ty "," Tys
  syntax TyVarSeq ::= TyVar | "" | "(" TyVars ")"                        //? empty
  syntax TyVars ::= TyVar | TyVar "," TyVars

  // Figure 6-8, the Modules slice
  syntax StrExp ::= "struct" StrDec "end"                [strict]
                  | LongStrId
                  | StrExp ":" SigExp                    [seqstrict]
                  | FunId "(" StrExp ")"                 [strict(2)]
  syntax StrDec ::= Dec | "structure" StrBind | StrDec ";" StrDec | ".StrDec"
  syntax StrBind ::= StrId "=" StrExp | StrId "=" StrExp "and" StrBind
  syntax SigExp                                        // elaborated outside N (rules 62-65)
  syntax FunBind ::= FunId "(" StrId ":" SigExp ")" "=" StrExp "and" FunBind
                   | FunId "(" StrId ":" SigExp ")" "=" StrExp   [macro]
                   | ".FunBind"
  syntax TopDec ::= StrDec | "functor" FunBind | TopDec TopDec [left]

  // Appendix A, Figure 15/17: derived forms, as macros (expanded before
  // either semantics runs; this is exactly the book's status for them).
  syntax Exp    ::= "case" Exp "of" Match                [macro]
                  | "if" Exp "then" Exp "else" Exp       [macro]
                  | "(" Exp ";" Exp ")"                  [macro]
                  | Exp "+" Exp [macro, left]  | Exp "-" Exp [macro, left]
                  | Exp "*" Exp [macro, left]  | Exp "<" Exp [macro, non-assoc]
                  | Exp "=" Exp [macro, non-assoc] | Exp "^" Exp [macro, left]
                  | Exp "::" Exp [macro, right] | Exp ":=" Exp [macro, non-assoc]
  syntax AtExp  ::= "(" Exp "," Exps ")"                  [macro]       // tuples, n >= 2
  syntax Exps   ::= Exp | Exp "," Exps
  syntax AtPat  ::= "(" Pat "," Pats ")"                  [macro]
  syntax Pats   ::= Pat | Pat "," Pats
  syntax Dec    ::= "fun" TyVarSeq FValBind              [macro]
  syntax FValBind ::= VId AtPat "=" Exp                   // one clause, one argument (N)
endmodule

module SML-N-DERIVED
  imports SML-N-SYNTAX
  // [A] derived forms; the book's Figure 15/17 rewritten one-to-one
  rule op LV:LongVId => LV                                    // op is fixity only
  rule D1:Dec D2:Dec => D1 ; D2
  rule P = E => P = E and .ValBind
  rule TVS TC = CB => TVS TC = CB and .DatBind
  rule FID ( SID : SG ) = SX => FID ( SID : SG ) = SX and .FunBind
  rule case E of M => (fn M) (E)
  rule if E1 then E2 else E3 => case E1 of true => E2 | false => E3
  rule ( E1 ; E2 ) => case E1 of _ => E2                                 //? `_` here is wildPat
  rule ( E , Es ) => { tupleRow(1, E, Es) }                              //? function in a macro
  rule ( P , Ps ) => { tuplePRow(1, P, Ps) }                             //?
  rule fun TVS (F AP = E) => val TVS rec F = fn AP => E                  // Fig. 17, n = 1
  rule E1 + E2 => (+):VId (E1, E2)      rule E1 - E2 => (-):VId (E1, E2) //? symbolic ids
  rule E1 * E2 => (*):VId (E1, E2)      rule E1 < E2 => (<):VId (E1, E2)
  rule E1 = E2 => (=):VId (E1, E2)      rule E1 ^ E2 => (^):VId (E1, E2)
  rule E1 :: E2 => (::):VId (E1, E2)    rule E1 := E2 => (:=):VId (E1, E2)
  syntax ExpRow ::= tupleRow(Int, Exp, Exps) [function]
  rule tupleRow(N, E, E')    => N = E , (N +Int 1) = E'
  rule tupleRow(N, E, E', Es) => N = E , tupleRow(N +Int 1, E', Es)
  syntax PatRow ::= tuplePRow(Int, Pat, Pats) [function]
  rule tuplePRow(N, P, P')    => N = P , (N +Int 1) = P'
  rule tuplePRow(N, P, P', Ps) => N = P , tuplePRow(N +Int 1, P', Ps)
endmodule

// ---------------------------------------------------------------------
// 4.2 / 5.1  Compound objects of the static semantics (Figures 10, 11)
// ---------------------------------------------------------------------
module SML-N-STATIC-OBJECTS
  imports DOMAINS
  imports SML-N-SYNTAX
  syntax TyName    ::= tn(Int)                       // t; arity/equality in tables below
  syntax Type      ::= TyVar                         // alpha
                     | uv(Int)                       // [eng] a unification variable: the engine's, not the book's
                     | rec(Map)                      // rho : Lab |-> Type
                     | Type "->" Type   [klabel(funTy), right]
                     | con(Types, TyName)            // tau^(k) t
  syntax Types     ::= List{Type, ","}  [klabel(tys)]
  syntax TypeScheme ::= "forall" Set "." Type        // bound: TyVar and uv(_) items
  syntax TypeFcn   ::= "Lambda" List "." Type
  syntax IdStatus  ::= "v" | "c" | "e"
  syntax VEntry    ::= "(" TypeScheme "," IdStatus ")"
  syntax TyStr     ::= "(" TypeFcn "," Map ")"       // (theta, VE)
  syntax Env       ::= env(Map, Map, Map)            // (SE, TE, VE)
  syntax Ctx       ::= ctx(Set, Set, Env)            // C = T, U, E
  syntax Sig       ::= "(" Set ")" Env               // (T)E
  syntax FunSig    ::= "(" Set ")" "(" Env "," Sig ")"
  // results of elaboration that are not Types (so they can be cooled)
  syntax PatRes    ::= patres(Map, Type)             // (VE, tau)
  syntax VEr       ::= ve(Map)                       // VE  (Core and dynamic alike)
  syntax DbRes     ::= dbres(Map, Map)               // (VE, TE)
  syntax Fr        ::= fe(Map)                       // F
  syntax KResult   ::= Type | Env | PatRes | VEr | DbRes | Fr | Sig
  syntax Exp ::= Type   syntax AtExp ::= Type   syntax ExpRow ::= Type        //? cooling injections
  syntax Match ::= Type syntax MRule ::= Type  syntax Dec ::= Env
  syntax ValBind ::= VEr syntax ExBind ::= VEr syntax DatBind ::= DbRes
  syntax Ty ::= Type   syntax StrExp ::= Env   syntax StrDec ::= Env
  syntax SigExp ::= Sig syntax FunBind ::= Fr

  // 4.3-4.9 operations of the book, as K functions.  Bodies marked
  // [builtin] are not given (the book defines them in prose).
  syntax VEntry ::= lookupVId(Ctx, LongVId)   [function]          // C(longvid)   [builtin]
  syntax TyStr  ::= lookupTyCon(Ctx, LongTyCon) [function]        // C(longtycon) [builtin]
  syntax Bool   ::= inDomC(Ctx, VId)          [function]          // vid in Dom C [builtin]
  syntax TypeScheme ::= sigmaOf(VEntry) [function]   syntax IdStatus ::= isOf(VEntry) [function]
  rule sigmaOf((S, _)) => S     rule isOf((_, IS)) => IS
  syntax Set  ::= Tof(Ctx) [function] | Uof(Ctx) [function]
  syntax Env  ::= Eof(Ctx) [function]
  rule Tof(ctx(T, _, _)) => T   rule Uof(ctx(_, U, _)) => U   rule Eof(ctx(_, _, E)) => E
  syntax Ctx ::= plusVE(Ctx, Map) [function]        // C + VE
               | plusU(Ctx, Set)  [function]        // C + U
               | oplusE(Ctx, Env) [function]        // C (+) E   (T := T u tynames E)
               | oplusTE(Ctx, Map) [function]       // C (+) TE
  rule plusVE(ctx(T, U, env(SE, TE, VE)), VE') => ctx(T, U, env(SE, TE, VE VE'))       //? map override
  rule plusU(ctx(T, U, E), U') => ctx(T, U |Set U', E)
  rule oplusE(ctx(T, U, E), E') => ctx(T |Set tynamesEnv(E'), U, plusEnv(E, E'))
  rule oplusTE(ctx(T, U, env(SE, TE, VE)), TE') => ctx(T |Set tynamesTE(TE'), U, env(SE, TE TE', VE))
  syntax Env ::= plusEnv(Env, Env) [function]       // E1 + E2
  rule plusEnv(env(SE1, TE1, VE1), env(SE2, TE2, VE2)) => env(SE1 SE2, TE1 TE2, VE1 VE2)
  syntax Set ::= tyvarsTy(Type) [function] | tyvarsVE(Map) [function] | tyvarsCtx(Ctx) [function]
               | tynamesTy(Type) [function] | tynamesVE(Map) [function]
               | tynamesTE(Map) [function] | tynamesEnv(Env) [function]
               | tyvarsSeq(TyVarSeq) [function]                            // tyvars(tyvarseq)
  // [builtin] the eight set functions above: structural recursion, omitted
  syntax Type ::= typeOfScon(SCon) [function]                               // type(scon), 4.1
  rule typeOfScon(_:Int) => con(.Types, tInt)   rule typeOfScon(_:String) => con(.Types, tString)
  syntax Type ::= typeApp(Types, TypeFcn) [function]                        // tau^(k) theta, 4.4
  rule typeApp(Ts, Lambda As . T) => substList(T, As, Ts)
  syntax Type ::= substTy(Type, K, Type) [function] | substList(Type, List, Types) [function]
  // [builtin] substitution, structural, omitted
  syntax Int  ::= arity(TyName) [function]   syntax Bool ::= admitsEq(TyName) [function]  // [builtin] tables
  syntax Map  ::= maximiseEq(Map) [function]         // "TE maximises equality", 4.9 [builtin]
  syntax Bool ::= nonexpansive(ValBind) [function]   // 4.7 [builtin]
  // 4.8 closure, with the value restriction (the book's prose, verbatim as a function)
  syntax Map ::= clos(Ctx, ValBind, Map) [function]
  rule clos(C, VB, (VID |-> (forall .Set . T, IS)) VE)
    => (VID |-> (forall (tyvarsTy(T) -Set tyvarsCtx(C)) . T, IS)) clos(C, VB, VE) requires nonexpansive(VB)
  rule clos(C, VB, (VID |-> (forall .Set . T, IS)) VE)
    => (VID |-> (forall .Set . T, IS)) clos(C, VB, VE)                           requires notBool nonexpansive(VB)
  rule clos(_, _, .Map) => .Map
  syntax Map ::= closVE(Map) [function]              // Clos VE (rule 28; no restriction)
  rule closVE((VID |-> (forall .Set . T, IS)) VE) => (VID |-> (forall tyvarsTy(T) . T, IS)) closVE(VE)
  rule closVE(.Map) => .Map
  // 5.x signature instantiation / enrichment / functor instance: [builtin]
  syntax Env  ::= sigMatch(Sig, Env) [function]      // Sigma >= E' < E, returns E'
  syntax Map  ::= funMatch(Set, Env, Env) [function] // the realisation phi, Supp phi <= T, with E > phi(E_F)
  syntax Env  ::= applyReal(Map, Env) [function] | renameTn(Env, TyName, TyName) [function]
  syntax Set  ::= applyRealT(Map, Set) [function]
  syntax TyName ::= "tInt" | "tString" | "tBool" | "tList" | "tRef" | "tExn" | "tUnit"   // initial basis names
  syntax Type ::= "exn" [function]   rule exn => con(.Types, tExn)
endmodule

// ---------------------------------------------------------------------
// 4.10 / 5.14  The static semantics as a K type checker/inferencer
// ---------------------------------------------------------------------
module SML-N-STATIC
  imports SML-N-STATIC-OBJECTS
  imports SML-N-DERIVED

  configuration
    <static>
      <k> $PGM:TopDec </k>
      <C> initC </C>                 // C = T, U, E  (Appendix C slice; initC [builtin])
      <F> .Map </F>                  // the functor env of B; B = (T of C, F, G, E of C), G unused in N
      <mgu> .Map </mgu>              // [eng] the solved unifier: uv index |-> Type
      <nextUv> 0 </nextUv>           // [eng] the supply of unification variables
    </static>
  syntax Ctx ::= "initC" [function]  // [builtin]: int, bool, list, ref, exn, =, + - * <, print, ...

  // ---- [eng] unification: `T1 =T= T2` in <k> extends <mgu>; this is the
  // engine behind "sigma > tau", "C |- exp => tau  C |- atexp => tau'" etc.
  syntax KItem ::= Type "=T=" Type | Types "=Ts=" Types
  rule <k> T =T= T => .K ...</k>
  rule <k> uv(N) =T= T => .K ...</k> <mgu> M => M[N <- T] </mgu>
       requires notBool (N in_keys(M)) andBool notBool occurs(N, T, M) andBool T =/=K uv(N)
  rule <k> uv(N) =T= T => {M[N]}:>Type =T= T ...</k> <mgu> M </mgu> requires N in_keys(M)
  rule <k> T =T= uv(N) => uv(N) =T= T ...</k> requires notBool isUv(T)
  rule <k> (T1 -> T2) =T= (T3 -> T4) => T1 =T= T3 ~> T2 =T= T4 ...</k>
  rule <k> con(Ts1, TN) =T= con(Ts2, TN) => Ts1 =Ts= Ts2 ...</k>
  rule <k> rec(M1) =T= rec(M2) => rowEqs(M1, M2) ...</k> requires keys(M1) ==K keys(M2)
  rule <k> (T1, Ts1) =Ts= (T2, Ts2) => T1 =T= T2 ~> Ts1 =Ts= Ts2 ...</k>
  rule <k> .Types =Ts= .Types => .K ...</k>
  syntax KItem ::= rowEqs(Map, Map) [function]
  rule rowEqs((L |-> T1) M1, (L |-> T2) M2) => T1 =T= T2 ~> rowEqs(M1, M2)
  rule rowEqs(.Map, .Map) => .K
  syntax Bool ::= occurs(Int, Type, Map) [function] | isUv(Type) [function]   // [builtin]
  syntax Type ::= applyMgu(Map, Type) [function]     syntax Map ::= applyMguVE(Map, Map) [function]  // [builtin]
  // [eng] instantiation sigma > tau as a pure function fed from <nextUv>
  syntax Type ::= instF(TypeScheme, Int) [function]
  rule instF(forall .Set . T, _) => T
  rule instF(forall (SetItem(A) As) . T, N) => instF(forall As . substTy(T, A, uv(N)), N +Int 1)
  syntax Int ::= nbound(TypeScheme) [function]   rule nbound(forall As . _) => size(As)
  // [eng] the generic "restore the context after a sub-elaboration" frame
  syntax KItem ::= restoreC(Ctx)
  rule <k> R:KResult ~> restoreC(C) => R ...</k> <C> _ => C </C>

  // ---- Atomic Expressions  C |- atexp => tau
  // [1]
  rule <k> SC:SCon => typeOfScon(SC) ...</k>
  // [2]  C(longvid) = (sigma, is)   sigma > tau       (tau = instF(sigma) with fresh uv's)
  rule <k> LV:LongVId => instF(sigmaOf(lookupVId(C, LV)), N) ...</k> <C> C </C>
       <nextUv> N => N +Int nbound(sigmaOf(lookupVId(C, LV))) </nextUv>
  // [3]  <C |- exprow => rho>
  rule <k> { } => rec(.Map) ...</k>
  rule <k> { R:Type } => R ...</k>
  // [4]  C |- dec => E   C (+) E |- exp => tau   tynames tau subset T of C
  rule <k> let E1:Env in E end => E ~> tynamesIn(Tof(C)) ~> restoreC(C) ...</k> <C> C => oplusE(C, E1) </C>
  syntax KItem ::= tynamesIn(Set)                                                     // [eng]
  rule <k> T:Type ~> tynamesIn(TN) => T ...</k> <mgu> M </mgu> requires tynamesTy(applyMgu(M, T)) <=Set TN
  // [5]
  rule <k> ( T:Type ):AtExp => T ...</k>
  // [6]
  rule <k> (L = T:Type):ExpRow => rec(L |-> T) ...</k>
  rule <k> L = T:Type , rec(R) => rec((L |-> T) R) ...</k>
  // ---- Expressions  C |- exp => tau
  // [7:I]  atexp ⊂ exp is the sort injection AtExp < Exp: no rule
  // [8]  C |- exp => tau' -> tau   C |- atexp => tau'
  rule <k> (T1:Type T2:Type):Exp => T1 =T= (T2 -> uv(N)) ~> uv(N) ...</k> <nextUv> N => N +Int 1 </nextUv>
  // [10]  C |- exp => tau   C |- match => exn -> tau
  context HOLE handle _            context _:Type handle HOLE                           //? [eng]
  rule <k> T:Type handle TM:Type => TM =T= (exn -> T) ~> T ...</k>
  // [11]  C |- exp => exn            (tau arbitrary: a fresh uv)
  rule <k> raise T:Type => T =T= exn ~> uv(N) ...</k> <nextUv> N => N +Int 1 </nextUv>
  // [12]
  context fn HOLE                                                                        //? [eng]
  rule <k> fn T:Type => T ...</k>
  // ---- Matches  C |- match => tau
  // [13]  C |- mrule => tau   <C |- match => tau>
  context HOLE | _:Match           context _:Type | HOLE                                 //? [eng]
  rule <k> (T1:Type | T2:Type):Match => T1 =T= T2 ~> T1 ...</k>
  // [14]  C |- pat => (VE, tau)   C + VE |- exp => tau'   tynames VE subset T of C
  rule <k> (P:Pat => E:Exp):MRule => elabPat(P) ~> mruleBody(E) ...</k>
  rule <k> patres(VE, T) ~> mruleBody(E) => E ~> arrowFrom(T) ~> restoreC(C) ...</k>
       <C> C => plusVE(C, VE) </C> <mgu> M </mgu> requires tynamesVE(applyMguVE(M, VE)) <=Set Tof(C)
  rule <k> T2:Type ~> arrowFrom(T1) => T1 -> T2 ...</k>
  syntax KItem ::= mruleBody(Exp) | arrowFrom(Type)                                      // [eng]
  // ---- Declarations  C |- dec => E
  // [15]  U = tyvars(tyvarseq)   C + U |- valbind => VE   VE' = Clos_{C,valbind} VE   U inter tyvars VE' = {}
  rule <k> val TVS VB:ValBind => VB ~> valClose(TVS, VB, C) ...</k> <C> C => plusU(C, tyvarsSeq(TVS)) </C>
  rule <k> ve(VE) ~> valClose(TVS, VB, C) => env(.Map, .Map, clos(C, VB, applyMguVE(M, VE))) ...</k>
       <C> _ => C </C> <mgu> M </mgu>
       requires tyvarsSeq(TVS) intersectSet tyvarsVE(clos(C, VB, applyMguVE(M, VE))) ==K .Set
  syntax KItem ::= valClose(TyVarSeq, ValBind, Ctx)                                     // [eng]
  // [17]  C (+) TE |- datbind => VE, TE   forall (t, VE') in Ran TE, t notin T of C   TE maximises equality
  //       The circular TE is a pre-pass: `bindTyNames` picks t by !N (= "t notin T of C")
  //       and puts the skeleton TE in C; datbind then elaborates under it.
  rule <k> datatype DB => bindTyNames(DB) ~> DB ~> datatypeDone(C) ...</k> <C> C </C>
  rule <k> bindTyNames(TVS TC = _ and DB) => bindTyNames(DB) ...</k>
       <C> C => oplusTE(C, TC |-> (Lambda tyvarList(TVS) . con(tyvarTypes(TVS), tn(!N:Int)), .Map)) </C>
  rule <k> bindTyNames(.DatBind) => .K ...</k>
  rule <k> dbres(VE, TE) ~> datatypeDone(C) => env(.Map, maximiseEq(TE), VE) ...</k> <C> _ => C </C>
  syntax KItem ::= bindTyNames(DatBind) | datatypeDone(Ctx)                              // [eng]
  syntax List ::= tyvarList(TyVarSeq) [function]  syntax Types ::= tyvarTypes(TyVarSeq) [function] // [builtin]
  // [20]  C |- exbind => VE
  context exception HOLE                                                                  //? [eng]
  rule <k> exception ve(VE) => env(.Map, .Map, VE) ...</k>
  // [23]
  rule <k> .Dec => env(.Map, .Map, .Map) ...</k>
  // [24]  C |- dec1 => E1   C (+) E1 |- dec2 => E2
  rule <k> E1:Env ; D2:Dec => D2 ~> plusEnvL(E1) ~> restoreC(C) ...</k> <C> C => oplusE(C, E1) </C>
  rule <k> E2:Env ~> plusEnvL(E1) => plusEnv(E1, E2) ...</k>
  syntax KItem ::= plusEnvL(Env)                                                          // [eng]
  // ---- Value Bindings  C |- valbind => VE
  // [25]  C |- pat => (VE, tau)   C |- exp => tau   <C |- valbind => VE'>
  rule <k> P = E and VB => elabPat(P) ~> vbExp(E) ~> vbRest(VB) ...</k>
  rule <k> patres(VE, T) ~> vbExp(E) => E ~> vbUnify(VE, T) ...</k>
  rule <k> T':Type ~> vbUnify(VE, T) => T =T= T' ~> ve(VE) ...</k>
  rule <k> ve(VE) ~> vbRest(VB) => VB ~> plusVEL(VE) ...</k>
  rule <k> ve(VE') ~> plusVEL(VE) => ve(VE VE') ...</k>
  rule <k> .ValBind => ve(.Map) ...</k>
  syntax KItem ::= vbExp(Exp) | vbUnify(Map, Type) | vbRest(ValBind) | plusVEL(Map)      // [eng]
  // [26]  C + VE |- valbind => VE   tynames VE subset T of C     (VE guessed: fresh uv per bound vid)
  rule <k> rec VB => VB ~> recCheck(C) ...</k> <C> C => plusVE(C, monoVE(boundVids(VB), N)) </C>
       <nextUv> N => N +Int size(boundVids(VB)) </nextUv>
  rule <k> ve(VE) ~> recCheck(C) => recUnify(VE, Eof(C')) ~> ve(VE) ...</k> <C> C' => C </C>
       <mgu> M </mgu> requires tynamesVE(applyMguVE(M, VE)) <=Set Tof(C)
  syntax KItem ::= recCheck(Ctx) | recUnify(Map, Env) [function]                         // [eng]
  syntax Map ::= monoVE(List, Int) [function]   syntax List ::= boundVids(ValBind) [function]   // [builtin]
  // [eng] recUnify: for each vid, the guessed uv =T= the type found (the book's "same VE")
  rule recUnify((VID |-> (forall .Set . T, _)) VE, env(SE, TE, VEc)) => T =T= instF(sigmaOf({VEc[VID]}:>VEntry), 0) ~> recUnify(VE, env(SE, TE, VEc))
  rule recUnify(.Map, _) => .K
  // ---- Datatype Bindings  C |- datbind => VE, TE
  // [28]  tyvarseq = alpha^(k)   C, alpha^(k) t |- conbind => VE   arity t = k
  //       <C |- datbind' => VE', TE'   forall (t', VE'') in Ran TE', t <> t'>
  rule <k> TVS TC = CB and DB => conbinds(CB, typeApp(tyvarTypes(TVS), thetaOf(lookupTyCon(C, TC)))) ~> dbRest(TC, DB) ...</k>
       <C> C </C> requires arity(tnOf(lookupTyCon(C, TC))) ==Int size(tyvarList(TVS))
  rule <k> ve(VE) ~> dbRest(TC, DB) => DB ~> dbJoin(TC, VE, thetaOf(lookupTyCon(C, TC))) ...</k> <C> C </C>
  rule <k> dbres(VE', TE') ~> dbJoin(TC, VE, TH) => dbres(closVE(VE) VE', (TC |-> (TH, closVE(VE))) TE') ...</k>
  rule <k> .DatBind => dbres(.Map, .Map) ...</k>
  syntax KItem ::= dbRest(TyCon, DatBind) | dbJoin(TyCon, Map, TypeFcn)                  // [eng]
  syntax TypeFcn ::= thetaOf(TyStr) [function]   syntax TyName ::= tnOf(TyStr) [function]  // [builtin]
  // ---- Constructor Bindings  C, tau |- conbind => VE
  // [29]  <C |- ty => tau'>   <<C, tau |- conbind => VE>>
  rule <k> conbinds(VID, T) => ve(VID |-> (forall .Set . T, c)) ...</k>
  rule <k> conbinds(VID of TY, T) => TY ~> conOf(VID, T) ~> plusVEL(.Map) ...</k>
  rule <k> conbinds(VID | CB, T) => conbinds(CB, T) ~> plusVEL(VID |-> (forall .Set . T, c)) ...</k>
  rule <k> conbinds(VID of TY | CB, T) => TY ~> conOf(VID, T) ~> conRest(CB, T) ...</k>
  rule <k> T':Type ~> conOf(VID, T) => ve(VID |-> (forall .Set . T' -> T, c)) ...</k>
  rule <k> ve(VE) ~> conRest(CB, T) => conbinds(CB, T) ~> plusVEL(VE) ...</k>
  syntax KItem ::= conbinds(ConBind, Type) | conOf(VId, Type) | conRest(ConBind, Type)   // [eng]
  // ---- Exception Bindings  C |- exbind => VE
  // [30]  <C |- ty => tau>   <<C |- exbind => VE>>
  rule <k> (VID):ExBind => ve(VID |-> (forall .Set . exn, e)) ...</k>
  rule <k> VID of TY => TY ~> exOf(VID) ...</k>
  rule <k> VID and EB => EB ~> plusVEL(VID |-> (forall .Set . exn, e)) ...</k>
  rule <k> VID of TY and EB => TY ~> exOf(VID) ~> exRest(EB) ...</k>
  rule <k> T:Type ~> exOf(VID) => ve(VID |-> (forall .Set . T -> exn, e)) ...</k>
  rule <k> ve(VE) ~> exRest(EB) => EB ~> plusVEL(VE) ...</k>
  syntax KItem ::= exOf(VId) | exRest(ExBind)                                             // [eng]
  // ---- Patterns  C |- atpat => (VE, tau),  C |- pat => (VE, tau)
  //      (patterns are elaborated by explicit `elabPat`/`elabAtPat` computations:
  //       a bare `x` at the head of <k> could not be told from an expression)
  syntax KItem ::= elabPat(Pat) | elabAtPat(AtPat)                                        // [eng]
  // [32]
  rule <k> elabAtPat(wildPat) => patres(.Map, uv(N)) ...</k> <nextUv> N => N +Int 1 </nextUv>
  // [33]
  rule <k> elabAtPat(SC:SCon) => patres(.Map, typeOfScon(SC)) ...</k>
  // [34]  vid notin Dom C  or  is of C(vid) = v
  rule <k> elabAtPat(VID:VId) => patres(VID |-> (forall .Set . uv(N), v), uv(N)) ...</k> <C> C </C>
       <nextUv> N => N +Int 1 </nextUv> requires notBool inDomC(C, VID) orBool isOf(lookupVId(C, VID)) ==K v
  // [35]  C(longvid) = (sigma, is)   is <> v   sigma > tau^(k) t
  rule <k> elabAtPat(LV:LongVId) => patres(.Map, instF(sigmaOf(lookupVId(C, LV)), N)) ...</k> <C> C </C>
       <nextUv> N => N +Int nbound(sigmaOf(lookupVId(C, LV))) </nextUv>
       requires isOf(lookupVId(C, LV)) =/=K v andBool isCon(instF(sigmaOf(lookupVId(C, LV)), N))
  // [37]
  rule <k> elabAtPat(( P )) => elabPat(P) ...</k>
  // [40]
  rule <k> elabPat(AP:AtPat) => elabAtPat(AP) ...</k>
  // [41]  C(longvid) = (sigma, is)   is <> v   sigma > tau' -> tau   C |- atpat => (VE, tau')
  rule <k> elabPat(LV AP) => elabAtPat(AP) ~> conPat(instF(sigmaOf(lookupVId(C, LV)), N)) ...</k> <C> C </C>
       <nextUv> N => N +Int nbound(sigmaOf(lookupVId(C, LV))) </nextUv> requires isOf(lookupVId(C, LV)) =/=K v
  rule <k> patres(VE, T') ~> conPat(S) => S =T= (T' -> uv(N)) ~> patres(VE, uv(N)) ...</k> <nextUv> N => N +Int 1 </nextUv>
  syntax KItem ::= conPat(Type)                                                           // [eng]
  // [42]  C |- pat => (VE, tau)   C |- ty => tau
  rule <k> elabPat(P : TY) => elabPat(P) ~> typedPat(TY) ...</k>
  rule <k> patres(VE, T) ~> typedPat(TY) => TY ~> typedPat2(VE, T) ...</k>
  rule <k> T':Type ~> typedPat2(VE, T) => T =T= T' ~> patres(VE, T) ...</k>
  syntax KItem ::= typedPat(Ty) | typedPat2(Map, Type)                                    // [eng]
  // [43]  vid notin Dom C or is of C(vid) = v   <C |- ty => tau>   C |- pat => (VE, tau)   vid notin Dom VE
  rule <k> elabPat(VID as P) => elabPat(P) ~> layered(VID) ...</k> <C> C </C>
       requires notBool inDomC(C, VID) orBool isOf(lookupVId(C, VID)) ==K v
  rule <k> elabPat(VID : TY as P) => elabPat(P : TY) ~> layered(VID) ...</k> <C> C </C>
       requires notBool inDomC(C, VID) orBool isOf(lookupVId(C, VID)) ==K v
  rule <k> patres(VE, T) ~> layered(VID) => patres((VID |-> (forall .Set . T, v)) VE, T) ...</k>
       requires notBool (VID in_keys(VE))
  syntax KItem ::= layered(VId)                                                           // [eng]
  // ---- Type Expressions  C |- ty => tau
  // [44]
  rule <k> TV:TyVar => TV ...</k>
  // [46]  tyseq = ty1 ... tyk   C |- tyi => taui   C(longtycon) = (theta, VE)
  context (HOLE:TySeq) _:LongTyCon                 context (HOLE, _:Tys) _:LongTyCon    //? [eng] hmm
  rule <k> (TS:Types) LTC:LongTyCon => typeApp(TS, thetaOf(lookupTyCon(C, LTC))) ...</k> <C> C </C>
  syntax TySeq ::= Types                                                                  //? cooling injection
  // [47]
  context HOLE -> _:Ty             context _:Type -> HOLE                                 //? [eng]
  rule <k> (T1:Type -> T2:Type):Ty => T1 -> T2 ...</k>

  // ---- 5.14  Structure Expressions  B |- strexp => E   (B = <C>,<F>)
  // [50]
  rule <k> struct E:Env end => E ...</k>
  // [52]  B |- strexp => E   B |- sigexp => Sigma   Sigma >= E' < E
  rule <k> E:Env : S:Sig => sigMatch(S, E) ...</k>
  // [54]  B |- strexp => E   B(funid) >= (E'', (T')E'), E > E''   (tynames E u T of B) inter T' = {}
  //       (the last side condition is the !N renaming of T')
  rule <k> FID ( E:Env ) => freshen(applyRealT(funMatch(T, EF, E), TP), applyReal(funMatch(T, EF, E), EP)) ...</k>
       <F>... FID |-> (T) (EF, (TP) EP) ...</F>
  rule <k> freshen(SetItem(TN) Ts, E) => freshen(Ts, renameTn(E, TN, tn(!N:Int))) ...</k>
  rule <k> freshen(.Set, E) => E ...</k>
  syntax KItem ::= freshen(Set, Env)                                                      // [eng]
  // ---- Functor Bindings  B |- funbind => F
  // [86]  B |- sigexp => (T)E   B (+) {strid |-> E} |- strexp => E'   T inter (T of B) = {}
  //       T' = tynames E' \ ((T of B) u T)   <B |- funbind => F>
  context _:FunId ( _:StrId : HOLE ) = _ and _                                           //? [eng]
  rule <k> FID ( SID : (T) E ) = SX and FB => SX ~> funClose(FID, T, E, C) ~> funRest(FB) ...</k>
       <C> C => oplusE(C, env(SID |-> E, .Map, .Map)) </C> requires T intersectSet Tof(C) ==K .Set
  rule <k> E':Env ~> funClose(FID, T, E, C) => fe(FID |-> (T) (E, (tynamesEnv(E') -Set (Tof(C) |Set T)) E')) ...</k> <C> _ => C </C>
  rule <k> fe(F1) ~> funRest(FB) => FB ~> plusF(F1) ...</k>
  rule <k> fe(F2) ~> plusF(F1) => fe(F1 F2) ...</k>
  rule <k> .FunBind => fe(.Map) ...</k>
  syntax KItem ::= funClose(FunId, Set, Env, Ctx) | funRest(FunBind) | plusF(Map)          // [eng]
  // glue outside N (rules 57, 87-89): a strdec that is a dec, and `functor funbind` at top level
  rule <k> functor fe(F1) => .K ...</k> <F> F => F F1 </F>                                 // [eng]
  rule <k> E:Env ~> TD:TopDec => TD ...</k> <C> C => oplusE(C, E) </C>                     // [eng]
endmodule

// ---------------------------------------------------------------------
// 6.3 / 7.2  Compound objects of the dynamic semantics (Figure 13)
// ---------------------------------------------------------------------
module SML-N-DYNAMIC-OBJECTS
  imports DOMAINS
  imports SML-N-SYNTAX
  syntax Addr    ::= addr(Int)
  syntax ExName  ::= en(Int) | "enMatch" | "enBind"          // Match, Bind of the initial basis
  syntax BasVal  ::= "eqB" | "plusB" | "minusB" | "timesB" | "ltB" | "printB" | "toStringB" | "hatB" | "notB"
  syntax Val     ::= SCon | BasVal
                   | VId                                      // a constructor (vid)  [book: vid in Val]
                   | conv(VId, Val)                           // (vid, v)
                   | ExName | exv(ExName, Val)                // en, (en, v) : ExVal
                   | Addr | rec(Map)                          // a, r
                   | clos(Match, DEnv, Map)                   // (match, E, VE)
                   | "refV" | "assignV"                       // the book's ref, :=
  syntax Pack    ::= "[" Val "]"                              // [e], e an ExVal
  syntax DVEntry ::= "(" Val "," IdStatus ")"
  syntax DEnv    ::= denv(Map, Map, Map)                      // (SE, TE, VE); TE : TyCon |-> VE
  syntax IdStatus ::= "v" | "c" | "e"
  syntax Int_    ::= inter(Map, Map, Map)                     // I = (IE, TE, VE'), 7.2
  syntax FunClos ::= funclos(StrId, Int_, StrExp, DBasis)     // (strid : I, strexp', B')
  syntax DBasis  ::= dbasis(Map, Map, DEnv)                   // B = F, G, E
  syntax Fail    ::= "FAIL"
  syntax VEr     ::= ve(Map)    syntax DbRes ::= dbres(Map, Map)   syntax Fr ::= fe(Map)
  syntax KResult ::= Val | DEnv | VEr | Fr
  syntax Exp ::= Val     syntax AtExp ::= Val     syntax ExpRow ::= Val   //? cooling injections
  syntax Dec ::= DEnv    syntax ValBind ::= VEr   syntax ExBind ::= VEr
  syntax StrExp ::= DEnv syntax StrDec ::= DEnv  syntax FunBind ::= Fr
  // 6.3 / 6.6 operations
  syntax DVEntry ::= lookupV(DEnv, LongVId) [function]        // E(longvid) [builtin]
  syntax Bool ::= inDomE(DEnv, VId) [function]                // [builtin]
  syntax Val ::= valOf(DVEntry) [function]   syntax IdStatus ::= statusOf(DVEntry) [function]
  rule valOf((V, _)) => V     rule statusOf((_, IS)) => IS
  syntax DEnv ::= plusVE(DEnv, Map) [function] | plusEnv(DEnv, DEnv) [function]
  rule plusVE(denv(SE, TE, VE), VE') => denv(SE, TE, VE VE')
  rule plusEnv(denv(SE1, TE1, VE1), denv(SE2, TE2, VE2)) => denv(SE1 SE2, TE1 TE2, VE1 VE2)
  syntax Val ::= valOfScon(SCon) [function]   rule valOfScon(SC) => SC      // val(scon), 6.2
  // 6.6  Rec VE
  syntax Map ::= recVE(Map) [function] | recAux(Map, Map) [function]
  rule recVE(VE) => recAux(VE, VE)
  rule recAux((VID |-> (clos(M, E', _), IS)) R, VE) => (VID |-> (clos(M, E', VE), IS)) recAux(R, VE)
  rule recAux((VID |-> X) R, VE) => (VID |-> X) recAux(R, VE)          [owise]
  rule recAux(.Map, _) => .Map
  // 6.4 APPLY(b, v) : Val or Pack  [builtin], e.g.
  syntax KItem ::= apply(BasVal, Val) [function]
  rule apply(plusB, rec(1 |-> I1:Int 2 |-> I2:Int)) => I1 +Int I2
  rule apply(eqB,   rec(1 |-> V1 2 |-> V2)) => #if V1 ==K V2 #then true #else false #fi    //? bool vids
  // 7.2 interfaces: Inter B, E |> I   [builtin]
  syntax DEnv ::= cutdown(DEnv, Int_) [function]
  syntax FunClos ::= lookupF(DBasis, FunId) [function]
  syntax DBasis ::= basisPlusStr(DBasis, StrId, DEnv) [function]
  syntax DEnv ::= "initE" [function]   syntax DBasis ::= "initB" [function]   // Appendix D slice [builtin]
endmodule

// ---------------------------------------------------------------------
// 6.7 / 7.3  The dynamic semantics
// ---------------------------------------------------------------------
module SML-N-DYNAMIC
  imports SML-N-DYNAMIC-OBJECTS
  imports SML-N-DERIVED

  configuration
    <dynamic>
      <k> $PGM:TopDec </k>
      <env> initE </env>             // E  (the environment of the judgement)
      <mem> .Map </mem>              // mem of s      -- the STATE CONVENTION: s is these two cells,
      <ens> .Set </ens>              // ens of s      -- threaded by K, never written in a rule
      <B> initB </B>                 // the dynamic basis of 7.3 (F, G, E); only F is used in N
    </dynamic>

  // [eng] the EXCEPTION CONVENTION, once: a packet at the head of <k> discards
  // everything up to the nearest handle frame (rule 104's exemption is the
  // `handleFrame` test).  The book states this as a schema over all rules.
  rule <k> [EV] ~> (KI:KItem => .K) ...</k> requires notBool isHandleFrame(KI)
  // [eng] the "/FAIL" of patterns, once: FAIL discards pattern frames
  rule <k> FAIL ~> (_:PatFrame => .K) ...</k>
  syntax KItem ::= restoreEnv(DEnv)                                                       // [eng]
  rule <k> R:KResult ~> restoreEnv(E) => R ...</k> <env> _ => E </env>

  // ---- Atomic Expressions  E |- atexp => v
  // [90]
  rule <k> SC:SCon => valOfScon(SC) ...</k>
  // [91]  E(longvid) = (v, is)
  rule <k> LV:LongVId => valOf(lookupV(E, LV)) ...</k> <env> E </env>
  // [93]  E |- dec => E'   E + E' |- exp => v
  rule <k> let E':DEnv in X end => X ~> restoreEnv(E) ...</k> <env> E => plusEnv(E, E') </env>
  // [94]
  rule <k> ( V:Val ):AtExp => V ...</k>
  // (92, 95 records: the book's rules are outside N; the cooling makes them)  [eng]
  rule <k> { } => rec(.Map) ...</k>        rule <k> { V:Val } => V ...</k>                      // [eng]
  rule <k> (L = V:Val):ExpRow => rec(L |-> V) ...</k>    rule <k> L = V:Val , rec(R) => rec((L |-> V) R) ...</k>   // [eng]
  // ---- Expressions  E |- exp => v / p
  // [96:I]  AtExp < Exp
  // [97]  E |- exp => vid   vid <> ref   E |- atexp => v        (refV is not a VId here: `vid <> ref` is by sort)
  rule <k> (VID:VId V:Val):Exp => conv(VID, V) ...</k>
  // [98]
  rule <k> (EN:ExName V:Val):Exp => exv(EN, V) ...</k>
  // [99]  s, E |- exp => ref, s'   s', E |- atexp => v, s''   a notin Dom(mem of s'')
  rule <k> (refV V:Val):Exp => addr(!N:Int) ...</k> <mem> M => M[addr(!N) <- V] </mem>
  // [100]  s, E |- exp => :=, s'   s', E |- atexp => {1 |-> a, 2 |-> v}, s''
  rule <k> (assignV rec(1 |-> A:Addr 2 |-> V)):Exp => rec(.Map) ...</k> <mem> M => M[A <- V] </mem>
  // [101]  E |- exp => b   E |- atexp => v   APPLY(b, v) = v'/p
  rule <k> (B:BasVal V:Val):Exp => apply(B, V) ...</k>
  // [102]  E |- exp => (match, E', VE)   E |- atexp => v   E' + Rec VE, v |- match => v'
  rule <k> (clos(M, E', VE) V:Val):Exp => matchv(M, V) ~> appFrame(E) ...</k> <env> E => plusVE(E', recVE(VE)) </env>
  rule <k> V':Val ~> appFrame(E) => V' ...</k> <env> _ => E </env>
  // [103]  ... E' + Rec VE, v |- match => FAIL
  rule <k> FAIL ~> appFrame(E) => [enMatch] ...</k> <env> _ => E </env>
  syntax KItem ::= appFrame(DEnv)                                                         // [eng]
  // [104]  E |- exp => v     (no exception convention: the frame is simply dropped)
  rule <k> X:Exp handle M => X ~> handleFrame(M, E) ...</k> <env> E </env> requires notBool isVal(X)  // [eng]
  rule <k> V:Val ~> handleFrame(_, _) => V ...</k>
  // [105]  E |- exp => [e]   E, e |- match => v
  rule <k> [EV] ~> handleFrame(M, E) => matchv(M, EV) ~> rethrow(EV) ...</k> <env> _ => E </env>
  rule <k> V:Val ~> rethrow(_) => V ...</k>
  // [106]  E |- exp => [e]   E, e |- match => FAIL
  rule <k> FAIL ~> rethrow(EV) => [EV] ...</k>
  syntax HandleFrame ::= handleFrame(Match, DEnv)   syntax KItem ::= HandleFrame | rethrow(Val)   // [eng]
  // [107]  E |- exp => e
  rule <k> raise EV:Val => [EV] ...</k> requires isExVal(EV)
  // [108]
  rule <k> fn M => clos(M, E, .Map) ...</k> <env> E </env>
  // ---- Matches  E, v |- match => v' / FAIL
  syntax KItem ::= matchv(Match, Val) | matchmr(MRule, Val)                               // [eng]
  // [109]  E, v |- mrule => v'
  rule <k> matchv(MR | M, V) => matchmr(MR, V) ~> orElse(M, V) ...</k>
  rule <k> V':Val ~> orElse(_, _) => V' ...</k>
  // [110]  E, v |- mrule => FAIL  (a lone mrule: FAIL is already the result)
  rule <k> matchv(MR:MRule, V) => matchmr(MR, V) ...</k>
  // [111]  E, v |- mrule => FAIL   E, v |- match => v'/FAIL
  rule <k> FAIL ~> orElse(M, V) => matchv(M, V) ...</k>
  syntax KItem ::= orElse(Match, Val)                                                     // [eng]
  // [112]  E, v |- pat => VE   E + VE |- exp => v'
  rule <k> matchmr(P => X, V) => matchPat(P, V) ~> mrBody(X) ...</k>
  rule <k> VE:Map ~> mrBody(X) => X ~> restoreEnv(E) ...</k> <env> E => plusVE(E, VE) </env>
  // [113]  E, v |- pat => FAIL
  rule <k> FAIL ~> mrBody(_) => FAIL ...</k>
  syntax KItem ::= mrBody(Exp)                                                            // [eng]
  // ---- Declarations  E |- dec => E'
  // [114]
  context val _ HOLE                                                                      //? [eng]
  rule <k> val _ ve(VE) => denv(.Map, .Map, VE) ...</k>
  // [116]  |- datbind => VE, TE
  rule <k> datatype DB => denv(.Map, teOf(DB), veOf(DB)) ...</k>
  // [119]
  context exception HOLE                                                                  //? [eng]
  rule <k> exception ve(VE) => denv(.Map, .Map, VE) ...</k>
  // [122]
  rule <k> .Dec => denv(.Map, .Map, .Map) ...</k>
  // [123]  E |- dec1 => E1   E + E1 |- dec2 => E2
  rule <k> E1:DEnv ; D2:Dec => D2 ~> plusEnvL(E1) ~> restoreEnv(E) ...</k> <env> E => plusEnv(E, E1) </env>
  rule <k> E2:DEnv ~> plusEnvL(E1) => plusEnv(E1, E2) ...</k>
  syntax KItem ::= plusEnvL(DEnv)                                                         // [eng]
  // ---- Value Bindings  E |- valbind => VE / p
  // [124]  E |- exp => v   E, v |- pat => VE   <E |- valbind => VE'>
  context _:Pat = HOLE and _                                                              //? [eng]
  rule <k> P = V:Val and VB => matchPat(P, V) ~> andBind(VB) ...</k>
  rule <k> VE:Map ~> andBind(VB) => VB ~> plusVEL(VE) ...</k>
  rule <k> ve(VE') ~> plusVEL(VE) => ve(VE VE') ...</k>
  rule <k> .ValBind => ve(.Map) ...</k>
  // [125]  E |- exp => v   E, v |- pat => FAIL
  rule <k> FAIL ~> andBind(_) => [enBind] ...</k>
  syntax KItem ::= andBind(ValBind) | plusVEL(Map)                                        // [eng]
  // [126]  E |- valbind => VE
  context rec HOLE                                                                        //? [eng]
  rule <k> rec ve(VE) => ve(recVE(VE)) ...</k>
  // ---- Datatype / Constructor Bindings  |- datbind => VE, TE   |- conbind => VE   (pure: functions)
  // [128]
  syntax Map ::= veOf(DatBind) [function] | teOf(DatBind) [function] | conVE(ConBind) [function]
  rule veOf(_ TC = CB and DB) => conVE(CB) veOf(DB)        rule veOf(.DatBind) => .Map
  rule teOf(_ TC = CB and DB) => (TC |-> conVE(CB)) teOf(DB)  rule teOf(.DatBind) => .Map
  // [129]
  rule conVE(VID) => VID |-> (VID, c)                      rule conVE(VID of _) => VID |-> (VID, c)
  rule conVE(VID | CB) => (VID |-> (VID, c)) conVE(CB)     rule conVE(VID of _ | CB) => (VID |-> (VID, c)) conVE(CB)
  // ---- Exception Bindings  E |- exbind => VE
  // [130]  en notin ens of s   s' = s + {en}   <s', E |- exbind => VE, s''>
  rule <k> (VID):ExBind => ve(VID |-> (en(!N:Int), e)) ...</k> <ens> S => S |Set SetItem(en(!N)) </ens>
  rule <k> VID of _ => ve(VID |-> (en(!N:Int), e)) ...</k>  <ens> S => S |Set SetItem(en(!N)) </ens>
  rule <k> VID and EB => EB ~> plusVEL(VID |-> (en(!N:Int), e)) ...</k>  <ens> S => S |Set SetItem(en(!N)) </ens>
  rule <k> VID of _ and EB => EB ~> plusVEL(VID |-> (en(!N:Int), e)) ...</k>  <ens> S => S |Set SetItem(en(!N)) </ens>
  // ---- Patterns  E, v |- atpat => VE/FAIL,  E, v |- pat => VE/FAIL
  syntax KItem ::= matchPat(Pat, Val) | matchAtPat(AtPat, Val)                            // [eng]
  syntax PatFrame ::= layer(Map)       syntax KItem ::= PatFrame                          // [eng]
  // [132]
  rule <k> matchAtPat(wildPat, _) => .Map ...</k>
  // [133]  v = val(scon)
  rule <k> matchAtPat(SC:SCon, V) => .Map ...</k> requires V ==K valOfScon(SC)
  // [134]  v <> val(scon)
  rule <k> matchAtPat(SC:SCon, V) => FAIL ...</k> requires V =/=K valOfScon(SC)
  // [135]  vid notin Dom E  or  is of E(vid) = v
  rule <k> matchAtPat(VID:VId, V) => VID |-> (V, v) ...</k> <env> E </env>
       requires notBool inDomE(E, VID) orBool statusOf(lookupV(E, VID)) ==K v
  // [136]  E(longvid) = (v, is)   is <> v
  rule <k> matchAtPat(LV:LongVId, V) => .Map ...</k> <env> E </env>
       requires statusOf(lookupV(E, LV)) =/=K v andBool valOf(lookupV(E, LV)) ==K V
  // [137]  E(longvid) = (v', is)   is <> v   v <> v'
  rule <k> matchAtPat(LV:LongVId, V) => FAIL ...</k> <env> E </env>
       requires statusOf(lookupV(E, LV)) =/=K v andBool valOf(lookupV(E, LV)) =/=K V
  // [139]
  rule <k> matchAtPat(( P ), V) => matchPat(P, V) ...</k>
  // [143]
  rule <k> matchPat(AP:AtPat, V) => matchAtPat(AP, V) ...</k>
  // [144]  E(longvid) = (vid, c)   vid <> ref   v = (vid, v')   E, v' |- atpat => VE/FAIL
  rule <k> matchPat(LV AP, conv(VID, V')) => matchAtPat(AP, V') ...</k> <env> E </env>
       requires lookupV(E, LV) ==K (VID, c)
  // [145]  E(longvid) = (vid, c)   vid <> ref   v notin {vid} x Val
  rule <k> matchPat(LV AP, V) => FAIL ...</k> <env> E </env>
       requires statusOf(lookupV(E, LV)) ==K c andBool isVId(valOf(lookupV(E, LV))) andBool notBool isConvOf(V, valOf(lookupV(E, LV)))
  // [146]  E(longvid) = (en, e)   v = (en, v')   E, v' |- atpat => VE/FAIL
  rule <k> matchPat(LV AP, exv(EN, V')) => matchAtPat(AP, V') ...</k> <env> E </env>
       requires lookupV(E, LV) ==K (EN, e)
  // [147]  E(longvid) = (en, e)   v notin {en} x Val
  rule <k> matchPat(LV AP, V) => FAIL ...</k> <env> E </env>
       requires statusOf(lookupV(E, LV)) ==K e andBool notBool isExvOf(V, valOf(lookupV(E, LV)))
  // [148]  s(a) = v   s, E, v |- atpat => VE/FAIL, s
  rule <k> matchPat(LV AP, A:Addr) => matchAtPat(AP, V) ...</k> <env> E </env> <mem>... A |-> V ...</mem>
       requires valOf(lookupV(E, LV)) ==K refV
  // [149]  E, v |- pat => VE/FAIL
  rule <k> matchPat(VID as P, V) => matchPat(P, V) ~> layer(VID |-> (V, v)) ...</k>
  rule <k> VE:Map ~> layer(M) => M VE ...</k>
  syntax Bool ::= isConvOf(Val, Val) [function] | isExvOf(Val, Val) [function] | isExVal(Val) [function]  // [builtin]

  // ---- 7.3  Structure Expressions  B |- strexp => E / p
  // [150]
  rule <k> struct E:DEnv end => E ...</k>
  // [154]  B(funid) = (strid : I, strexp', B')   B |- strexp => E   B' + {strid |-> E |> I} |- strexp' => E'
  rule <k> FID ( E:DEnv ) => applyFunctor(lookupF(B, FID), E) ...</k> <B> B </B>
  rule <k> applyFunctor(funclos(SID, I, SX, B'), E) => SX ~> restoreB(B) ...</k> <B> B => basisPlusStr(B', SID, cutdown(E, I)) </B>
  rule <k> E':DEnv ~> restoreB(B) => E' ...</k> <B> _ => B </B>
  syntax KItem ::= applyFunctor(FunClos, DEnv) | restoreB(DBasis)                        // [eng]
  // glue outside N (rules 57, 87-89, 160-ish): [eng]
  rule <k> E:DEnv ~> TD:TopDec => TD ...</k> <env> E0 => plusEnv(E0, E) </env>
endmodule
