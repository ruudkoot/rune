(* libraries: test/unit collections unicode rational math/float random *)
(* Unit and differential macro torture tests for Milestone M5:
   ScmScopes, ScmSyntaxObj, ScmExpand, and ScmExpandLint
   (docs/plans/language/scheme.md). *)
structure ScmExpandTest =
struct
  structure S = ScmSource
  structure D = ScmDialect
  structure Da = ScmDatum
  structure R = ScmReader
  structure P = ScmPrint
  structure Sc = ScmScopes
  structure Stx = ScmSyntaxObj
  structure C = ScmCore
  structure L = ScmLetrec
  structure A = ScmAssignConv
  structure CL = ScmCoreLint
  structure I = ScmInterp
  structure Ex = ScmExpand
  structure EL = ScmExpandLint

  val check = Expect.that
  fun z n = IntInf.fromInt n

  val r7 = D.configFor D.R7rsSmall
  val r6 = D.configFor D.R6rs
  val r6Imp : D.config = {std = D.R6rs, phasing = D.Implicit, exts = D.emptyExts}
  val r5 = D.configFor D.R5rs
  val r4 = D.configFor D.R4rs
  val r4Mac : D.config = {std = D.R4rs, phasing = D.Explicit, exts = {srfi = [], r4rsMacros = true}}
  val ieee = D.configFor D.Ieee1178

  fun isExpandErr (Ex.ExpandError _) = true
    | isExpandErr _ = false

  fun isSyntaxErr (Stx.SyntaxError _) = true
    | isSyntaxErr _ = false

  fun evalEnv (env : Ex.env, cfg : D.config, src : string) : I.value =
    let
      val spList = R.readSpanned (cfg, "<test>", src)
      val stxs = List.map Stx.fromSpanned spList
      val res = Ex.expand (env, stxs)
        handle Ex.ExpandError (sp, msg) =>
          Expect.fail (Ex.formatError (sp, msg) ^ " in:\n" ^ src)
      val () = EL.checkExpandResult (EL.defaultOptions, res)
        handle EL.LintError msg => Expect.fail ("LintError: " ^ msg ^ " in:\n" ^ src)
      val fixed = L.fixProgram (#program res)
      val conv = A.convertProgram fixed
      val () = CL.checkPhase CL.PostLower conv
    in
      case I.runProgram (conv, I.defaultConfig) of
        I.Done v => v
      | I.Uncaught ex => Expect.fail ("uncaught Scheme exception: " ^ I.valueToString ex ^ " in:\n" ^ src)
      | I.StepLimit => Expect.fail ("unexpected StepLimit in:\n" ^ src)
    end

  fun evalSrc (cfg : D.config, src : string) : I.value =
    evalEnv (Ex.initialEnv cfg, cfg, src)

  fun expectInt (label : string, cfg : D.config, src : string, want : int) : unit =
    case evalSrc (cfg, src) of
      I.VInt k => check (label ^ " = " ^ Int.toString want, k = z want)
    | other => Expect.fail (label ^ ": expected int " ^ Int.toString want ^ ", got " ^ I.valueToString other)

  fun expectBool (label : string, cfg : D.config, src : string, want : bool) : unit =
    case evalSrc (cfg, src) of
      I.VBool b => check (label, b = want)
    | other => Expect.fail (label ^ ": expected bool, got " ^ I.valueToString other)

  fun expectStr (label : string, cfg : D.config, src : string, want : string) : unit =
    let
      val v = evalSrc (cfg, src)
      val got = I.valueToString v
    in
      Expect.eq (fn s => s) (label, want, fn () => got)
    end

  fun expectExpandErr (label : string, env : Ex.env, cfg : D.config, src : string) : unit =
    let
      val spList = R.readSpanned (cfg, "<test>", src)
      val stxs = List.map Stx.fromSpanned spList
    in
      Expect.raises (label, isExpandErr, fn () => Ex.expand (env, stxs))
    end

  fun expectExpandErrCfg (label : string, cfg : D.config, src : string) : unit =
    expectExpandErr (label, Ex.initialEnv cfg, cfg, src)

  (* ---- 1. ScmScopes and ScmSyntaxObj ---- *)

  fun testScopesAndSyntaxObj () =
    let
      val g = Sc.newGen 1
      val s1 = Sc.fresh g
      val s2 = Sc.fresh g
      val s3 = Sc.fresh g
      val () = check ("fresh monotonic", s1 = 1 andalso s2 = 2 andalso s3 = 3)
      val () = check ("peekNext", Sc.peekNext g = 4)

      val a = Sc.fromList [s3, s1, s3, s2]
      val () = check ("canonical sorted dedup", Sc.toList a = [1, 2, 3])
      val () = check ("size", Sc.size a = 3)
      val () = check ("member", Sc.member (a, 2) andalso not (Sc.member (a, 99)))
      val b = Sc.flip (Sc.add (Sc.empty, s1), s2)
      val () = check ("add + flip", Sc.toList b = [1, 2])
      val () = check ("flip removes", Sc.toList (Sc.flip (b, s1)) = [2])
      val () = check ("isSubset", Sc.isSubset (b, a) andalso not (Sc.isSubset (a, b)))
      val () = check ("union", Sc.toList (Sc.union (Sc.singleton 1, Sc.singleton 3)) = [1, 3])
      val () = check ("symDiff", Sc.toList (Sc.symDiff (a, b)) = [3])
      val () = check ("subtract", Sc.toList (Sc.subtract (a, b)) = [3])
      val () = check ("shift", Sc.toList (Sc.shift (b, 10)) = [11, 12])
      val () = check ("maxScope", Sc.maxScope a = SOME 3 andalso Sc.maxScope Sc.empty = NONE)
      val () = check ("compare", Sc.compare (b, a) = LESS andalso Sc.compare (a, a) = EQUAL)
      val () = check ("hash deterministic", Sc.hash a = Sc.hash (Sc.fromVector (Vector.fromList [1, 2, 3])))

      val encA = Sc.encode a
      val () = check ("encode/decode round-trip",
        case Sc.decode encA of SOME a' => Sc.equal (a, a') | NONE => false)
      val () = check ("encode/decode empty",
        case Sc.decode (Sc.encode Sc.empty) of SOME e => Sc.equal (e, Sc.empty) | NONE => false)
      val () = check ("decode malformed",
        not (Option.isSome (Sc.decode "1,,2")) andalso not (Option.isSome (Sc.decode "abc")))

      (* SyntaxObj: lazy flip/add non-commutativity, datum->syntax cyclic preservation *)
      val sp = S.makeSpan (S.makePos {file = "f.scm", line = 3, col = 5, offset = 10},
                           S.makePos {file = "f.scm", line = 3, col = 8, offset = 13})
      val id0 = Stx.makeIdent ("x", Sc.empty, sp)
      val () = check ("isIdentifier", Stx.isIdentifier id0)
      val () = check ("identName", Stx.identName id0 = SOME "x")
      val () = check ("syntaxSourceSpan", Stx.syntaxSourceSpan id0 = sp)

      val idAF = Stx.flipScope (Stx.addScope (id0, s1), s1)
      val idFA = Stx.addScope (Stx.flipScope (id0, s1), s1)
      val () = check ("add then flip = empty", Sc.equal (Option.valOf (Stx.identScopes idAF), Sc.empty))
      val () = check ("flip then add = {s1}", Sc.equal (Option.valOf (Stx.identScopes idFA), Sc.singleton s1))

      (* Lazy pair propagation preserving op order *)
      val pair0 = Stx.makeList ([id0, Stx.fromDatum (Da.DNum (Da.LitReal (Da.LitExact (Da.ExInt (z 7)))))], sp)
      val pair1 = Stx.flipScope (Stx.addScope (pair0, s1), s1)
      val () =
        case Stx.syntaxList pair1 of
          SOME [elem0, _] =>
            check ("lazy pair add+flip cancels", Sc.equal (Option.valOf (Stx.identScopes elem0), Sc.empty))
        | _ => Expect.fail "expected 2-element syntax list"

      val pair2 = Stx.addScope (Stx.flipScope (pair0, s1), s1)
      val () =
        case Stx.syntaxList pair2 of
          SOME [elem0, _] =>
            check ("lazy pair flip+add keeps s1", Sc.equal (Option.valOf (Stx.identScopes elem0), Sc.singleton s1))
        | _ => Expect.fail "expected 2-element syntax list"

      val idA = Stx.addScope (id0, s1)
      val idB = Stx.addScope (id0, s1)
      val idC = Stx.addScope (id0, s2)
      val () = check ("bound-identifier=? equal", Stx.boundIdentifierEq (idA, idB))
      val () = check ("bound-identifier=? unequal", not (Stx.boundIdentifierEq (idA, idC)))

      (* Cyclic datum->syntax / syntax->datum round-trip *)
      val cycDatum = Da.DLabelDef (0, Da.DPair (Da.DSym "loop", Da.DLabelRef 0))
      val cycStx = Stx.datumToSyntax (idA, cycDatum)
      val cycBack = Stx.syntaxToDatum cycStx
      val () = check ("cyclic datum->syntax preserves structure", Da.equal (cycDatum, cycBack))
      val () =
        case cycStx of
          _ =>
            let val cycFlipped = Stx.useSiteScope (cycStx, s2) in
              check ("cyclic syntax->datum strips scopes cleanly",
                Da.equal (Stx.syntaxToDatum cycFlipped, cycDatum))
            end
      val () = Expect.raises ("datum->syntax rejects non-id", isSyntaxErr,
        fn () => Stx.datumToSyntax (pair0, Da.DSym "a"))
    in
      ()
    end

  (* ---- 2. Hygiene, Ambiguous Scopes, and Internal Definition Use-Site Scopes ---- *)

  fun testHygieneAndUseSites () =
    let
      (* Swap! capture avoidance *)
      val () = expectStr ("swap! hygiene", r7,
        "(let ((a 1) (b 2) (tmp 99))\n\
        \  (define-syntax swap!\n\
        \    (syntax-rules ()\n\
        \      ((_ x y)\n\
        \       (let ((tmp x))\n\
        \         (set! x y)\n\
        \         (set! y tmp)))))\n\
        \  (swap! a b)\n\
        \  (list a b tmp))",
        "(2 1 99)")

      (* Macro `or` capturing neither call-site `temp` nor `if` *)
      val () = expectInt ("or hygiene with shadowed temp and if", r7,
        "(define-syntax my-or\n\
        \  (syntax-rules ()\n\
        \    ((_) #f)\n\
        \    ((_ e) e)\n\
        \    ((_ e1 e2 ...)\n\
        \     (let ((temp e1))\n\
        \       (if temp temp (my-or e2 ...))))))\n\
        \(let ((temp 123) (if (lambda (a b c) 999)))\n\
        \  (my-or #f temp))",
        123)

      (* Shadowing `else` and `=>` in `cond` *)
      val () = expectInt ("cond else shadowed", r7,
        "(let ((else #f)) (cond (else 1) (#t 2)))", 2)
      val () = expectInt ("cond => shadowed", r7,
        "(let ((=> (lambda (x) 77))) (cond (10 => 88)))", 88)

      (* Internal definition splicing & Flatt 2016 sec. 4 use-site scopes *)
      val () = expectInt ("def-var binds user ident in body", r6,
        "(let ()\n\
        \  (define-syntax def-var\n\
        \    (syntax-rules () ((_ name val) (define name val))))\n\
        \  (def-var x 42)\n\
        \  x)", 42)

      (* Nested `let ()` does NOT strip outer use-site scope -> keeps outer `x`! *)
      val () = expectStr ("use-site scope protects inner let ()", r6,
        "(let ((x 'outer))\n\
        \  (let ()\n\
        \    (define-syntax m\n\
        \      (syntax-rules () ((_ y) (let () (define y 'inner) x))))\n\
        \    (m x)))",
        "outer")

      (* Macro-introduced `(define x 'inner)` does NOT capture user `x` *)
      val () = expectStr ("macro-introduced define does not capture", r6,
        "(let ((x 'outer))\n\
        \  (let ()\n\
        \    (define-syntax m\n\
        \      (syntax-rules () ((_) (define x 'inner))))\n\
        \    (m)\n\
        \    x))",
        "outer")

      (* `lambda` does NOT strip use-site scope -> keeps outer `x`! *)
      val () = expectStr ("use-site scope protects lambda formal", r6,
        "(let ((x 'outer))\n\
        \  (let ()\n\
        \    (define-syntax m\n\
        \      (syntax-rules () ((_ y) ((lambda (y) x) 'inner))))\n\
        \    (m x)))",
        "outer")

      (* `let-syntax` splicing internal definitions into enclosing body without leaking macro keyword *)
      val () = expectInt ("let-syntax splices define into body", r6,
        "(let ()\n\
        \  (let-syntax ((m (syntax-rules () ((_) 42))))\n\
        \    (define x (m)))\n\
        \  x)", 42)
      val () = expectExpandErrCfg ("let-syntax keyword does not leak out", r6,
        "(let ()\n\
        \  (let-syntax ((m (syntax-rules () ((_) 42))))\n\
        \    (define x (m)))\n\
        \  (m))")

      (* `letrec-syntax` mutual recursion in macro expansion *)
      val () = expectInt ("letrec-syntax mutual macro recursion", r6,
        "(letrec-syntax\n\
        \  ((even-m (syntax-rules () ((_ ()) #t) ((_ (x . xs)) (odd-m xs))))\n\
        \   (odd-m  (syntax-rules () ((_ ()) #f) ((_ (x . xs)) (even-m xs)))))\n\
        \  (if (even-m (a b c d)) 10 20))",
        10)

      (* Ambiguous binding error (Flatt 2016 sec. 3.2): two incomparable maximal subsets `{1,2}` and `{1,3}` on `{1,2,3}` *)
      val () =
        let
          val env0 = Ex.initialEnv r6
          val libA : C.lib_ref = {libPath = ["test", "a"], name = "dup"}
          val libB : C.lib_ref = {libPath = ["test", "b"], name = "dup"}
          val sc12 = Sc.fromList [1, 2]
          val sc13 = Sc.fromList [1, 3]
          val env1 = Ex.bindGlobal (env0, "dup", 0, sc12, libA, 0)
          val env2 = Ex.bindGlobal (env1, "dup", 0, sc13, libB, 1)
          val ambId = Stx.makeIdent ("dup", Sc.fromList [1, 2, 3], S.noSpan)
        in
          Expect.raises ("ambiguous maximal subset rejected", isExpandErr,
            fn () => Ex.expandOne (env2, ambId))
        end
    in
      ()
    end

  (* ---- 3. Dialect Gating & R5RS / R7RS syntax-rules ---- *)

  fun testDialectsAndSyntaxRules () =
    let
      (* IEEE 1178-1990 is strictly macro-free *)
      val () = expectExpandErrCfg ("ieee rejects define-syntax", ieee,
        "(define-syntax m (syntax-rules () ((_ x) x))) (m 1)")

      (* R4RS is macro-free by default, enabled with --ext=r4rs-macros *)
      val () = expectExpandErrCfg ("r4rs default rejects define-syntax", r4,
        "(define-syntax m (syntax-rules () ((_ x) x))) (m 1)")
      val () = expectInt ("r4rs --ext=r4rs-macros enables syntax-rules", r4Mac,
        "(define-syntax m (syntax-rules () ((_ x) (+ x 1)))) (m 41)", 42)

      (* R5RS rejects custom ellipsis, allows standard ellipsis *)
      val () = expectInt ("r5rs syntax-rules", r5,
        "(define-syntax my-list (syntax-rules () ((_ x ...) (list x ...)))) (length (my-list 1 2 3))", 3)
      val () = expectExpandErrCfg ("r5rs rejects custom ellipsis", r5,
        "(define-syntax m (syntax-rules ::: () ((_ x :::) (list x :::)))) (m 1 2)")

      (* R7RS custom ellipsis + `_` wildcard vs literal + `syntax-error` + trailing ellipsis + vector *)
      val () = expectStr ("r7rs custom ellipsis :::", r7,
        "(define-syntax my-gen\n\
        \  (syntax-rules ::: ()\n\
        \    ((_ (x ...) :::)\n\
        \     (list (list x ...) :::))))\n\
        \(my-gen (1 2) (3 4))",
        "((1 2) (3 4))")

      (* R7RS `_` as literal when listed in literals *)
      val () = expectInt ("r7rs _ in literals acts as literal", r7,
        "(define-syntax check-under\n\
        \  (syntax-rules (_)\n\
        \    ((_ _) 10)\n\
        \    ((_ x) 20)))\n\
        \(+ (check-under _) (check-under foo))",
        30)

      (* R7RS trailing patterns after ellipsis & dotted tail & vector patterns *)
      val () = expectStr ("r7rs trailing pattern after ellipsis and vector", r7,
        "(define-syntax split-mid\n\
        \  (syntax-rules ()\n\
        \    ((_ #(a b ... c) . rest)\n\
        \     (list a (list b ...) c 'rest))))\n\
        \(split-mid #(1 2 3 4 5) x y)",
        "(1 (2 3 4) 5 (x y))")

      (* R7RS `syntax-error` *)
      val () = expectExpandErrCfg ("r7rs syntax-error triggers ExpandError", r7,
        "(define-syntax only-one\n\
        \  (syntax-rules ()\n\
        \    ((_ x) x)\n\
        \    ((_ x y ...) (syntax-error \"too many arguments\" x y ...))))\n\
        \(only-one 1 2 3)")

      (* Macro-generating macro in syntax-rules with (... ...) escape *)
      val () = expectStr ("macro-generating macro with (... ...)", r7,
        "(define-syntax make-list-mac\n\
        \  (syntax-rules ()\n\
        \    ((_ name tag)\n\
        \     (define-syntax name\n\
        \       (syntax-rules ()\n\
        \         ((_ x (... ...))\n\
        \          (list 'tag x (... ...))))))))\n\
        \(make-list-mac tagged pair)\n\
        \(tagged 10 20 30)",
        "(pair 10 20 30)")
    in
      ()
    end

  (* ---- 4. Full R6RS syntax-case, quasisyntax, identifier-syntax, cyclic datum->syntax ---- *)

  fun testR6rsSyntaxCase () =
    let
      (* syntax-case with fender, nested ellipses, consecutive ... ... flattening *)
      val () = expectStr ("syntax-case fender and nested/flat ellipses", r6,
        "(define-syntax sc-test\n\
        \  (lambda (stx)\n\
        \    (syntax-case stx ()\n\
        \      ((_ ((x ...) ...))\n\
        \       (for-all (lambda (xs) (> (length xs) 0)) (syntax->datum #'((x ...) ...)))\n\
        \       #'(list x ... ...))\n\
        \      ((_ other)\n\
        \       #'(quote fallback)))))\n\
        \(list (sc-test ((1 2) (3 4))) (sc-test (() (1))))",
        "((1 2 3 4) fallback)")

      (* quasisyntax, unsyntax, unsyntax-splicing, nested quasisyntax *)
      val () = expectStr ("quasisyntax + unsyntax + unsyntax-splicing", r6,
        "(define-syntax qs-mac\n\
        \  (lambda (stx)\n\
        \    (syntax-case stx ()\n\
        \      ((_ fn (a ...))\n\
        \       (let ((extra (list #'100 #'200)))\n\
        \         #`(list #,(datum->syntax #'fn 'car) (list #,@extra a ...)))))))\n\
        \(let ((p (qs-mac here (300 400))))\n\
        \  (list ((car p) '(7 8)) (car (cdr p))))",
        "(7 (100 200 300 400))")

      (* identifier-syntax 1-clause and 2-clause variable transformer *)
      val () = expectStr ("identifier-syntax 1-clause and 2-clause", r6,
        "(define count 10)\n\
        \(define-syntax count-box\n\
        \  (identifier-syntax\n\
        \    (id count)\n\
        \    ((set! id val) (set! count val))))\n\
        \(define (add1 x) (+ x 1))\n\
        \(define-syntax inc (identifier-syntax add1))\n\
        \(define a count-box)\n\
        \(set! count-box (inc a))\n\
        \(list a count-box count (inc 41))",
        "(10 11 11 42)")

      (* 1-clause identifier-syntax rejects set! *)
      val () = expectExpandErrCfg ("1-clause identifier-syntax rejects set!", r6,
        "(define x 1)\n\
        \(define-syntax ro (identifier-syntax x))\n\
        \(set! ro 2)")

      (* make-variable-transformer custom handling *)
      val () = expectStr ("make-variable-transformer custom", r6,
        "(define backing 5)\n\
        \(define-syntax vt\n\
        \  (make-variable-transformer\n\
        \    (lambda (stx)\n\
        \      (syntax-case stx (set!)\n\
        \        ((set! _ v) #'(set! backing (* v 10)))\n\
        \        ((_ arg) #'(+ backing arg))\n\
        \        (_ #'backing)))))\n\
        \(define r1 vt)\n\
        \(set! vt 3)\n\
        \(list r1 vt (vt 7))",
        "(5 30 37)")

      (* datum->syntax unhygienic `aif` + `bound-identifier=?` + `free-identifier=?` + `generate-temporaries` *)
      val () = expectStr ("aif + bound/free-identifier=? + generate-temporaries", r6,
        "(define-syntax aif\n\
        \  (lambda (stx)\n\
        \    (syntax-case stx ()\n\
        \      ((k test then else)\n\
        \       (with-syntax ((it (datum->syntax #'k 'it)))\n\
        \         #'(let ((it test))\n\
        \             (if it then else)))))))\n\
        \(define-syntax my-let\n\
        \  (lambda (stx)\n\
        \    (syntax-case stx ()\n\
        \      ((_ ((v e) ...) body ...)\n\
        \       (with-syntax (((t ...) (generate-temporaries #'(v ...))))\n\
        \         #'(let ((t e) ...)\n\
        \             (let ((v t) ...)\n\
        \               body ...)))))))\n\
        \(define-syntax id-checks\n\
        \  (lambda (stx)\n\
        \    (syntax-case stx ()\n\
        \      ((_ a b)\n\
        \       #`(quote (#,(identifier? #'a)\n\
        \                 #,(bound-identifier=? #'a #'b)\n\
        \                 #,(free-identifier=? #'a #'b)))))))\n\
        \(let ((x 1))\n\
        \  (let ((y x))\n\
        \    (list\n\
        \      (aif (+ 20 22) (* it 2) 0)\n\
        \      (my-let ((x 10) (y (+ x 5))) (+ x y))\n\
        \      (id-checks x x)\n\
        \      (id-checks x y))))",
        "(84 16 (#t #t #t) (#t #f #f))")

      (* Cyclic datum inside quote and syntax->datum / datum->syntax *)
      val () = expectBool ("cyclic literal datum #0=(a . #0#)", r7,
        "(let ((c '#0=(a . #0#))) (and (eq? (car c) 'a) (eq? (cdr c) c)))", true)
      val () = expectBool ("cyclic datum inside transformer datum->syntax", r6,
        "(define-syntax cyc-mac\n\
        \  (lambda (stx)\n\
        \    (syntax-case stx ()\n\
        \      ((_)\n\
        \       (let ((p (list 'hello)))\n\
        \         (set-cdr! p p)\n\
        \         #`(quote #,(datum->syntax #'here p)))))))\n\
        \(let ((c (cyc-mac))) (and (eq? (car c) 'hello) (eq? (cdr c) c)))",
        true)

      (* syntax-violation and incompatible ellipsis count errors *)
      val () = expectExpandErrCfg ("syntax-violation aborts expansion", r6,
        "(define-syntax bad (lambda (stx) (syntax-violation 'bad \"custom failure\" stx))) (bad)")
      val () = expectExpandErrCfg ("incompatible ellipsis match counts", r6,
        "(define-syntax zip-m (syntax-rules () ((_ (a ...) (b ...)) '((a b) ...)))) (zip-m (1 2) (3))")
      val () = expectExpandErrCfg ("too few ellipses in template", r6,
        "(define-syntax m (syntax-rules () ((_ x ...) x))) (m 1 2)")
      val () = expectExpandErrCfg ("too many ellipses in template", r6,
        "(define-syntax m (syntax-rules () ((_ x) (x ...)))) (m 1)")

      (* expand1 single-step and expandToSyntax + ScmExpandLint *)
      val env = Ex.initialEnv r6
      val spList = R.readSpanned (r6, "<test>", "(define-syntax inc (syntax-rules () ((_ x) (+ x 1)))) (inc (inc 5))")
      val stxs = List.map Stx.fromSpanned spList
      val res = Ex.expand (env, stxs)
        handle Ex.ExpandError (sp, msg) =>
          Expect.fail (Ex.formatError (sp, msg))
      val env' = #env res
      val callStx = List.nth (stxs, 1)
      val (step1, did1) = Ex.expand1 (env', callStx)
      val () = check ("expand1 expands outermost macro once", did1 andalso Stx.formatStx step1 = "(+ (inc 5) 1)")
      val (step2, did2) = Ex.expand1 (env', step1)
      val () = check ("expand1 stops on core/prim call", not did2 andalso Stx.formatStx step2 = "(+ (inc 5) 1)")
      val fullSyn = Ex.expandToSyntax (env', callStx)
      val () = check ("expandToSyntax expands completely", Stx.formatStx fullSyn = "(+ (+ 5 1) 1)")
      val () = EL.checkExpandedSyntax (env', fullSyn)
        handle EL.LintError msg => Expect.fail ("LintError on expanded syntax: " ^ msg)
    in
      ()
    end

  (* ---- 5. Explicit vs. Implicit Phasing, Negative Phases (meta -1), and call/cc Barrier ---- *)

  fun testPhasingAndCallCC () =
    let
      (* Explicit phasing: (rnrs base) alone binds `lambda` at phase 0 only, NOT phase 1 *)
      val baseExp = Ex.r6rsBaseOnlyEnv D.Explicit
      val () =
        case evalEnv (baseExp, r6, "(define-syntax m (syntax-rules () ((_ x) (+ x 1)))) (m 41)") of
          I.VInt k => check ("explicit base-only allows syntax-rules at phase 1 = 42", k = z 42)
        | other => Expect.fail ("explicit base-only syntax-rules failed: " ^ I.valueToString other)
      val () = expectExpandErr ("explicit base-only rejects phase-0 lambda at phase 1", baseExp, r6,
        "(define-syntax m (lambda (stx) 42)) (m)")

      (* Importing `(for (rnrs base) expand)` + `(for (rnrs syntax-case) expand)` (phase shift +1) enables it *)
      val withExpand =
        Ex.importBindings (
          Ex.importBindings (baseExp, Ex.r6rsCoreExports (), 1),
          Ex.r6rsSyntaxCaseExports (), 1)
      val () =
        case evalEnv (withExpand, r6,
          "(define-syntax m (lambda (stx) (syntax-case stx () ((_ x) #'x)))) (m 42)") of
          I.VInt k => check ("explicit with (for ... expand) succeeds = 42", k = z 42)
        | other => Expect.fail ("explicit with expand failed: " ^ I.valueToString other)

      (* Implicit phasing: phase-0 `(rnrs syntax-case)` imports are visible at phase 1,
         but local `let` bindings STILL cannot cross phases *)
      val baseImp = Ex.importBindings (Ex.r6rsBaseOnlyEnv D.Implicit, Ex.r6rsSyntaxCaseExports (), 0)
      val () =
        case evalEnv (baseImp, r6Imp,
          "(define-syntax m (lambda (stx) (syntax-case stx () ((_ x) #'x)))) (m 42)") of
          I.VInt k => check ("implicit phase-0 import usable at phase 1 = 42", k = z 42)
        | other => Expect.fail ("implicit base-only failed: " ^ I.valueToString other)
      val () = expectExpandErr ("implicit phasing still rejects local let across phase", baseImp, r6Imp,
        "(let ((x 1)) (define-syntax m (lambda (s) x)) (m))")

      (* Negative phase `(meta -1)`:
         Library H exports `helper-fn` at phase 0.
         Library M imports H at `(meta -1)` (shift -1 -> phase -1) and defines macro `emit-call`
         which outputs `#'(helper-fn 21)` at phase -1 (inside `#'#'(helper-fn 21)`).
         Program P imports M `(for M expand)` (shift +1 -> `emit-call` at phase 1, `helper-fn` at phase 0!)
         and uses `emit-call` inside a phase-0 macro `use-emit`. *)
      val libH : C.lib_ref = {libPath = ["test", "h"], name = "double"}
      val envH = Ex.bindGlobal (Ex.initialEnv r6, "double", 0, Sc.empty, libH, 0)
      val expH = Ex.exportBindings (envH, ["double"])
      val envM0 = Ex.importBindings (Ex.initialEnv r6, expH, ~1)
      val resM = Ex.expand (envM0, List.map Stx.fromSpanned
        (R.readSpanned (r6, "<M>", "(define-syntax emit-call (lambda (stx) #'#'(double 21)))")))
      val expM = Ex.exportBindings (#env resM, ["emit-call", "double"])
      val shiftedM = Ex.shiftExports (expM, 100)
      val envP = Ex.importBindings (Ex.initialEnv r6, shiftedM, 1)
      val resP = Ex.expand (envP, List.map Stx.fromSpanned
        (R.readSpanned (r6, "<P>",
          "(define-syntax use-emit (lambda (stx) (emit-call)))\n\
          \(use-emit)")))
      val () = EL.checkExpandResult (EL.defaultOptions, resP)
      val () =
        case #init (#program resP) of
          C.App (C.Global (lib, 0), [C.Lit (C.CInt k)], _) =>
            check ("negative phase (meta -1) resolved (double 21)", C.libRefEq (lib, libH) andalso k = z 21)
        | other => Expect.fail ("expected App(Global double, 21), got " ^ ScmCoreText.showExp other)

      (* call/cc within a single transformer invocation is allowed *)
      val () = expectInt ("call/cc within single transformer call allowed", r6,
        "(define-syntax cc-ok\n\
        \  (lambda (stx)\n\
        \    (let ((v (call/cc (lambda (k) (k 40)))))\n\
        \      (datum->syntax #'here (+ v 2)))))\n\
        \(cc-ok)",
        42)

      (* call/cc escaping across expansion boundary MUST be rejected (R6RS sec. 12.3) *)
      val () = expectExpandErrCfg ("call/cc across transformer calls rejected", r6,
        "(define-syntax cc-leak\n\
        \  (let ((saved #f))\n\
        \    (lambda (stx)\n\
        \      (if saved\n\
        \          (saved #'99)\n\
        \          (call/cc (lambda (k) (set! saved k) #'1))))))\n\
        \(list (cc-leak) (cc-leak))")

      (* call/cc captured during transformer RHS init and invoked during macro call MUST be rejected *)
      val () = expectExpandErrCfg ("call/cc from RHS init into call rejected", r6,
        "(define-syntax cc-init\n\
        \  (let ((k (call/cc (lambda (c) (lambda (stx) (c (lambda (s) #'99)))))))\n\
        \    k))\n\
        \(cc-init)")
    in
      ()
    end

  (* ---- 6. Differential Macro Torture Tests vs. /usr/bin/plt-r6rs and /usr/bin/chezscheme ---- *)

  fun hasExe (exe : string) : bool =
    OS.Process.isSuccess (OS.Process.system ("command -v " ^ exe ^ " >/dev/null 2>&1"))

  fun trim (s : string) : string =
    let
      val n = String.size s
      fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
      fun left i = if i < n andalso isWs (String.sub (s, i)) then left (i + 1) else i
      fun right j = if j > 0 andalso isWs (String.sub (s, j - 1)) then right (j - 1) else j
      val i = left 0
      val j = right n
    in
      if j <= i then "" else String.substring (s, i, j - i)
    end

  fun runExtScheme (cmdPrefix : string, src : string) : bool * string =
    let
      val p = OS.FileSys.tmpName () ^ ".scm"
      val outP = OS.FileSys.tmpName () ^ ".out"
      val outs = TextIO.openOut p
      val () = TextIO.output (outs, src)
      val () = TextIO.closeOut outs
      val st = OS.Process.system ("timeout -k 2 20 " ^ cmdPrefix ^ " " ^ p ^ " >" ^ outP ^ " 2>&1")
      val ins = TextIO.openIn outP
      val txt = TextIO.inputAll ins
      val () = TextIO.closeIn ins
      val () = (OS.FileSys.remove p) handle OS.SysErr _ => ()
      val () = (OS.FileSys.remove outP) handle OS.SysErr _ => ()
    in
      (OS.Process.isSuccess st, trim txt)
    end

  fun testDifferentialOracles () =
    let
      val hasPlt = hasExe "plt-r6rs"
      val hasChez = hasExe "chezscheme"
      (* Normalize Racket's `{...}` R6RS list printing to `(...)` for comparison *)
      fun normOut s =
        String.translate (fn #"{" => "(" | #"}" => ")" | c => String.str c) s

      fun checkTorture (label : string, bodySrc : string) : unit =
        let
          val gotVal = evalSrc (r6, bodySrc)
          val gotStr = I.valueToString gotVal
          val r6Prog = "#!r6rs\n(import (rnrs) (for (rnrs syntax-case) expand))\n(display (let ()\n" ^ bodySrc ^ "\n))\n(newline)\n"
          val () =
            if hasPlt then
              let val (ok, out) = runExtScheme ("plt-r6rs", r6Prog) in
                check (label ^ " plt-r6rs exited 0 (" ^ out ^ ")", ok);
                Expect.eq (fn s => s) (label ^ " == plt-r6rs", normOut out, fn () => gotStr)
              end
            else ()
          val () =
            if hasChez then
              let val (ok, out) = runExtScheme ("chezscheme --program", r6Prog) in
                check (label ^ " chezscheme exited 0 (" ^ out ^ ")", ok);
                Expect.eq (fn s => s) (label ^ " == chezscheme", normOut out, fn () => gotStr)
              end
            else ()
        in
          ()
        end
    in
      checkTorture ("torture-hygiene-and-let",
        "(define x 100)\n\
        \(define-syntax m\n\
        \  (syntax-rules ()\n\
        \    ((_ v body) (let ((x 1)) (+ x (let ((v 2)) body))))))\n\
        \(m x (+ x 10))");

      checkTorture ("torture-use-site-and-splice",
        "(define x 'outer)\n\
        \(define-syntax mk-def\n\
        \  (syntax-rules ()\n\
        \    ((_ id val) (define id val))))\n\
        \(define-syntax inner-def\n\
        \  (syntax-rules ()\n\
        \    ((_ id val) (let () (define id val) x))))\n\
        \(let ()\n\
        \  (mk-def a 42)\n\
        \  (list a (inner-def x 'inner)))");

      checkTorture ("torture-let-syntax-splice",
        "(let ()\n\
        \  (define-syntax outer (syntax-rules () ((_) 7)))\n\
        \  (let-syntax ((inner (syntax-rules () ((_ z) (+ z (outer))))))\n\
        \    (define ans (inner 35)))\n\
        \  ans)");

      checkTorture ("torture-syntax-case-quasisyntax-splicing",
        "(define-syntax build-it\n\
        \  (lambda (stx)\n\
        \    (syntax-case stx (arrow)\n\
        \      ((_ arrow (a b) ...)\n\
        \       (let ((tags (list #'1 #'2)))\n\
        \         #`(list #,@tags (list a b) ...))))))\n\
        \(build-it arrow (10 20) (30 40))");

      checkTorture ("torture-identifier-and-var-transformer",
        "(define store 3)\n\
        \(define-syntax box-ref\n\
        \  (identifier-syntax\n\
        \    (id store)\n\
        \    ((set! id v) (set! store (+ v 1)))))\n\
        \(define-syntax make-inc\n\
        \  (make-variable-transformer\n\
        \    (lambda (stx)\n\
        \      (syntax-case stx (set!)\n\
        \        ((set! _ v) #'(set! store (* v 2)))\n\
        \        ((_ x) #'(+ store x))\n\
        \        (_ #'store)))))\n\
        \(define v0 box-ref)\n\
        \(define v1 #f)\n\
        \(set! box-ref 10)\n\
        \(set! v1 make-inc)\n\
        \(set! make-inc 20)\n\
        \(list v0 v1 (make-inc 5))");

      checkTorture ("torture-macro-generating-macro",
        "(define-syntax def-acc\n\
        \  (lambda (stx)\n\
        \    (syntax-case stx ()\n\
        \      ((_ name init)\n\
        \       #'(define-syntax name\n\
        \           (lambda (s2)\n\
        \             (syntax-case s2 ()\n\
        \               ((_ x (... ...))\n\
        \                #'(+ init x (... ...))))))))))\n\
        \(def-acc add-from-100 100)\n\
        \(add-from-100 1 2 3 4)");

      checkTorture ("torture-datum-to-syntax-aif",
        "(define-syntax aif\n\
        \  (lambda (stx)\n\
        \    (syntax-case stx ()\n\
        \      ((k test then else)\n\
        \       (with-syntax ((it (datum->syntax #'k 'it)))\n\
        \         #'(let ((it test))\n\
        \             (if it then else)))))))\n\
        \(aif (+ 10 11) (+ it it) 0)");

      checkTorture ("torture-bound-free-ident-and-gensym",
        "(define-syntax check-ids\n\
        \  (lambda (stx)\n\
        \    (syntax-case stx ()\n\
        \      ((_ a b)\n\
        \       (with-syntax (((t1 t2) (generate-temporaries #'(a b))))\n\
        \         #`(let ((t1 10) (t2 20))\n\
        \             (list (+ t1 t2)\n\
        \                   #,(bound-identifier=? #'a #'b)\n\
        \                   #,(free-identifier=? #'a #'b))))))))\n\
        \(let ((x 1))\n\
        \  (let ((y x))\n\
        \    (list (check-ids x x) (check-ids x y))))");

      (* Explicit phasing differential test: `plt-r6rs` MUST reject phase-0 `(rnrs syntax-case)` at phase 1,
         whereas `chezscheme` (implicit phasing) MUST accept it -- matching our `--phasing=explicit` vs `--phasing=implicit`! *)
      if hasPlt andalso hasChez then
        let
          val baseOnlyPhaseProg =
            "#!r6rs\n(import (rnrs base) (rnrs syntax-case) (rnrs io simple))\n\
            \(define-syntax m (lambda (s) (syntax-case s () ((_) #'42))))\n\
            \(display (m))\n(newline)\n"
          val (pltOk, _) = runExtScheme ("plt-r6rs", baseOnlyPhaseProg)
          val (chezOk, chezOut) = runExtScheme ("chezscheme --program", baseOnlyPhaseProg)
        in
          check ("plt-r6rs rejects phase-0 lambda/syntax-case at expand time (explicit)", not pltOk);
          check ("chezscheme accepts phase-0 lambda/syntax-case at expand time (implicit) = 42", chezOk andalso chezOut = "42")
        end
      else ()
    end

  fun testIntegrationFixes () =
    let
      (* 1. collectReferencedGlobals walks SetVar across interleaved top-level defines *)
      val testLib : C.lib_ref = {libPath = ["test"], name = "globals"}
      val envWithG = Ex.bindGlobal (Ex.initialEnv r7, "ext-val", 0, Sc.empty, testLib, 1)
      val spList = R.readSpanned (r7, "<setvar-globals>",
        "(define pre 10)\n\
        \(let ()\n\
        \  (define local 0)\n\
        \  (set! local (+ ext-val pre))\n\
        \  local)\n\
        \(define post 20)")
      val res = Ex.expand (envWithG, List.map Stx.fromSpanned spList)
      val () = EL.checkExpandResult (EL.defaultOptions, res)
      val hasExt =
        List.exists (fn (lib, slot, _) => C.libRefEq (lib, testLib) andalso slot = 1)
          (#globals (#program res))
      val () = check ("collectReferencedGlobals includes ext-val inside SetVar", hasExt)

      (* 2. Dotted quasiquote templates *)
      val () = expectStr ("dotted quasiquote 1", r5, "`(a . ,(+ 1 2))", "(a . 3)")
      val () = expectStr ("dotted quasiquote 2", r5, "`(a b . ,(+ 3 4))", "(a b . 7)")
      val () = expectStr ("dotted quasiquote splice", r5, "`(,@(list 1 2) . ,3)", "(1 2 . 3)")
      val () = expectStr ("nested dotted quasiquote", r5, "``(a . ,,(+ 1 2))", "(quasiquote (a unquote 3))")

      (* 3. Memoizing delay and first-class force in R4RS / R5RS / R7RS *)
      val () = expectStr ("r4 memoizing delay", r4,
        "(let ((cnt 0))\n\
        \  (let ((p (delay (begin (set! cnt (+ cnt 1)) (+ 40 2)))))\n\
        \    (list (force p) (force p) cnt)))",
        "(42 42 1)")
      val () = expectStr ("r5 reentrant delay", r5,
        "(let ((x 0) (p #f))\n\
        \  (set! p (delay (begin (set! x (+ x 1)) (if (> x 1) x (force p)))))\n\
        \  (list (force p) (force p)))",
        "(2 2)")
      val () = expectStr ("r4 first-class force", r4,
        "(let ((f force))\n\
        \  (list (procedure? force) (f (delay 10)) (f (delay 20))))",
        "(#t 10 20)")
      val () = expectStr ("r7 memoizing delay + first-class force", r7,
        "(let ((cnt 0) (f force))\n\
        \  (let ((p (delay (begin (set! cnt (+ cnt 1)) 99))))\n\
        \    (list (f p) (f p) (f 7) cnt)))",
        "(99 99 7 1)")
      val () = expectExpandErrCfg ("ieee rejects delay", ieee, "(delay 1)")
      val () = expectExpandErrCfg ("ieee rejects force", ieee, "(force (lambda () 1))")

      (* 4. Standard primitive isolation & exposed IEEE/R4RS+ port primitives *)
      val modernOnlyExprs = [
        ("bytevector?", "(bytevector? 1)"),
        ("make-bytevector", "(make-bytevector 1)"),
        ("bytevector-length", "(bytevector-length 1)"),
        ("bytevector-u8-ref", "(bytevector-u8-ref 1 0)"),
        ("bytevector-u8-set!", "(bytevector-u8-set! 1 0 0)"),
        ("fixnum?", "(fixnum? 1)"),
        ("void?", "(void? 1)"),
        ("boolean=?", "(boolean=? #t #t)"),
        ("symbol=?", "(symbol=? 'a 'a)"),
        ("exact", "(exact 1.0)"),
        ("inexact", "(inexact 1)")
      ]
      val () = List.app (fn (nm, ex) => (
        expectExpandErrCfg ("ieee rejects " ^ nm, ieee, ex);
        expectExpandErrCfg ("r4 rejects " ^ nm, r4, ex)
      )) modernOnlyExprs
      val () = expectStr ("r6 exposes modern prims", r6,
        "(list (fixnum? 1) (boolean=? #t #t) (symbol=? 'a 'a) (exact? (exact 1.0)) (inexact? (inexact 1)))",
        "(#t #t #t #t #t)")
      val () = expectStr ("ieee exposes core port prims", ieee,
        "(list (input-port? (current-input-port))\n\
        \      (output-port? (current-output-port))\n\
        \      (eof-object? 1)\n\
        \      (procedure? open-input-file)\n\
        \      (procedure? open-output-file)\n\
        \      (procedure? close-input-port)\n\
        \      (procedure? close-output-port)\n\
        \      (procedure? read))",
        "(#t #t #f #t #t #t #t #t)")
      val () = List.app (fn (nm, ex) =>
        expectExpandErrCfg ("ieee rejects " ^ nm, ieee, ex)
      ) [
        ("char-ready?", "(char-ready?)"),
        ("%set-current-input-port!", "(%set-current-input-port! (current-input-port))"),
        ("%set-current-output-port!", "(%set-current-output-port! (current-output-port))"),
        ("%transcript-on", "(%transcript-on \"x\")"),
        ("%transcript-off", "(%transcript-off)")
      ]
      val () = expectStr ("r4 exposes r4rs+ port/transcript prims", r4,
        "(list (procedure? char-ready?)\n\
        \      (procedure? %set-current-input-port!)\n\
        \      (procedure? %set-current-output-port!)\n\
        \      (procedure? %transcript-on)\n\
        \      (procedure? %transcript-off))",
        "(#t #t #t #t #t)")

      (* 5. First-class values, call-with-values, dynamic-wind, raise *)
      val () = expectStr ("r5 first-class call-with-values + values + dynamic-wind", r5,
        "(let ((log '())\n\
        \      (cwv call-with-values)\n\
        \      (dw dynamic-wind)\n\
        \      (vals values))\n\
        \  (let ((r (dw\n\
        \             (lambda () (set! log (cons 'b log)))\n\
        \             (lambda ()\n\
        \               (cwv (lambda () (apply vals '(10 20 30)))\n\
        \                    (lambda (x y z) (list x y z))))\n\
        \             (lambda () (set! log (cons 'a log))))))\n\
        \    (list (procedure? cwv) (procedure? dw) (procedure? vals) r (reverse log))))",
        "(#t #t #t (10 20 30) (b a))")
      val () = expectStr ("r7 apply values 10 args + zero args + first-class raise", r7,
        "(let ((v0 (call-with-values (lambda () (apply values '())) (lambda xs (length xs))))\n\
        \      (v10 (call-with-values (lambda () (apply values '(1 2 3 4 5 6 7 8 9 10))) +))\n\
        \      (r raise)\n\
        \      (wh with-exception-handler))\n\
        \  (let ((caught (call/cc (lambda (k) (wh (lambda (e) (k e)) (lambda () (r 'oops)))))))\n\
        \    (list v0 v10 caught)))",
        "(0 55 oops)")

      (* 6. Strict R5RS isolation & void exclusion in IEEE/R4RS/R5RS *)
      val r5Excluded = modernOnlyExprs @ [("void", "(void)")]
      val () = List.app (fn (nm, ex) =>
        expectExpandErrCfg ("r5 rejects " ^ nm, r5, ex)
      ) r5Excluded
      val () = expectExpandErrCfg ("ieee rejects void", ieee, "(void)")
      val () = expectExpandErrCfg ("r4 rejects void", r4, "(void)")
      val () = expectStr ("r6 exposes void and void?", r6, "(void? (void))", "#t")

      (* 7. R5RS & R4RS syntax-rules `_` as pattern variable vs R6RS/R7RS wildcard *)
      val () = expectInt ("r5 syntax-rules _ is pattern variable", r5,
        "(define-syntax m (syntax-rules () ((m _ x) (+ _ x)))) (m 10 20)", 30)
      val () = expectInt ("r4-macros syntax-rules _ is pattern variable", r4Mac,
        "(define-syntax m (syntax-rules () ((m _ x) (+ _ x)))) (m 15 27)", 42)
      val () = expectExpandErrCfg ("r5 syntax-rules duplicate _ rejected", r5,
        "(define-syntax m (syntax-rules () ((m _ _) 1))) (m 1 2)")
      val () = expectStr ("r5 syntax-rules _ in literals matches literally", r5,
        "(define-syntax m\n\
        \  (syntax-rules (_)\n\
        \    ((m _ x) x)\n\
        \    ((m y x) (+ y x))))\n\
        \(list (m _ 9) (m 2 3))",
        "(9 5)")
      val () = expectStr ("r6/r7 syntax-rules _ is wildcard", r6,
        "(define-syntax m (syntax-rules () ((m _ _) 'ok))) (m 1 2)", "ok")
      val () = expectStr ("r7 syntax-rules _ multiple wildcards", r7,
        "(define-syntax m (syntax-rules () ((m _ _) 'ok))) (m 1 2)", "ok")

      (* 8. r6rsSyntaxCaseExports includes syntax-rules & (rscheme core) exposes OS/time/binary-port prims *)
      val scEx = Ex.r6rsSyntaxCaseExports ()
      val () = check ("r6rsSyntaxCaseExports includes syntax-rules",
        List.exists (fn (b : Ex.exported_binding) => #name b = "syntax-rules") scEx)
      val r6CoreEx = Ex.r6rsCoreExports ()
      val rschemeCorePrims = [
        ("current-jiffy", "(current-jiffy)"),
        ("current-second", "(current-second)"),
        ("jiffies-per-second", "(jiffies-per-second)"),
        ("command-line", "(command-line)"),
        ("file-exists?", "(file-exists? \"x\")"),
        ("delete-file", "(delete-file \"x\")"),
        ("open-binary-input-file", "(open-binary-input-file \"x\")"),
        ("open-binary-output-file", "(open-binary-output-file \"x\")"),
        ("exit", "(exit)"),
        ("emergency-exit", "(emergency-exit 0)"),
        ("get-environment-variable", "(get-environment-variable \"PATH\")"),
        ("get-environment-variables", "(get-environment-variables)"),
        ("port?", "(port? (current-input-port))"),
        ("textual-port?", "(textual-port? (current-input-port))"),
        ("binary-port?", "(binary-port? (current-input-port))"),
        ("input-port-open?", "(input-port-open? (current-input-port))"),
        ("output-port-open?", "(output-port-open? (current-output-port))"),
        ("current-error-port", "(current-error-port)"),
        ("close-port", "(close-port (current-error-port))"),
        ("read-char", "(read-char (current-input-port))"),
        ("peek-char", "(peek-char (current-input-port))"),
        ("write-char", "(write-char #\\a)"),
        ("newline", "(newline)"),
        ("flush-output-port", "(flush-output-port)"),
        ("display", "(display 1)"),
        ("write", "(write 1)"),
        ("read-u8", "(read-u8 (current-input-port))"),
        ("peek-u8", "(peek-u8 (current-input-port))"),
        ("u8-ready?", "(u8-ready? (current-input-port))"),
        ("write-u8", "(write-u8 65)"),
        ("open-input-file", "(open-input-file \"x\")"),
        ("open-output-file", "(open-output-file \"x\")"),
        ("close-input-port", "(close-input-port p)"),
        ("close-output-port", "(close-output-port p)")
      ]
      val () = List.app (fn (nm, _) =>
        check ("r6rsCoreExports includes " ^ nm,
          List.exists (fn (b : Ex.exported_binding) => #name b = nm) r6CoreEx)
      ) rschemeCorePrims
      val rschemeOnly30 = List.take (rschemeCorePrims, 30)
      val () = List.app (fn (nm, ex) => (
        expectExpandErrCfg ("ieee rejects " ^ nm, ieee, ex);
        expectExpandErrCfg ("r4 rejects " ^ nm, r4, ex);
        expectExpandErrCfg ("r5 rejects " ^ nm, r5, ex);
        ignore (Ex.expand (Ex.initialEnv r6, List.map Stx.fromSpanned (R.readSpanned (r6, "<r6-core>", ex))));
        ignore (Ex.expand (Ex.initialEnv r7, List.map Stx.fromSpanned (R.readSpanned (r7, "<r7-core>", ex))))
      )) rschemeOnly30

      (* 9. guard re-raises with raise-continuable and resumes body when outer handler returns *)
      val () = expectInt ("r7 guard fallthrough resumes continuable raise", r7,
        "(with-exception-handler\n\
        \  (lambda (e) (+ e 5))\n\
        \  (lambda ()\n\
        \    (guard (e ((= e 99) 'caught))\n\
        \      (+ 1 (raise-continuable 10)))))",
        16)
      val () = expectInt ("r6 guard empty clauses resumes continuable raise", r6,
        "(with-exception-handler\n\
        \  (lambda (e) (* e 3))\n\
        \  (lambda ()\n\
        \    (guard (e)\n\
        \      (+ 2 (raise-continuable 7)))))",
        23)
      val () = expectStr ("r7 guard matching clause still catches", r7,
        "(with-exception-handler\n\
        \  (lambda (e) 'outer)\n\
        \  (lambda ()\n\
        \    (guard (e ((= e 10) 'caught))\n\
        \      (+ 1 (raise-continuable 10)))))",
        "caught")

      (* 10. First-class vector / (apply vector ...) with >6 args *)
      val () = expectStr ("r6 apply vector 10 args", r6,
        "(apply vector '(0 1 2 3 4 5 6 7 8 9))",
        "#(0 1 2 3 4 5 6 7 8 9)")
      val () = expectStr ("r7 first-class vector 10 args and 0 args", r7,
        "(let ((v vector)) (list (v 0 1 2 3 4 5 6 7 8 9) (v)))",
        "(#(0 1 2 3 4 5 6 7 8 9) #())")

      (* 11. Pattern-variable hygiene shadowing outer lexical bindings *)
      val () = expectInt ("syntax-rules pattern var shadows outer let binding", r7,
        "(let ((x 10))\n\
        \  (let-syntax ((m (syntax-rules () ((m x) (+ x 1)))))\n\
        \    (m 5)))",
        6)
      val () = expectInt ("syntax-case pattern var shadows outer lambda binding", r6,
        "((lambda (x)\n\
        \   (let-syntax ((m (lambda (stx) (syntax-case stx () ((_ x) #'(+ x 2))))))\n\
        \     (m 5)))\n\
        \ 10)",
        7)
      val () = expectInt ("with-syntax pattern var shadows outer let binding", r6,
        "(let ((x 10))\n\
        \  (let-syntax ((m (lambda (stx) (with-syntax ((x #'5)) #'(+ x 3)))))\n\
        \    (m)))",
        8)
      val () = expectStr ("identifier-syntax pattern vars shadow outer let bindings", r6,
        "(let ((id 100) (val 200) (cell 1))\n\
        \  (let-syntax ((box (identifier-syntax\n\
        \                      (id cell)\n\
        \                      ((set! id val) (set! cell (+ val 10))))))\n\
        \    (let ((before box))\n\
        \      (set! box 5)\n\
        \      (list before box id val))))",
        "(1 15 100 200)")
      val () = expectInt ("macro-generating macro preserves pattern-variable hygiene", r6,
        "(let ((x 100) (y 200))\n\
        \  (let-syntax ((mk (lambda (stx)\n\
        \                     (syntax-case stx ()\n\
        \                       ((_ name)\n\
        \                        #'(define-syntax name\n\
        \                            (syntax-rules ()\n\
        \                              ((_ x y) (+ x y 1)))))))))\n\
        \    (mk add1)\n\
        \    (add1 10 20)))",
        31)

      (* 12. Expression-level cond-expand (library ...) via setHasLibraryHook *)
      val () = expectBool ("cond-expand (library ...) default hook false", r7,
        "(cond-expand ((library (scheme base)) #t) (else #f))", false)
      val () = (
        Ex.setHasLibraryHook (fn ["scheme", "base"] => true
                               | ["srfi", "1"] => true
                               | _ => false);
        expectBool ("cond-expand (library (scheme base)) true with hook", r7,
          "(cond-expand ((library (scheme base)) #t) (else #f))", true);
        expectInt ("cond-expand (and (library (srfi 1)) (not (library (no such))))", r7,
          "(cond-expand ((and (library (srfi 1)) (not (library (no such)))) 42) (else 0))", 42);
        Ex.setHasLibraryHook (fn _ => false)
      )

      (* 13. 1-clause identifier-syntax in bare expression, call, and set! positions *)
      val () = expectInt ("1-clause identifier-syntax bare identifier", r6,
        "(let ((id-target 999))\n\
        \  (let-syntax ((id (identifier-syntax id-target)))\n\
        \    id))",
        999)
      val () = expectInt ("1-clause identifier-syntax call position", r6,
        "(let ((f +))\n\
        \  (let-syntax ((id (identifier-syntax f)))\n\
        \    (id 1 2)))",
        3)
      val () = expectExpandErrCfg ("1-clause identifier-syntax rejects set!", r6,
        "(let ((x 1))\n\
        \  (let-syntax ((id (identifier-syntax x)))\n\
        \    (set! id 2)))")

      (* 14. Regression B38: ScmScopes.hash determinism without 31-bit Word overflow *)
      val () =
        let
          val s1 = Sc.fromList [1, 2, 3]
          val h1 = Sc.hash s1
          val h2 = Sc.hash (Sc.fromList [1, 2, 3])
        in
          check ("ScmScopes.hash deterministic non-zero (B38)", h1 = h2 andalso h1 <> 0w0)
        end

      (* 15. Regression B34: internal body define-syntax catches errors identically to top-level *)
      val () = expectExpandErrCfg ("B34 internal define-syntax non-proc transformer rejected", r6,
        "(let ()\n\
        \  (define-syntax bad 42)\n\
        \  1)")
      val () = expectExpandErrCfg ("B34 internal letrec-syntax non-proc transformer rejected", r6,
        "(let ()\n\
        \  (letrec-syntax ((bad 42))\n\
        \    1))")
    in
      ()
    end

  val tests =
    Test.describe "scm/unit/expand" [
      Test.it "scopes-and-syntax-obj" testScopesAndSyntaxObj,
      Test.it "hygiene-and-use-sites" testHygieneAndUseSites,
      Test.it "dialects-and-syntax-rules" testDialectsAndSyntaxRules,
      Test.it "r6rs-syntax-case" testR6rsSyntaxCase,
      Test.it "phasing-and-callcc-boundary" testPhasingAndCallCC,
      Test.it "differential-oracles-plt-and-chez" testDifferentialOracles,
      Test.it "integration-fixes" testIntegrationFixes
    ]
end

structure ScmExpandMain = Main (struct val name = "scm/unit/expand" val tests = ScmExpandTest.tests end)
val () = ScmExpandMain.main ()
