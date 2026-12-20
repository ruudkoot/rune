(* libraries: test/unit unicode language/prolog *)
(* Comprehensive unit tests for M13 (ISO/IEC TS 13211-3:2025 DCGs),
   M14 (ISO/IEC 13211-2:2000 Modules + shared PlModule IR),
   M17a (--modules=quintus module frontend),
   M20 compiler side (CHR omega_r source-to-source compiler), and
   M24/M25/M26 compiler side (:- table/1 & incremental dynamic expansion). *)
structure PlModulesExpandTest =
struct
  structure S = PlSource
  structure A = PlAst
  structure O = PlOp
  structure L = PlLexer
  structure P = PlParser
  structure Pr = PlPrint
  structure M = PlModule
  structure D = PlDcg
  structure C = PlChr
  structure T = PlTableExpand

  val check = Expect.that

  fun parseIsoTerm src = P.parseTerm (P.strictIsoState, "<iso>", src)
  fun parseSwiTerm src = P.parseTerm (P.swiState, "<swi>", src)
  fun parseIsoFile src = #1 (P.parseFile (P.strictIsoState, "<iso>", src))
  fun parseSwiFile src = #1 (P.parseFile (P.swiState, "<swi>", src))

  fun showCanon t = Pr.showCanonical t

  fun makeMemLoader (files : (string * string) list) : string -> string option =
    fn path =>
      case List.find (fn (p, _) => p = path) files of
        SOME (_, content) => SOME content
      | NONE => NONE

  fun isoCfgWith files : M.config = {
    mode = M.Iso13211_2,
    parserState = P.strictIsoState,
    libraryPaths = ["share/rprolog/iso"],
    loadFile = makeMemLoader files
  }

  fun quintusCfgWith files : M.config = {
    mode = M.Quintus,
    parserState = P.swiState,
    libraryPaths = ["share/rprolog/ext", "share/rprolog/iso"],
    loadFile = makeMemLoader files
  }

  fun isModErrKind want (M.ModuleError {kind, ...}) = kind = want
    | isModErrKind _ _ = false

  fun isDcgErrKind want (D.DcgError {kind, ...}) = kind = want
    | isDcgErrKind _ _ = false

  fun isChrErrKind want (C.ChrError {kind, ...}) = kind = want
    | isChrErrKind _ _ = false

  fun isTableErrKind want (T.TableError {kind, ...}) = kind = want
    | isTableErrKind _ _ = false

  (* Helper to search for a substring in a string *)
  fun containsSub (haystack : string, needle : string) : bool =
    let
      val hLen = String.size haystack
      val nLen = String.size needle
      fun matchAt i j =
        if j >= nLen then true
        else if String.sub (haystack, i + j) = String.sub (needle, j) then matchAt i (j + 1)
        else false
      fun scan i =
        if i + nLen > hLen then false
        else if matchAt i 0 then true
        else scan (i + 1)
    in
      nLen = 0 orelse scan 0
    end

  (* Helper to check if a term tree contains a Compound with given name & arity *)
  fun termHasFunctor (name : string, arity : int, term : A.term) : bool =
    case term of
      A.Atom (n, _) => n = name andalso arity = 0
    | A.Compound (n, args, _) =>
        (n = name andalso List.length args = arity)
        orelse List.exists (fn a => termHasFunctor (name, arity, a)) args
    | A.Dict (tag, kvs, _) =>
        termHasFunctor (name, arity, tag)
        orelse List.exists (fn (_, v) => termHasFunctor (name, arity, v)) kvs
    | _ => false

  fun itemHeadInfo (item : A.program_item) : (string * int) option =
    case item of
      A.Directive _ => NONE
    | A.Clause (term, _) =>
        let
          val head =
            case term of
              A.Compound (":-", [h, _], _) => h
            | _ => term
        in
          case head of
            A.Atom (n, _) => SOME (n, 0)
          | A.Compound (n, args, _) => SOME (n, List.length args)
          | _ => NONE
        end

  fun clausesFor (name : string, arity : int, items : A.program_item list) : A.term list =
    List.mapPartial
      (fn item =>
        case (item, itemHeadInfo item) of
          (A.Clause (t, _), SOME (n, a)) => if n = name andalso a = arity then SOME t else NONE
        | _ => NONE)
      items

  (* Verify every emitted item prints and reparses cleanly without syntax errors *)
  fun assertItemsRoundTrip (label : string, st : P.state, items : A.program_item list) =
    let
      val opts = {quoted = true, ignoreOps = false, numbervars = false, maxDepth = NONE, opTable = #ops st}
      fun checkOne item =
        let
          val txt = Pr.showItem opts item
          val reparsed = P.parseTerm (st, "<roundtrip>", txt)
          val origTerm =
            case item of
              A.Directive (g, sp) => A.Compound (":-", [g], sp)
            | A.Clause (c, _) => c
        in
          if A.equal (origTerm, reparsed) then ()
          else Expect.fail (label ^ ": round-trip mismatch for " ^ txt)
        end
    in
      List.app checkOne items
    end

  (* ======================================================================== *)
  (* 1. ISO/IEC 13211-2:2000 Modules (M14)                                    *)
  (* ======================================================================== *)

  fun testIsoModulesBasicAndReexport () =
    let
      val src = String.concatWith "\n" [
        ":- module(m1).",
        ":- export([pub/1, helper/2]).",
        ":- dynamic(state/1).",
        ":- end_module(m1).",
        "",
        ":- module(m2).",
        ":- reexport(m1, [pub/1]).",
        ":- export([mid/1]).",
        ":- end_module(m2).",
        "",
        ":- module(m3).",
        ":- import(m2, [pub/1, mid/1]).",
        ":- export([run/1]).",
        ":- end_module(m3).",
        "",
        ":- body(m1).",
        "priv(42).",
        "pub(X) :- priv(X).",
        "helper(X, Y) :- Y is X + 1.",
        ":- end_body(m1).",
        "",
        ":- body(m2).",
        "mid(X) :- pub(X).",
        ":- end_body(m2).",
        "",
        ":- body(m3).",
        "run(X) :- pub(X), mid(X), m1:helper(X, _).",
        ":- end_body(m3).",
        "",
        ":- import(m3, [run/1]).",
        "main(X) :- run(X), m2:pub(X).",
        ":- initialization(main(42))."
      ]
      val prog = M.resolveSource (M.strictIsoConfig, "iso_basic.pl", src)
      val m1 = valOf (M.findModule (prog, "m1"))
      val m2 = valOf (M.findModule (prog, "m2"))
      val m3 = valOf (M.findModule (prog, "m3"))
      val usr = valOf (M.findModule (prog, "user"))
      val m3Clauses = List.map (showCanon o #1) (#clauses m3)
      val usrClauses = List.map (showCanon o #1) (#clauses usr)
    in
      check ("mode is Iso13211_2", #mode prog = M.Iso13211_2);
      check ("entryModule is user", #entryModule prog = "user");
      check ("m1 exports pub/1", M.isExported (m1, {name = "pub", arity = 1}));
      check ("m1 does not export priv/1", not (M.isExported (m1, {name = "priv", arity = 1})));
      check ("m2 reexports pub/1", M.isExported (m2, {name = "pub", arity = 1}));
      check ("m2 iface maps pub/1 to origin m1:pub/1",
             List.exists
               (fn (lp, orig) =>
                 #name lp = "pub" andalso #arity lp = 1
                 andalso #module orig = "m1" andalso #name orig = "pub")
               (#exportedPreds (#iface m2)));
      check ("m1 state/1 marked dynamic in pred_def",
             List.exists (fn p => #name (#pi p) = "state" andalso #isDynamic p) (#preds m1));
      (* In m3, pub/1 imported from m2 resolves straight to defining origin m1:pub/1! *)
      check ("m3 run/1 qualifies pub->m1:pub, mid->m2:mid, m1:helper->m1:helper",
             List.exists (fn s =>
               containsSub (s, ":(m3,run(X))")
               andalso containsSub (s, ":(m1,pub(X))")
               andalso containsSub (s, ":(m2,mid(X))")
               andalso containsSub (s, ":(m1,helper(X,_))")) m3Clauses);
      (* In user, m2:pub(X) resolves through reexport to m1:pub(X) *)
      check ("user main/1 qualifies run->m3:run and m2:pub->m1:pub",
             List.exists (fn s =>
               containsSub (s, ":(user,main(X))")
               andalso containsSub (s, ":(m3,run(X))")
               andalso containsSub (s, ":(m1,pub(X))")) usrClauses);
      check ("initGoals has qualified user:main(42)",
             case #initGoals prog of
               [("user", g, _)] => showCanon g = ":(user,main(42))"
             | _ => false);
      check ("m3 iface dependencies include m2",
             List.exists (fn d => d = "m2") (#dependencies (#iface m3)))
    end

  fun testIsoMutualAndDiamond () =
    let
      (* Mutually recursive even/1 in m1 and odd/1 in m2 *)
      val mutualSrc = String.concatWith "\n" [
        ":- module(m1).",
        ":- export([even/1]).",
        ":- import(m2, [odd/1]).",
        ":- end_module(m1).",
        ":- module(m2).",
        ":- export([odd/1]).",
        ":- import(m1, [even/1]).",
        ":- end_module(m2).",
        ":- body(m1).",
        "even(0).",
        "even(N) :- N > 0, N1 is N - 1, odd(N1).",
        ":- end_body(m1).",
        ":- body(m2).",
        "odd(N) :- N > 0, N1 is N - 1, even(N1).",
        ":- end_body(m2)."
      ]
      val prog = M.resolveSource (M.strictIsoConfig, "mutual.pl", mutualSrc)
      val m1 = valOf (M.findModule (prog, "m1"))
      val m2 = valOf (M.findModule (prog, "m2"))

      (* Diamond reexport: same origin base:f/1 imported via left and right is NOT a clash *)
      val diamondSrc = String.concatWith "\n" [
        ":- module(base).",
        ":- export([f/1]).",
        ":- end_module(base).",
        ":- module(left).",
        ":- reexport(base, [f/1]).",
        ":- end_module(left).",
        ":- module(right).",
        ":- reexport(base, [f/1]).",
        ":- end_module(right).",
        ":- module(top).",
        ":- import(left, [f/1]).",
        ":- import(right, [f/1]).",
        ":- export([g/1]).",
        ":- end_module(top).",
        ":- body(base). f(1). :- end_body(base).",
        ":- body(top). g(X) :- f(X). :- end_body(top)."
      ]
      val dProg = M.resolveSource (M.strictIsoConfig, "diamond.pl", diamondSrc)
      val topMod = valOf (M.findModule (dProg, "top"))
    in
      check ("mutual m1 calls m2:odd",
             List.exists (fn (c, _) => containsSub (showCanon c, ":(m2,odd(N1))")) (#clauses m1));
      check ("mutual m2 calls m1:even",
             List.exists (fn (c, _) => containsSub (showCanon c, ":(m1,even(N1))")) (#clauses m2));
      check ("diamond top calls base:f",
             List.exists (fn (c, _) => containsSub (showCanon c, ":(base,f(X))")) (#clauses topMod))
    end

  fun testIsoEncapsulationAndErrors () =
    let
      val encapCall = String.concatWith "\n" [
        ":- module(m). :- export([pub/1]). :- end_module(m).",
        ":- body(m). priv(1). pub(X) :- priv(X). :- end_body(m).",
        "bad(X) :- m:priv(X)."
      ]
      val encapInit = String.concatWith "\n" [
        ":- module(m). :- export([pub/1]). :- end_module(m).",
        ":- body(m). priv(1). pub(X) :- priv(X). :- end_body(m).",
        ":- initialization(m:priv(1))."
      ]
      val encapAssert = String.concatWith "\n" [
        ":- module(m). :- export([pub/1]). :- end_module(m).",
        ":- body(m). :- dynamic(priv/1). pub(1). :- end_body(m).",
        "hack :- assertz(m:priv(99))."
      ]
      val unknownModCall = String.concatWith "\n" [
        "bad(X) :- ghost:foo(X)."
      ]
      val importPrivate = String.concatWith "\n" [
        ":- module(m). :- export([pub/1]). :- end_module(m).",
        ":- body(m). priv(1). pub(1). :- end_body(m).",
        ":- module(c). :- import(m, [priv/1]). :- end_module(c)."
      ]
      val importClash = String.concatWith "\n" [
        ":- module(m1). :- export([p/1]). :- end_module(m1).",
        ":- module(m2). :- export([p/1]). :- end_module(m2).",
        ":- module(c). :- import(m1, [p/1]). :- import(m2, [p/1]). :- end_module(c)."
      ]
      val localClash = String.concatWith "\n" [
        ":- module(m1). :- export([p/1]). :- end_module(m1).",
        ":- module(c). :- import(m1, [p/1]). :- end_module(c).",
        ":- body(m1). p(1). :- end_body(m1).",
        ":- body(c). p(2). :- end_body(c)."
      ]
      val exportConflict = String.concatWith "\n" [
        ":- module(m1). :- export([p/1]). :- end_module(m1).",
        ":- module(m2). :- export([p/1]). :- end_module(m2).",
        ":- module(c). :- reexport(m1, [p/1]). :- reexport(m2, [p/1]). :- end_module(c)."
      ]
      val mismatchEndMod = ":- module(a). :- end_module(b)."
      val mismatchEndBody = ":- module(a). :- end_module(a). :- body(a). :- end_body(b)."
      val clauseInIface = ":- module(a). foo(1). :- end_module(a)."
      val unclosedMod = ":- module(a). :- export([p/1])."
      val orphanBody = ":- body(ghost). p(1). :- end_body(ghost)."
      val dupIface = ":- module(a). :- end_module(a). :- module(a). :- end_module(a)."
      val encapCompound = String.concatWith "\n" [
        ":- module(m). :- export([pub/1]). :- end_module(m).",
        ":- body(m). pub(1). priv(2). :- end_body(m).",
        "bad :- m:(pub(1), priv(2))."
      ]
      val encapDcg = String.concatWith "\n" [
        ":- module(m). :- export([pub//0]). :- end_module(m).",
        ":- body(m). pub --> [a]. priv --> [b]. :- end_body(m).",
        "bad --> m:(pub, priv)."
      ]
    in
      Expect.raises ("M:priv rejected in ISO", isModErrKind "permission_error",
                     fn () => M.resolveSource (M.strictIsoConfig, "e1.pl", encapCall));
      Expect.raises ("M:(pub, priv) rejected in ISO", isModErrKind "permission_error",
                     fn () => M.resolveSource (M.strictIsoConfig, "e15.pl", encapCompound));
      Expect.raises ("DCG M:(pub, priv) rejected in ISO", isModErrKind "permission_error",
                     fn () => M.resolveSource (M.strictIsoConfig, "e16.pl", encapDcg));
      Expect.raises ("initialization(M:priv) rejected in ISO", isModErrKind "permission_error",
                     fn () => M.resolveSource (M.strictIsoConfig, "e2.pl", encapInit));
      Expect.raises ("assertz(M:priv) rejected in ISO", isModErrKind "permission_error",
                     fn () => M.resolveSource (M.strictIsoConfig, "e3.pl", encapAssert));
      Expect.raises ("unknown module M:foo rejected", isModErrKind "existence_error",
                     fn () => M.resolveSource (M.strictIsoConfig, "e4.pl", unknownModCall));
      Expect.raises ("import private rejected", isModErrKind "permission_error",
                     fn () => M.resolveSource (M.strictIsoConfig, "e5.pl", importPrivate));
      Expect.raises ("import clash rejected", isModErrKind "permission_error",
                     fn () => M.resolveSource (M.strictIsoConfig, "e6.pl", importClash));
      Expect.raises ("local-vs-import clash rejected", isModErrKind "permission_error",
                     fn () => M.resolveSource (M.strictIsoConfig, "e7.pl", localClash));
      Expect.raises ("export conflict rejected", isModErrKind "permission_error",
                     fn () => M.resolveSource (M.strictIsoConfig, "e8.pl", exportConflict));
      Expect.raises ("mismatched end_module rejected", isModErrKind "domain_error",
                     fn () => M.resolveSource (M.strictIsoConfig, "e9.pl", mismatchEndMod));
      Expect.raises ("mismatched end_body rejected", isModErrKind "domain_error",
                     fn () => M.resolveSource (M.strictIsoConfig, "e10.pl", mismatchEndBody));
      Expect.raises ("clause in interface rejected", isModErrKind "permission_error",
                     fn () => M.resolveSource (M.strictIsoConfig, "e11.pl", clauseInIface));
      Expect.raises ("unclosed module rejected", isModErrKind "syntax_error",
                     fn () => M.resolveSource (M.strictIsoConfig, "e12.pl", unclosedMod));
      Expect.raises ("orphan body rejected", isModErrKind "existence_error",
                     fn () => M.resolveSource (M.strictIsoConfig, "e13.pl", orphanBody));
      Expect.raises ("duplicate interface rejected", isModErrKind "permission_error",
                     fn () => M.resolveSource (M.strictIsoConfig, "e14.pl", dupIface))
    end

  fun testIsoRejectsQuintusDirectives () =
    let
      val qMod2 = ":- module(m, [p/1]). p(1)."
      val qUse1 = ":- use_module(library(lists))."
      val qUse2 = ":- use_module(library(lists), [append/3])."
      val qTransp = ":- module_transparent(p/1). p(1)."
      val qReexp1 = ":- reexport(library(lists))."
    in
      Expect.raises ("ISO rejects module/2", isModErrKind "permission_error",
                     fn () => M.resolveSource (M.strictIsoConfig, "q1.pl", qMod2));
      Expect.raises ("ISO rejects use_module/1", isModErrKind "permission_error",
                     fn () => M.resolveSource (M.strictIsoConfig, "q2.pl", qUse1));
      Expect.raises ("ISO rejects use_module/2", isModErrKind "permission_error",
                     fn () => M.resolveSource (M.strictIsoConfig, "q3.pl", qUse2));
      Expect.raises ("ISO rejects module_transparent/1", isModErrKind "permission_error",
                     fn () => M.resolveSource (M.strictIsoConfig, "q4.pl", qTransp));
      Expect.raises ("ISO rejects reexport/1", isModErrKind "permission_error",
                     fn () => M.resolveSource (M.strictIsoConfig, "q5.pl", qReexp1))
    end

  fun testIsoOperatorScopingAndMetaPredicates () =
    let
      (* Interface op exported to importer; body-private op does not leak *)
      val opSrc = String.concatWith "\n" [
        ":- module(m1).",
        ":- op(500, xfx, loves).",
        ":- export([(loves)/2]).",
        ":- end_module(m1).",
        ":- module(m2).",
        ":- import(m1, [loves/2]).",
        ":- export([check/2]).",
        ":- end_module(m2).",
        ":- body(m1).",
        ":- op(500, xfx, priv_op).",
        "alice loves bob.",
        "x priv_op y.",
        ":- end_body(m1).",
        ":- body(m2).",
        "check(X, Y) :- X loves Y.",
        ":- end_body(m2)."
      ]
      val prog = M.resolveSource (M.strictIsoConfig, "ops.pl", opSrc)
      val m1 = valOf (M.findModule (prog, "m1"))
      val m2 = valOf (M.findModule (prog, "m2"))

      (* Verify priv_op fails to parse in m2 *)
      val leakSrc = opSrc ^ "\n:- module(m3). :- import(m1, [loves/2]). :- end_module(m3).\n"
                    ^ ":- body(m3). bad(X, Y) :- X priv_op Y. :- end_body(m3)."

      (* Meta-predicates: 0, 1, :, ^, //, and ISO built-in meta-predicates *)
      val metaSrc = String.concatWith "\n" [
        ":- module(ho).",
        ":- meta_predicate(apply1(1, ?)).",
        ":- meta_predicate(wrap(:)).",
        ":- meta_predicate(run_dcg(//, ?)).",
        ":- export([apply1/2, wrap/1, run_dcg/2, all_local/1, grouped/1]).",
        ":- end_module(ho).",
        ":- body(ho).",
        "secret(1).",
        "secret(2).",
        "rel(a, 1).",
        "apply1(P, X) :- call(P, X).",
        "wrap(T) :- write(T).",
        "run_dcg(NT, L) :- phrase(NT, L).",
        "all_local(Xs) :- findall(X, secret(X), Xs).",
        "grouped(Xs) :- setof(X, Y^rel(Y, X), Xs).",
        ":- end_body(ho).",
        "",
        ":- import(ho, [apply1/2, wrap/1, run_dcg/2]).",
        "my_pred(10).",
        "my_nt --> [a].",
        "go(X, L) :- apply1(my_pred, X), wrap(foo), run_dcg(my_nt, L)."
      ]
      val mProg = M.resolveSource (M.strictIsoConfig, "meta.pl", metaSrc)
      val hoMod = valOf (M.findModule (mProg, "ho"))
      val usrMod = valOf (M.findModule (mProg, "user"))
      val hoStrs = List.map (showCanon o #1) (#clauses hoMod)
      val usrStrs = List.map (showCanon o #1) (#clauses usrMod)
    in
      check ("m1 exportedOps contains loves",
             List.exists (fn e => #name e = "loves" andalso #priority e = 500) (#exportedOps m1));
      check ("m1 exportedOps omits priv_op",
             not (List.exists (fn e => #name e = "priv_op") (#exportedOps m1)));
      check ("m2 body parsed X loves Y and qualified to m1:loves",
             List.exists (fn (c, _) => containsSub (showCanon c, ":(m1,loves(X,Y))")) (#clauses m2));
      Expect.raises ("body-private op does not leak to m3",
                     fn S.SyntaxError _ => true | _ => false,
                     fn () => M.resolveSource (M.strictIsoConfig, "leak.pl", leakSrc));
      check ("ho findall qualifies secret->ho:secret",
             List.exists (fn s => containsSub (s, "findall(X,:(ho,secret(X)),Xs)")) hoStrs);
      check ("ho setof qualifies Y^rel->Y^ho:rel",
             List.exists (fn s => containsSub (s, "setof(X,^(Y,:(ho,rel(Y,X))),Xs)")) hoStrs);
      check ("user apply1/wrap/run_dcg qualify caller args to user",
             List.exists (fn s =>
               containsSub (s, ":(ho,apply1(:(user,my_pred),X))")
               andalso containsSub (s, ":(ho,wrap(:(user,foo)))")
               andalso containsSub (s, ":(ho,run_dcg(:(user,my_nt),L))")) usrStrs)
    end

  fun testIncludeAndEnsureLoaded () =
    let
      val files = [
        ("inc_part.pl", "inc_fact(7)."),
        ("lib_mod.pl",
         ":- module(libm). :- export([val_x/1]). :- end_module(libm).\n"
         ^ ":- body(libm). val_x(99). :- end_body(libm)."),
        ("cyc_a.pl", ":- include(cyc_b)."),
        ("cyc_b.pl", ":- include(cyc_a).")
      ]
      val mainSrc = String.concatWith "\n" [
        ":- ensure_loaded(lib_mod).",
        ":- ensure_loaded(lib_mod).", (* duplicate ensure_loaded must be idempotent! *)
        ":- include(inc_part).",
        ":- import(libm, [val_x/1]).",
        "go(A, B) :- inc_fact(A), val_x(B)."
      ]
      val cfg = isoCfgWith files
      val prog = M.resolveSource (cfg, "main.pl", mainSrc)
      val usr = valOf (M.findModule (prog, "user"))
      val libm = valOf (M.findModule (prog, "libm"))
    in
      check ("included fact present in user",
             List.exists (fn (c, _) => showCanon c = ":(user,inc_fact(7))") (#clauses usr));
      check ("ensure_loaded module loaded once", List.length (#clauses libm) = 1);
      check ("user calls libm:val_x",
             List.exists (fn (c, _) => containsSub (showCanon c, ":(libm,val_x(B))")) (#clauses usr));
      Expect.raises ("cyclic include rejected", isModErrKind "permission_error",
                     fn () => M.resolveSource (cfg, "cyc_a.pl", ":- include(cyc_b)."))
    end

  (* ======================================================================== *)
  (* 2. Quintus / SWI Modules (M17a)                                          *)
  (* ======================================================================== *)

  fun testQuintusModules () =
    let
      val files = [
        ("share/rprolog/ext/myutil.pl", String.concatWith "\n" [
          ":- module(myutil, [double/2, triple/2, num//1, likes/2, op(500, xfx, likes)]).",
          ":- meta_predicate apply_u(1, ?).",
          ":- module_transparent(secret_hook/1).",
          ":- export(apply_u/2).",
          "double(X, Y) :- Y is X * 2.",
          "triple(X, Y) :- Y is X * 3.",
          "priv_only(42).",
          "secret_hook(X) :- priv_only(X).",
          "apply_u(P, X) :- call(P, X).",
          "num(X) --> [X].",
          "alice likes prolog."
        ]),
        ("share/rprolog/iso/base_iso.pl", String.concatWith "\n" [
          ":- module(base_iso, [iso_ok/0]).",
          "iso_ok."
        ]),
        ("mid_reexp.pl", String.concatWith "\n" [
          ":- module(mid_reexp, []).",
          ":- reexport(library(myutil), [double/2 as dbl, op(500, xfx, likes)])."
        ]),
        ("cyc1.pl", String.concatWith "\n" [
          ":- module(cyc1, [e/1]).",
          ":- use_module(cyc2).",
          "e(0).",
          "e(N) :- N > 0, N1 is N - 1, o(N1)."
        ]),
        ("cyc2.pl", String.concatWith "\n" [
          ":- module(cyc2, [o/1]).",
          ":- use_module(cyc1).",
          "o(N) :- N > 0, N1 is N - 1, e(N1)."
        ])
      ]
      val cfg = quintusCfgWith files

      (* Test 1: use_module(library(myutil)) with op export, DCG export, and Quintus M:priv *)
      val app1Src = String.concatWith "\n" [
        ":- module(app1, [run/2]).",
        ":- use_module(library(myutil)).",
        ":- use_module(library(base_iso)).",
        "run(X, Y) :- double(X, Y), alice likes prolog, iso_ok, myutil:priv_only(_)."
      ]
      val p1 = M.resolveSource (cfg, "app1.pl", app1Src)
      val app1 = valOf (M.findModule (p1, "app1"))
      val myutil = valOf (M.findModule (p1, "myutil"))

      (* Test 2: use_module with alias `as` and DCG alias *)
      val app2Src = String.concatWith "\n" [
        ":- module(app2, [go/2]).",
        ":- use_module(library(myutil), [double/2 as d2, num//1 as digit]).",
        "go(X, Y) :- d2(X, Y).",
        "parse_d(D) --> digit(D)."
      ]
      val p2 = M.resolveSource (cfg, "app2.pl", app2Src)
      val app2 = valOf (M.findModule (p2, "app2"))

      (* Test 3: use_module with except([...]) *)
      val app3Src = String.concatWith "\n" [
        ":- module(app3, [triple/2, test/2]).",
        ":- use_module(library(myutil), except([triple/2])).",
        "triple(X, X).", (* allowed because triple/2 was excluded! *)
        "test(X, Y) :- double(X, T), triple(T, Y)."
      ]
      val p3 = M.resolveSource (cfg, "app3.pl", app3Src)
      val app3 = valOf (M.findModule (p3, "app3"))

      (* Test 4: transitive reexport with alias and operator export *)
      val app4Src = String.concatWith "\n" [
        ":- module(app4, [use_it/2]).",
        ":- use_module(mid_reexp).",
        "use_it(X, Y) :- dbl(X, Y), a likes b."
      ]
      val p4 = M.resolveSource (cfg, "app4.pl", app4Src)
      val app4 = valOf (M.findModule (p4, "app4"))

      (* Test 5: cyclic use_module between cyc1.pl and cyc2.pl *)
      val pCyc = M.resolveSource (cfg, "cyc1.pl", valOf (makeMemLoader files "cyc1.pl"))
      val cyc1 = valOf (M.findModule (pCyc, "cyc1"))
      val cyc2 = valOf (M.findModule (pCyc, "cyc2"))
    in
      check ("myutil exports num/3 (from num//1)", M.isExported (myutil, {name = "num", arity = 3}));
      check ("myutil exports apply_u/2 via export/1", M.isExported (myutil, {name = "apply_u", arity = 2}));
      check ("myutil marks secret_hook/1 transparent",
             List.exists (fn p => #name (#pi p) = "secret_hook" andalso #isTransparent p) (#preds myutil));
      check ("app1 parses exported operator `likes` and allows myutil:priv_only",
             List.exists (fn (c, _) =>
               let val s = showCanon c in
                 containsSub (s, ":(myutil,double(X,Y))")
                 andalso containsSub (s, ":(myutil,likes(alice,prolog))")
                 andalso containsSub (s, ":(base_iso,iso_ok)")
                 andalso containsSub (s, ":(myutil,priv_only(_))")
               end) (#clauses app1));
      check ("app2 resolves alias d2->myutil:double and digit//1->myutil:num",
             List.exists (fn (c, _) => containsSub (showCanon c, ":(myutil,double(X,Y))")) (#clauses app2)
             andalso List.exists (fn (c, _) => containsSub (showCanon c, ":(myutil,num(D))")) (#clauses app2));
      check ("app3 except([triple/2]) allows local triple/2 while importing double/2",
             List.exists (fn (c, _) =>
               let val s = showCanon c in
                 containsSub (s, ":(myutil,double(X,T))")
                 andalso containsSub (s, ":(app3,triple(T,Y))")
               end) (#clauses app3));
      check ("app4 resolves aliased reexport dbl->myutil:double and operator-only reexport likes->app4:likes",
             List.exists (fn (c, _) =>
               let val s = showCanon c in
                 containsSub (s, ":(myutil,double(X,Y))")
                 andalso containsSub (s, ":(app4,likes(a,b))")
               end) (#clauses app4));
      check ("cyclic use_module resolves cyc1->cyc2:o and cyc2->cyc1:e",
             List.exists (fn (c, _) => containsSub (showCanon c, ":(cyc2,o(N1))")) (#clauses cyc1)
             andalso List.exists (fn (c, _) => containsSub (showCanon c, ":(cyc1,e(N1))")) (#clauses cyc2));
      (* Importing private predicate via use_module/2 is still rejected in Quintus *)
      Expect.raises ("Quintus use_module/2 rejects non-exported predicate",
                     isModErrKind "permission_error",
                     fn () => M.resolveSource (cfg, "bad.pl",
                                ":- use_module(library(myutil), [priv_only/1])."));
      (* ISO-only module/1 rejected under Quintus *)
      Expect.raises ("Quintus rejects ISO module/1",
                     isModErrKind "permission_error",
                     fn () => M.resolveSource (cfg, "iso_in_q.pl", ":- module(m). :- end_module(m)."))
    end

  (* ======================================================================== *)
  (* 3. ISO/IEC TS 13211-3:2025 DCG Expansion (M13)                           *)
  (* ======================================================================== *)

  fun testDcgConstructsAndTco () =
    let
      fun expIso src = showCanon (D.expandRule (parseIsoTerm src))
      fun expSwi src = showCanon (D.expandRule (parseSwiTerm src))

      val rEmpty = expIso "eps --> []."
      val rTerms = expIso "ab --> [a, b]."
      val rStrCodes = expIso "hi --> \"hi\"."
      val rTco = expIso "seq --> [1], seq."
      val rChain = expIso "p --> a, b, c."
      val rGoalLead = expIso "p(X) --> {X > 0}, q(X)."
      val rGoalTrail = expIso "p(X) --> q(X), {X > 0}."
      val rGoalOnly = expIso "p(X) --> {X > 0}."
      val rCutOnly = expIso "p --> !."
      val rCutLead = expIso "p --> !, q."
      val rCutTrail = expIso "p --> q, !."
      val rCutDisj = expIso "p --> ([1], ! ; [2])."
      val rDisjBar = expIso "p --> ([1] | [2])."
      val rIfThen = expIso "p --> (a -> b)."
      val rIfThenElse = expIso "p --> (a -> b ; c)."
      val rSoftCut = expSwi "p --> (a *-> b ; c)."
      val rNegOnly = expIso "p --> \\+ a."
      val rNegLead = expIso "p(X) --> \\+ [a], [X]."
      val rCallN = expIso "p(F, A) --> call(F, A)."
      val rPhraseNt = expIso "p(G) --> phrase(G)."
      val rVarNt = expIso "run(G) --> G."
      val rModNt = expIso "p --> m:q(1)."
      val rModDist = expIso "p --> m:(a, {g}, b)."
      val rModVar = expIso "p(G) --> m:G."
      val rPushback = expIso "peek(X), [X] --> [X]."
      val rPushback2 = expIso "ins, [a, b] --> q."
      val rModHeadPb = expIso "m:peek(X), [X] --> [X]."
      val rCollision = expIso "coll(_S0, _S1) --> [_S0], q(_S1)."

      (* Check double_quotes = chars via file parsing *)
      val charsItems =
        D.expandItems (parseIsoFile ":- set_prolog_flag(double_quotes, chars).\nw --> \"ab\".")
      val wClause =
        case charsItems of
          [A.Directive _, A.Clause (c, _)] => showCanon c
        | _ => ""
    in
      Expect.eq (fn s => s) ("eps --> []",
        ":-(eps(_S0,_S1),=(_S0,_S1))", fn () => rEmpty);
      Expect.eq (fn s => s) ("ab --> [a, b]",
        ":-(ab(_S0,_S1),=(_S0,'.'(a,'.'(b,_S1))))", fn () => rTerms);
      Expect.eq (fn s => s) ("hi --> \"hi\" (ISO codes)",
        ":-(hi(_S0,_S1),=(_S0,'.'(104,'.'(105,_S1))))", fn () => rStrCodes);
      Expect.eq (fn s => s) ("w --> \"ab\" (chars)",
        ":-(w(_S0,_S1),=(_S0,'.'(a,'.'(b,_S1))))", fn () => wClause);
      (* Tail-call preservation: seq(_S2, _S1) directly with NO trailing = *)
      Expect.eq (fn s => s) ("TCO: seq --> [1], seq",
        ":-(seq(_S0,_S1),','(=(_S0,'.'(1,_S2)),seq(_S2,_S1)))", fn () => rTco);
      Expect.eq (fn s => s) ("TCO: p --> a, b, c",
        ":-(p(_S0,_S1),','(a(_S0,_S2),','(b(_S2,_S3),c(_S3,_S1))))", fn () => rChain);
      (* Goal escape: leading threads directly, trailing preserves steadfast S1 = S2 *)
      Expect.eq (fn s => s) ("leading {Goal}",
        ":-(p(X,_S0,_S1),','(>(X,0),q(X,_S0,_S1)))", fn () => rGoalLead);
      Expect.eq (fn s => s) ("trailing {Goal} steadfast",
        ":-(p(X,_S0,_S1),','(q(X,_S0,_S2),','(>(X,0),=(_S1,_S2))))", fn () => rGoalTrail);
      Expect.eq (fn s => s) ("standalone {Goal}",
        ":-(p(X,_S0,_S1),','(>(X,0),=(_S1,_S0)))", fn () => rGoalOnly);
      (* Cut threading: steadfast! *)
      Expect.eq (fn s => s) ("standalone cut",
        ":-(p(_S0,_S1),','(!,=(_S1,_S0)))", fn () => rCutOnly);
      Expect.eq (fn s => s) ("leading cut",
        ":-(p(_S0,_S1),','(!,q(_S0,_S1)))", fn () => rCutLead);
      Expect.eq (fn s => s) ("trailing cut steadfast",
        ":-(p(_S0,_S1),','(q(_S0,_S2),','(!,=(_S1,_S2))))", fn () => rCutTrail);
      Expect.eq (fn s => s) ("cut inside disjunction steadfast",
        ":-(p(_S0,_S1),;(','(=(_S0,'.'(1,_S2)),','(!,=(_S1,_S2))),=(_S0,'.'(2,_S1))))",
        fn () => rCutDisj);
      (* Disjunction |, ->, -> ;, *-> ;, \+ *)
      Expect.eq (fn s => s) ("disjunction |",
        ":-(p(_S0,_S1),;(=(_S0,'.'(1,_S1)),=(_S0,'.'(2,_S1))))", fn () => rDisjBar);
      Expect.eq (fn s => s) ("if-then",
        ":-(p(_S0,_S1),->(a(_S0,_S2),b(_S2,_S1)))", fn () => rIfThen);
      Expect.eq (fn s => s) ("if-then-else TCO",
        ":-(p(_S0,_S1),;(->(a(_S0,_S2),b(_S2,_S1)),c(_S0,_S1)))", fn () => rIfThenElse);
      Expect.eq (fn s => s) ("soft-cut *->",
        ":-(p(_S0,_S1),;(*->(a(_S0,_S2),b(_S2,_S1)),c(_S0,_S1)))", fn () => rSoftCut);
      Expect.eq (fn s => s) ("negation standalone",
        ":-(p(_S0,_S1),','(\\+(a(_S0,_S2)),=(_S1,_S0)))", fn () => rNegOnly);
      Expect.eq (fn s => s) ("negation leading",
        ":-(p(X,_S0,_S1),','(\\+(=(_S0,'.'(a,_S2))),=(_S0,'.'(X,_S1))))", fn () => rNegLead);
      (* Meta-nonterminals & module qualification *)
      Expect.eq (fn s => s) ("call//2",
        ":-(p(F,A,_S0,_S1),call(F,A,_S0,_S1))", fn () => rCallN);
      Expect.eq (fn s => s) ("phrase//1",
        ":-(p(G,_S0,_S1),phrase(G,_S0,_S1))", fn () => rPhraseNt);
      Expect.eq (fn s => s) ("variable nonterminal",
        ":-(run(G,_S0,_S1),phrase(G,_S0,_S1))", fn () => rVarNt);
      Expect.eq (fn s => s) ("M:nt",
        ":-(p(_S0,_S1),:(m,q(1,_S0,_S1)))", fn () => rModNt);
      Expect.eq (fn s => s) ("M:(a, {g}, b)",
        ":-(p(_S0,_S1),','(:(m,a(_S0,_S2)),','(:(m,g),:(m,b(_S2,_S1)))))", fn () => rModDist);
      Expect.eq (fn s => s) ("M:Var",
        ":-(p(G,_S0,_S1),phrase(:(m,G),_S0,_S1))", fn () => rModVar);
      (* Pushback / semicontext *)
      Expect.eq (fn s => s) ("peek(X), [X] --> [X]",
        ":-(peek(X,_S0,_S1),','(=(_S0,'.'(X,_S2)),=(_S1,'.'(X,_S2))))", fn () => rPushback);
      Expect.eq (fn s => s) ("ins, [a, b] --> q",
        ":-(ins(_S0,_S1),','(q(_S0,_S2),=(_S1,'.'(a,'.'(b,_S2)))))", fn () => rPushback2);
      Expect.eq (fn s => s) ("m:peek(X), [X] --> [X]",
        ":-(:(m,peek(X,_S0,_S1)),','(=(_S0,'.'(X,_S2)),=(_S1,'.'(X,_S2))))", fn () => rModHeadPb);
      (* Fresh variables avoid existing _S0, _S1 *)
      Expect.eq (fn s => s) ("collision-free fresh vars",
        ":-(coll(_S0,_S1,_S2,_S3),','(=(_S2,'.'(_S0,_S4)),q(_S1,_S4,_S3)))", fn () => rCollision);
      (* headIndicator *)
      check ("headIndicator for peek(X), [X] --> [X] is peek/3",
             case D.headIndicator (parseIsoTerm "peek(X), [X] --> [X].") of
               SOME {module = NONE, name = "peek", arity = 3} => true
             | _ => false);
      (* expandBody directly *)
      Expect.eq (fn s => s) ("expandBody standalone",
        "','(=(L0,'.'(a,_S0)),b(_S0,L1))",
        fn () => showCanon (D.expandBody (parseIsoTerm "([a], b).",
                                          A.Var ("L0", S.noSpan), A.Var ("L1", S.noSpan))));
      (* Round-trip print & reparse *)
      assertItemsRoundTrip ("dcg-roundtrip", P.strictIsoState,
        D.expandItems (parseIsoFile (String.concatWith "\n" [
          "expr(E) --> term(T), expr_rest(T, E).",
          "expr_rest(Acc, E) --> \"+\", !, term(T), {Acc1 = add(Acc, T)}, expr_rest(Acc1, E).",
          "expr_rest(E, E) --> [].",
          "peek(X), [X] --> [X]."
        ])))
    end

  fun testDcgErrors () =
    let
      fun bad src = fn () => D.expandRule (parseIsoTerm src)
    in
      Expect.raises ("variable head", isDcgErrKind "instantiation_error", bad "X --> [a].");
      Expect.raises ("numeric head", isDcgErrKind "type_error", bad "1 --> [a].");
      Expect.raises ("list head", isDcgErrKind "permission_error", bad "[a] --> [b].");
      Expect.raises ("empty list head", isDcgErrKind "permission_error", bad "[] --> [a].");
      Expect.raises ("curly head", isDcgErrKind "permission_error", bad "{g} --> [a].");
      Expect.raises ("cut head", isDcgErrKind "permission_error", bad "! --> [a].");
      Expect.raises ("disj head", isDcgErrKind "permission_error", bad "(a ; b) --> [c].");
      Expect.raises ("non-list pushback", isDcgErrKind "type_error", bad "p, bad --> [a].");
      Expect.raises ("open-tail pushback", isDcgErrKind "instantiation_error", bad "p, [a|X] --> [a].");
      Expect.raises ("var pushback", isDcgErrKind "instantiation_error", bad "p, X --> [a].");
      Expect.raises ("non-callable body", isDcgErrKind "type_error", bad "a --> 123.");
      Expect.raises ("improper terminal list", isDcgErrKind "type_error", bad "a --> [1|2].");
      Expect.raises ("open terminal list", isDcgErrKind "instantiation_error", bad "a --> [1|X].")
    end

  (* ======================================================================== *)
  (* 4. CHR omega_r Source-to-Source Compiler (M20)                           *)
  (* ======================================================================== *)

  fun testChrLeqSolver () =
    let
      val src = String.concatWith "\n" [
        ":- chr_constraint leq/2.",
        "reflexivity @ leq(X, X) <=> true.",
        "antisymmetry @ leq(X, Y), leq(Y, X) <=> X = Y.",
        "idempotence @ leq(X, Y) \\ leq(X, Y) <=> true.",
        "transitivity @ leq(X, Y), leq(Y, Z) ==> leq(X, Z)."
      ]
      val res = C.compileItems (parseSwiFile src)
      val items = #items res
      val occ1 = clausesFor ("$chr_occ$leq$2$1", 3, items)
      val occ4 = clausesFor ("$chr_occ$leq$2$4", 3, items)
      val storeStep = clausesFor ("$chr_store$leq$2", 3, items)
      val occ6Join = clausesFor ("$chr_join$leq$2$6$1", 7, items)
      val occ7Join = clausesFor ("$chr_join$leq$2$7$1", 7, items)
      val entry = clausesFor ("leq", 2, items)
      val wakeup = clausesFor ("chr_wakeup", 1, items)
      val findC = clausesFor ("find_chr_constraint", 1, items)
      val showC = clausesFor ("chr_show_store", 1, items)
    in
      check ("leq parses 1 constraint", List.length (#constraints res) = 1);
      check ("leq parses 4 rules", List.length (#rules res) = 4);
      (* Entry uses late storage: passes '$chr_none' to occ_1 without immediate $chr_store_add! *)
      check ("leq/2 entry uses late storage ($chr_none -> occ_1)",
             List.length entry = 1
             andalso containsSub (showCanon (List.hd entry), "'$chr_occ$leq$2$1'(_X1,_X2,'$chr_none')")
             andalso not (termHasFunctor ("$chr_store_add", 3, List.hd entry)));
      (* Occ 1 is reflexivity: uses one-way == matching (NOT unification!) *)
      check ("occ_1 reflexivity uses one-way == matching",
             List.length occ1 = 2
             andalso termHasFunctor ("==", 2, List.hd occ1));
      (* Occ 4 is idempotence removed head (before storage transition!) *)
      check ("occ_4 idempotence removed falls through to $chr_store$leq$2",
             List.length occ4 = 2
             andalso containsSub (showCanon (List.nth (occ4, 1)), "'$chr_store$leq$2'"));
      (* Store transition calls $chr_store_add + $chr_attach_vars and enters occ_5 (idempotence kept) *)
      check ("store transition adds to store, attaches vars, enters occ_5",
             List.length storeStep = 1
             andalso termHasFunctor ("$chr_store_add", 3, List.hd storeStep)
             andalso termHasFunctor ("$chr_attach_vars", 2, List.hd storeStep)
             andalso containsSub (showCanon (List.hd storeStep), "'$chr_occ$leq$2$5'"));
      (* Transitivity occurrences 6 and 7 both emit $chr_history_check_add in canonical head order! *)
      check ("transitivity occ_6 (active=head 1) checks history with [_PId, _ActiveId]",
             List.exists (fn c =>
               termHasFunctor ("$chr_history_check_add", 2, c)
               andalso containsSub (showCanon c, "'$chr_history_check_add'('$chr_rule'(transitivity,4),'.'(_PId_"))
               occ6Join);
      check ("transitivity occ_7 (active=head 0) checks history with [_ActiveId, _PId]",
             List.exists (fn c =>
               termHasFunctor ("$chr_history_check_add", 2, c)
               andalso containsSub (showCanon c, "'$chr_history_check_add'('$chr_rule'(transitivity,4),'.'(_ActiveId_"))
               occ7Join);
      (* Distinctness check \== and liveness check $chr_store_alive present *)
      check ("transitivity join checks distinct IDs and liveness",
             List.exists (fn c =>
               termHasFunctor ("\\==", 2, c)
               andalso termHasFunctor ("$chr_store_alive", 1, c)) occ6Join);
      (* Introspection and wakeup hooks emitted *)
      check ("chr_wakeup/1 emitted", List.length wakeup = 1);
      check ("find_chr_constraint/1 emitted", List.length findC = 1);
      check ("chr_show_store/1 emitted", List.length showC = 1);
      assertItemsRoundTrip ("chr-leq-roundtrip", P.swiState, items)
    end

  fun testChrGcdPrimesPassiveAnd3Head () =
    let
      (* GCD: simplification + simpagation + guard *)
      val gcdSrc = String.concatWith "\n" [
        ":- chr_constraint gcd/1.",
        "gcd(0) <=> true.",
        "gcd(N) \\ gcd(M) <=> N =< M | L is M - N, gcd(L)."
      ]
      val gcdRes = C.compileItems (parseSwiFile gcdSrc)
      val gcdJoin1 = clausesFor ("$chr_join$gcd$1$2$1", 5, #items gcdRes)

      (* Primes sieve: two constraints + guard + simpagation *)
      val primesSrc = String.concatWith "\n" [
        ":- chr_constraint candidate/1, prime/1.",
        "candidate(1) <=> true.",
        "candidate(N) <=> N > 1 | N1 is N - 1, prime(N), candidate(N1).",
        "prime(I) \\ prime(J) <=> J mod I =:= 0 | true."
      ]
      val primesRes = C.compileItems (parseSwiFile primesSrc)

      (* Passive pragma: head 2 marked passive -> generates 0 occurrences for b/1! *)
      val passiveSrc = String.concatWith "\n" [
        ":- op(500, xfx, '#').",
        ":- chr_constraint a/1, b/1.",
        "a(X), b(X) # Id <=> true pragma passive(Id)."
      ]
      val passiveRes = C.compileItems (parseSwiFile passiveSrc)
      val bOcc1 = clausesFor ("$chr_occ$b$1$1", 2, #items passiveRes)
      val aOcc1 = clausesFor ("$chr_occ$a$1$1", 2, #items passiveRes)

      (* Also test pragma passive(HeadTerm) directly *)
      val passiveTermSrc = String.concatWith "\n" [
        ":- chr_constraint p/1, q/1.",
        "p(X), q(X) <=> true pragma passive(q(X))."
      ]
      val passiveTermRes = C.compileItems (parseSwiFile passiveTermSrc)

      (* 3-headed propagation + 3-headed simpagation + chr_option(check_guard_bindings, off) *)
      val threeSrc = String.concatWith "\n" [
        ":- chr_option(check_guard_bindings, off).",
        ":- chr_option(late_storage, off).",
        ":- chr_type node == int.",
        ":- chr_constraint h1/1, h2/2, h3/1, out/2.",
        "tri @ h1(X), h2(X, Y), h3(Y) ==> X < Y | out(X, Y).",
        "simp3 @ h1(X) \\ h2(X, Y), h3(Y) <=> true."
      ]
      val threeRes = C.compileItems (parseSwiFile threeSrc)
      val h1Join1 = clausesFor ("$chr_join$h1$1$1$1", 5, #items threeRes)
      val h1Join2 = clausesFor ("$chr_join$h1$1$1$2", 7, #items threeRes)
      val h1Entry = clausesFor ("h1", 1, #items threeRes)
    in
      check ("gcd guard wrapped in $chr_guard by default",
             List.exists (fn c => termHasFunctor ("$chr_guard", 2, c)) gcdJoin1);
      check ("primes compiles 2 constraints and 3 rules",
             List.length (#constraints primesRes) = 2 andalso List.length (#rules primesRes) = 3);
      check ("passive b/1 generates NO occ_1", List.null bOcc1);
      check ("active a/1 generates occ_1", not (List.null aOcc1));
      check ("pragma passive(q(X)) marks q passive",
             case #rules passiveTermRes of
               [r] => List.exists (fn h => #name h = "q" andalso #passive h) (#heads r)
             | _ => false);
      check ("3-head nested join_1 and join_2 emitted",
             not (List.null h1Join1) andalso not (List.null h1Join2));
      check ("3-head join_2 checks history and omits $chr_guard when check_guard_bindings=off",
             List.exists (fn c =>
               termHasFunctor ("$chr_history_check_add", 2, c)
               andalso not (termHasFunctor ("$chr_guard", 2, c))) h1Join2);
      check ("late_storage=off inserts into store directly in h1/1 entry",
             List.length h1Entry = 1
             andalso termHasFunctor ("$chr_store_add", 3, List.hd h1Entry));
      check ("chr_type captured in metadata", List.length (#types threeRes) = 1);
      assertItemsRoundTrip ("chr-gcd-roundtrip", P.swiState, #items gcdRes);
      assertItemsRoundTrip ("chr-primes-roundtrip", P.swiState, #items primesRes);
      assertItemsRoundTrip ("chr-3head-roundtrip", P.swiState, #items threeRes)
    end

  fun testChrErrors () =
    let
      fun compile src = fn () => C.compileItems (parseSwiFile src)
    in
      Expect.raises ("undeclared head constraint", isChrErrKind "existence_error",
                     compile "foo(X) <=> true.");
      Expect.raises ("simpagation \\ with ==>", isChrErrKind "syntax_error",
                     compile ":- chr_constraint a/1, b/1. a(X) \\ b(X) ==> true.");
      Expect.raises ("invalid pragma passive target", isChrErrKind "domain_error",
                     compile ":- chr_constraint a/1. a(X) <=> true pragma passive(z(X)).");
      Expect.raises ("unsupported chr_option", isChrErrKind "domain_error",
                     compile ":- chr_option(bogus_opt, on).")
    end

  (* ======================================================================== *)
  (* 5. SLG Tabling & Incremental Dynamic Expansion (M24/M25/M26)             *)
  (* ======================================================================== *)

  fun testTableExpandAndIncrDynamic () =
    let
      val src = String.concatWith "\n" [
        ":- dynamic edge/2 as incremental.",
        ":- dynamic plain_dyn/1.",
        ":- table path/2 as (variant, incremental).",
        ":- table (reach/2, mono/1) as monotonic.",
        ":- table sp(+, -, min).",
        ":- table best(+, -, lattice(or/3)) as incremental.",
        ":- table rank(_, -, max, sum, po(lt/2), first, last).",
        ":- table loop/0.",
        "",
        "path(X, Y) :- edge(X, Y).",
        "path(X, Z) :- path(X, Y), edge(Y, Z).",
        "sp(X, Y, D) :- edge_w(X, Y, D).",
        "sp(X, Z, D) :- sp(X, Y, D1), edge_w(Y, Z, D2), D is D1 + D2.",
        "loop :- loop.",
        "untabled(1)."
      ]
      val res = T.expandItems (parseSwiFile src)
      val items = #items res
      val pathWrap = clausesFor ("path", 2, items)
      val pathWorker = clausesFor ("$tabled_worker$path", 2, items)
      val spWrap = clausesFor ("sp", 3, items)
      val loopWrap = clausesFor ("loop", 0, items)
      val loopWorker = clausesFor ("$tabled_worker$loop", 0, items)
      val untabled = clausesFor ("untabled", 1, items)
      val hasIdgDir =
        List.exists
          (fn A.Directive (A.Compound ("$idg_dynamic", [_, _], _), _) => true | _ => false)
          items
      val hasPlainEdgeDyn =
        List.exists
          (fn A.Directive (A.Compound ("dynamic", [A.Compound ("/", [A.Atom ("edge", _), A.Int (n, _)], _)], _), _) =>
                IntInf.toInt n = 2
            | _ => false)
          items
      val bestSpec = valOf (List.find (fn s => #name s = "best") (#tabled res))
      val rankSpec = valOf (List.find (fn s => #name s = "rank") (#tabled res))
    in
      check ("7 tabled predicates parsed", List.length (#tabled res) = 7);
      check ("1 incremental dynamic predicate parsed", List.length (#incrementalDynamics res) = 1);
      check ("edge/2 recorded as incremental dynamic",
             case #incrementalDynamics res of
               [d] => #name d = "edge" andalso #arity d = 2 andalso #incremental d
             | _ => false);
      check ("emits $idg_dynamic directive for edge/2", hasIdgDir);
      check ("emits normalized plain :- dynamic edge/2", hasPlainEdgeDyn);
      (* Wrapper calls $table_call(Spec, path(_T1,_T2), '$tabled_worker$path'(_T1,_T2)) *)
      check ("path/2 has single $table_call wrapper",
             List.length pathWrap = 1
             andalso containsSub (showCanon (List.hd pathWrap),
               "'$table_call'(table_spec(variant,none,'.'(variant,'.'(incremental,[]))),path(_T1,_T2),'$tabled_worker$path'(_T1,_T2))"));
      (* Worker clauses preserve recursive call to path/2 (NOT worker!) *)
      check ("$tabled_worker$path/2 has 2 clauses and keeps recursive call to path/2",
             List.length pathWorker = 2
             andalso containsSub (showCanon (List.nth (pathWorker, 1)), "path(X,Y)")
             andalso not (containsSub (showCanon (List.nth (pathWorker, 1)), "'$tabled_worker$path'(X,Y)")));
      (* Mode-directed specs *)
      check ("best(+, -, lattice(or/3)) parsed with incremental=true",
             #incremental bestSpec
             andalso case #modes bestSpec of
               SOME [T.ModeIndex, T.ModeOut, T.ModeLattice {module = NONE, name = "or", arity = 3}] => true
             | _ => false);
      check ("rank(_, -, max, sum, po(lt/2), first, last) parsed all 7 modes",
             case #modes rankSpec of
               SOME [T.ModeIndex, T.ModeOut, T.ModeMax, T.ModeSum,
                     T.ModePo {module = NONE, name = "lt", arity = 2},
                     T.ModeFirst, T.ModeLast] => true
             | _ => false);
      check ("sp wrapper encodes modes([index, out, min])",
             List.length spWrap = 1
             andalso containsSub (showCanon (List.hd spWrap),
               "modes('.'(index,'.'(out,'.'(min,[]))))"));
      check ("0-arity loop/0 wrapped cleanly",
             List.length loopWrap = 1 andalso List.length loopWorker = 1
             andalso containsSub (showCanon (List.hd loopWrap), "'$tabled_worker$loop'"));
      check ("untabled/1 preserved unchanged", List.length untabled = 1);
      assertItemsRoundTrip ("table-expand-roundtrip", P.swiState, items)
    end

  fun testTableErrors () =
    let
      fun exp src = fn () => T.expandItems (parseSwiFile src)
      fun isSubsumptiveErr (T.TableError {kind, message, ...}) =
            kind = "not_supported" andalso containsSub (message, "D14")
        | isSubsumptiveErr _ = false
    in
      Expect.raises ("as subsumptive cleanly rejected per D14", isSubsumptiveErr,
                     exp ":- table p/2 as subsumptive.");
      Expect.raises ("as (subsumptive, incremental) rejected", isSubsumptiveErr,
                     exp ":- table p/2 as (subsumptive, incremental).");
      Expect.raises ("wrong arity lattice(or/2) rejected", isTableErrKind "domain_error",
                     exp ":- table p(+, lattice(or/2)).");
      Expect.raises ("wrong arity po(lt/3) rejected", isTableErrKind "domain_error",
                     exp ":- table p(+, po(lt/3)).");
      Expect.raises ("invalid mode atom rejected", isTableErrKind "domain_error",
                     exp ":- table p(+, bogus).");
      Expect.raises ("conflicting table declarations rejected", isTableErrKind "permission_error",
                     exp ":- table p/2 as variant.\n:- table p/2 as incremental.")
    end

  (* ======================================================================== *)
  (* 6. End-to-End Integration: Modules + DCG + Tabling                       *)
  (* ======================================================================== *)

  fun testPipelineIntegration () =
    let
      val files = [
        ("lex.pl", String.concatWith "\n" [
          ":- module(lex, [tok//1]).",
          "tok(a) --> [a].",
          "tok(b) --> [b]."
        ])
      ]
      val mainSrc = String.concatWith "\n" [
        ":- module(gram, [expr//1]).",
        ":- use_module(lex).",
        ":- table expr/3.",
        "expr(pair(X, Y)) --> expr(X), tok(Y).",
        "expr(X) --> tok(X)."
      ]
      val resolved = M.resolveSource (quintusCfgWith files, "gram.pl", mainSrc)
      val gramMod = valOf (M.findModule (resolved, "gram"))
      val rawItems =
        List.mapPartial
          (fn M.DirTable (arg, sp) => SOME (A.Directive (A.Compound ("table", [arg], sp), sp))
            | _ => NONE)
          (#directives gramMod)
        @ List.map (fn (c, sp) => A.Clause (c, sp)) (#clauses gramMod)
      val dcgExpanded = D.expandItems rawItems
      (* Note: in gramMod, table directive is `expr/3` while clauses are `gram:expr/3`,
         so qualify table directive or test unqualified DCG+table pipeline too! *)
      val unqualItems = parseSwiFile (String.concatWith "\n" [
        ":- table expr/3.",
        "expr(pair(X, Y)) --> expr(X), [Y].",
        "expr(X) --> [X]."
      ])
      val unqualDcg = D.expandItems unqualItems
      val unqualTabled = T.expandItems unqualDcg

      (* Also test PlModule.resolveItems + PlModule.resolveFileSpec + module-qualified & DCG tabling *)
      val preItems = parseIsoFile (String.concatWith "\n" [
        ":- module(a). :- export([p/1]). :- end_module(a).",
        ":- body(a). p(1). :- end_body(a).",
        ":- import(a, [p/1]).",
        "q(X) :- p(X)."
      ])
      val preProg = M.resolveItems (M.strictIsoConfig, "pre.pl", preItems)
      val preUsr = valOf (M.findModule (preProg, "user"))
      val fsCfg = quintusCfgWith [("share/rprolog/ext/sub/util.pl", ":- module(util, []).")]
      val resolvedFs =
        M.resolveFileSpec (fsCfg, "app/main.pl", parseSwiTerm "library(sub/util).", S.noSpan)
      val qualTableRes = T.expandItems (parseSwiFile (String.concatWith "\n" [
        ":- table m:p/1, g//1.",
        "m:p(1).",
        "g(X, [X|R], R)."
      ]))
    in
      check ("gram resolved DCG clause qualifies tok->lex:tok",
             List.exists (fn A.Clause (c, _) => containsSub (showCanon c, ":(lex,tok(Y,_S2,_S1))")
                           | _ => false) dcgExpanded);
      check ("left-recursive DCG + table produces $tabled_worker$expr/3 and expr/3 wrapper",
             List.length (clausesFor ("expr", 3, #items unqualTabled)) = 1
             andalso List.length (clausesFor ("$tabled_worker$expr", 3, #items unqualTabled)) = 2);
      check ("resolveItems resolves ISO import a:p/1",
             List.exists (fn (c, _) => containsSub (showCanon c, ":(a,p(X))")) (#clauses preUsr));
      check ("resolveFileSpec finds nested library(sub/util)",
             case resolvedFs of SOME ("share/rprolog/ext/sub/util.pl", _) => true | _ => false);
      check ("table handles m:p/1 and g//1 (arity 3)",
             List.exists (fn s => #module s = SOME "m" andalso #name s = "p" andalso #arity s = 1)
                         (#tabled qualTableRes)
             andalso List.exists (fn s => #name s = "g" andalso #arity s = 3) (#tabled qualTableRes)
             andalso List.exists (fn A.Clause (c, _) => containsSub (showCanon c, ":(m,'$tabled_worker$p'(1))")
                                   | _ => false) (#items qualTableRes));
      assertItemsRoundTrip ("pipeline-roundtrip", P.swiState, #items unqualTabled);
      assertItemsRoundTrip ("qual-table-roundtrip", P.swiState, #items qualTableRes)
    end

  (* ======================================================================== *)
  (* 6. B52 Scaling Regression: Large Quintus Module & Exports                *)
  (* ======================================================================== *)

  fun testLargeModuleResolution () =
    let
      val nExports = 200
      val nFacts = 2500
      fun buildExports (i, acc) =
        if i >= nExports then List.rev acc
        else buildExports (i + 1, ("ex_" ^ Int.toString i ^ "/1") :: acc)
      fun buildExportClauses (i, acc) =
        if i >= nExports then List.rev acc
        else buildExportClauses (i + 1, ("ex_" ^ Int.toString i ^ "(X) :- row(X).") :: acc)
      fun buildFacts (i, acc) =
        if i >= nFacts then List.rev acc
        else buildFacts (i + 1, ("row(" ^ Int.toString i ^ ").") :: acc)
      val expStr = String.concatWith ", " (buildExports (0, []))
      val bigModSrc =
        String.concatWith "\n" (
          (":- module(bigmod, [" ^ expStr ^ "]).")
          :: buildExportClauses (0, [])
          @ buildFacts (0, [])
        )
      val cfg = quintusCfgWith []
      val progFromSrc = M.resolveSource (cfg, "bigmod.pl", bigModSrc)
      val bigFromSrc = valOf (M.findModule (progFromSrc, "bigmod"))
      val preItems = parseSwiFile bigModSrc
      val progFromItems = M.resolveItems (cfg, "bigmod.pl", preItems)
      val bigFromItems = valOf (M.findModule (progFromItems, "bigmod"))
      val expectedClauses = nExports + nFacts
      val firstClauseOk =
        case #clauses bigFromSrc of
          (c, _) :: _ => containsSub (showCanon c, "ex_0(")
        | [] => false
      val lastClauseOk =
        case List.rev (#clauses bigFromSrc) of
          (c, _) :: _ => containsSub (showCanon c, "row(" ^ Int.toString (nFacts - 1) ^ ")")
        | [] => false
    in
      check ("B52 large module resolveSource clause count",
             List.length (#clauses bigFromSrc) = expectedClauses);
      check ("B52 large module resolveSource export count",
             List.length (#exports bigFromSrc) = nExports);
      check ("B52 large module resolveItems matches clause count",
             List.length (#clauses bigFromItems) = expectedClauses);
      check ("B52 large module resolveSource preserves first & last clause order",
             firstClauseOk andalso lastClauseOk)
    end

  val tests =
    Test.describe "prolog/modules_expand" [
      Test.it "iso-modules-basic-and-reexport" testIsoModulesBasicAndReexport,
      Test.it "iso-modules-mutual-and-diamond" testIsoMutualAndDiamond,
      Test.it "iso-modules-encapsulation-and-errors" testIsoEncapsulationAndErrors,
      Test.it "iso-rejects-quintus-directives" testIsoRejectsQuintusDirectives,
      Test.it "iso-operator-scoping-and-meta-predicates" testIsoOperatorScopingAndMetaPredicates,
      Test.it "include-and-ensure-loaded" testIncludeAndEnsureLoaded,
      Test.it "quintus-modules-full" testQuintusModules,
      Test.it "dcg-ts13211-3-constructs-and-tco" testDcgConstructsAndTco,
      Test.it "dcg-iso-errors" testDcgErrors,
      Test.it "chr-omega-r-leq" testChrLeqSolver,
      Test.it "chr-gcd-primes-passive-3head" testChrGcdPrimesPassiveAnd3Head,
      Test.it "chr-errors" testChrErrors,
      Test.it "table-expand-and-incr-dynamic" testTableExpandAndIncrDynamic,
      Test.it "table-expand-errors-and-d14" testTableErrors,
      Test.it "pipeline-integration" testPipelineIntegration,
      Test.it "b52-large-module-resolution" testLargeModuleResolution
    ]
end

structure PlModulesExpandMain =
  Main (struct val name = "prolog/modules_expand" val tests = PlModulesExpandTest.tests end)
val () = PlModulesExpandMain.main ()
