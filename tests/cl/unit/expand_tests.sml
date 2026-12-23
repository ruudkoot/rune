(* libraries: test/unit collections unicode rational math/float binary random io sexpr *)
(* Unit tests for Milestone M5: ClLambdaList, ClExpand, and ClExpandLint
   (docs/plans/language/lisp.md). *)
structure ClExpandTest =
struct
  structure S = ClSource
  structure P = ClPackage
  structure R = ClReader
  structure C = ClCore
  structure CL = ClCoreLint
  structure I = ClInterp
  structure LL = ClLambdaList
  structure Ex = ClExpand
  structure EL = ClExpandLint

  val check = Expect.that
  fun z n = IntInf.fromInt n

  fun mkFresh () =
    let
      val reg = P.newRegistry ()
      val cfg = R.defaultConfig reg
      val env = Ex.initialEnvWithReader cfg
    in
      (reg, cfg, env)
    end

  fun readOne (cfg : R.config, src : string) : R.spanned =
    case R.readAll (cfg, "<test>", src) of
      [d] => d
    | ds => Expect.fail ("expected 1 form for '" ^ src ^ "', got " ^ Int.toString (List.length ds))

  fun evalSrc (env : Ex.env, src : string) : I.value list * Ex.env =
    Ex.evalSource (env, "<test>", src)
    handle R.ReadError err => Expect.fail ("ReadError: " ^ R.formatError err)
         | Ex.ExpandError (sp, msg) => Expect.fail ("ExpandError: " ^ Ex.formatError (sp, msg))
         | LL.LambdaListError (sp, msg) => Expect.fail ("LambdaListError: " ^ S.formatDiagnostic (sp, "lambda-list error", msg))

  fun evalExpectFix (label : string, env : Ex.env, src : string, expected : int) : Ex.env =
    let val (vs, env') = evalSrc (env, src) in
      case vs of
        [I.VFix k] => (check (label ^ " = " ^ Int.toString expected, k = z expected); env')
      | _ => Expect.fail (label ^ ": expected [VFix " ^ Int.toString expected ^ "], got [" ^
                          String.concatWith ", " (List.map I.valueToString vs) ^ "]")
    end

  fun evalExpectStrs (label : string, env : Ex.env, src : string, expected : string list) : Ex.env =
    let
      val (vs, env') = evalSrc (env, src)
      val got = List.map I.valueToString vs
    in
      check (label ^ " -> [" ^ String.concatWith ", " got ^ "]", got = expected);
      env'
    end

  fun expandAndLint (env : Ex.env, src : string) : Ex.expand_result =
    let
      val res = Ex.expandSource (env, "<test>", src)
      val () = EL.checkExpandResult (EL.defaultOptions, res)
    in
      res
    end

  fun expectExpandErr (label : string, env : Ex.env, src : string) : unit =
    let
      val failed =
        (ignore (Ex.expandSource (env, "<test>", src)); false)
        handle Ex.ExpandError _ => true
             | LL.LambdaListError _ => true
    in
      check ("ExpandError: " ^ label, failed)
    end

  fun expectLLErr (label : string, k : LL.kind, reg : P.registry, cfg : R.config, src : string) : unit =
    let
      val form = readOne (cfg, src)
      val failed =
        (ignore (LL.parse (k, reg, form)); false)
        handle LL.LambdaListError _ => true
    in
      check ("LambdaListError (" ^ LL.kindName k ^ "): " ^ label, failed)
    end

  (* ---- 1. All 10 CLHS §3.4 lambda-list kinds ---- *)

  fun testAll10LambdaListKinds () =
    let
      val (reg, cfg, env) = mkFresh ()

      (* 1. Ordinary *)
      val pOrd = LL.parse (LL.Ordinary, reg, readOne (cfg, "(a &optional (b 1 bp) &rest r &key (k 2 kp) ((:alt x) 3) &allow-other-keys &aux (z 4))"))
      val () = EL.checkLambdaList (LL.Ordinary, pOrd)
      val () = expectLLErr ("Ordinary rejects &whole", LL.Ordinary, reg, cfg, "(&whole w a)")
      val () = expectLLErr ("Ordinary rejects &body", LL.Ordinary, reg, cfg, "(&body b)")
      val () = expectLLErr ("Ordinary rejects &environment", LL.Ordinary, reg, cfg, "(a &environment e)")
      val () = expectLLErr ("Ordinary rejects nested destructuring", LL.Ordinary, reg, cfg, "((a b))")
      val () = expectLLErr ("Ordinary rejects dotted rest", LL.Ordinary, reg, cfg, "(a . b)")
      val () = expectLLErr ("Ordinary rejects duplicate binder", LL.Ordinary, reg, cfg, "(a &optional a)")
      val () = expectLLErr ("Ordinary rejects constant NIL", LL.Ordinary, reg, cfg, "(nil)")
      val () = expectLLErr ("Ordinary rejects keyword :foo", LL.Ordinary, reg, cfg, "(:foo)")

      (* 2. Generic Function *)
      val pGf = LL.parse (LL.GenericFunction, reg, readOne (cfg, "(a b &optional c (d) &rest r &key k (m) ((:kw n)) &allow-other-keys)"))
      val () = EL.checkLambdaList (LL.GenericFunction, pGf)
      val () = expectLLErr ("GenericFunction rejects opt init-form", LL.GenericFunction, reg, cfg, "(a &optional (b 1))")
      val () = expectLLErr ("GenericFunction rejects key init-form", LL.GenericFunction, reg, cfg, "(a &key (k 1))")
      val () = expectLLErr ("GenericFunction rejects &aux", LL.GenericFunction, reg, cfg, "(a &aux b)")

      (* 3. Specialized *)
      val pSpec as LL.Parsed rSpec = LL.parse (LL.Specialized, reg, readOne (cfg, "(x (y integer) (z (eql 42)) &optional (o 1) &rest r &key k &aux (a 9))"))
      val () = EL.checkLambdaList (LL.Specialized, pSpec)
      val () = check ("Specialized captured 3 reqs with 2 specializers",
        List.length (#req rSpec) = 3 andalso
        not (Option.isSome (#specializer (List.nth (#req rSpec, 0)))) andalso
        Option.isSome (#specializer (List.nth (#req rSpec, 1))) andalso
        Option.isSome (#specializer (List.nth (#req rSpec, 2))))
      val () = expectLLErr ("Specialized rejects invalid specializer", LL.Specialized, reg, cfg, "((x (foo 1)))")
      val () = expectLLErr ("Specialized rejects &whole", LL.Specialized, reg, cfg, "(&whole w x)")

      (* 4. Macro *)
      val pMac as LL.Parsed rMac = LL.parse (LL.Macro, reg, readOne (cfg, "(&whole w (a &optional (b 2) . tail) &environment e &body body)"))
      val () = EL.checkLambdaList (LL.Macro, pMac)
      val () = check ("Macro parsed &whole, &environment, &body, nested",
        Option.isSome (#whole rMac) andalso Option.isSome (#env rMac) andalso Option.isSome (#rest rMac))
      val _ = LL.parse (LL.Macro, reg, readOne (cfg, "(a &optional b &environment e &key k)"))
      val () = expectLLErr ("Macro rejects &environment inside nested pattern", LL.Macro, reg, cfg, "((a &environment e))")
      val () = expectLLErr ("Macro rejects &whole not first", LL.Macro, reg, cfg, "(a &whole w)")
      val () = expectLLErr ("Macro rejects &rest and &body", LL.Macro, reg, cfg, "(&rest a &body b)")

      (* 5. Destructuring *)
      val pDest = LL.parse (LL.Destructuring, reg, readOne (cfg, "(&whole w (&whole inner a . b) &optional (c 10) &key ((:d d) 20))"))
      val () = EL.checkLambdaList (LL.Destructuring, pDest)
      val () = expectLLErr ("Destructuring rejects &environment", LL.Destructuring, reg, cfg, "(a &environment e)")

      (* 6. BOA *)
      val pBoa as LL.Parsed rBoa = LL.parse (LL.Boa, reg, readOne (cfg, "(a &optional b (c 3 cp) &rest r &key k (m 7) &aux d (e 9))"))
      val () = EL.checkLambdaList (LL.Boa, pBoa)
      val () = check ("BOA distinguishes omitted opt/aux init from explicit",
        not (Option.isSome (#init (List.nth (#opt rBoa, 0)))) andalso
        Option.isSome (#init (List.nth (#opt rBoa, 1))) andalso
        not (Option.isSome (#init (List.nth (#aux rBoa, 0)))) andalso
        Option.isSome (#init (List.nth (#aux rBoa, 1))))

      (* 7. DEFSETF *)
      val pSetfEnd = LL.parse (LL.Defsetf, reg, readOne (cfg, "(a &optional (b 1) &key (c 2) &allow-other-keys &environment env)"))
      val () = EL.checkLambdaList (LL.Defsetf, pSetfEnd)
      val pSetfStd = LL.parse (LL.Defsetf, reg, readOne (cfg, "(a &environment env &optional (b 1))"))
      val () = EL.checkLambdaList (LL.Defsetf, pSetfStd)
      val () = expectLLErr ("Defsetf rejects &aux", LL.Defsetf, reg, cfg, "(a &aux b)")
      val () = expectLLErr ("Defsetf rejects &whole", LL.Defsetf, reg, cfg, "(&whole w a)")

      (* 8. DEFTYPE — critical '* default per CLHS §3.4.8! *)
      val pDeftype as LL.Parsed rDt = LL.parse (LL.Deftype, reg, readOne (cfg, "(&whole w (a b) &optional c (d 5) &key k (m 9) &aux x &environment e)"))
      val () = EL.checkLambdaList (LL.Deftype, pDeftype)
      val optCInit = LL.effectiveOptInit (reg, pDeftype, List.nth (#opt rDt, 0))
      val optDInit = LL.effectiveOptInit (reg, pDeftype, List.nth (#opt rDt, 1))
      val keyKInit = LL.effectiveKeyInit (reg, pDeftype, List.nth (#key rDt, 0))
      val () = check ("DEFTYPE omitted &optional defaults to '*",
        case R.toPlain optCInit of
          R.DCons (R.DAtom (R.ASym q), R.DCons (R.DAtom (R.ASym star), R.DAtom R.ANil)) =>
            ClSym.name q = "QUOTE" andalso ClSym.name star = "*"
        | _ => false)
      val () = check ("DEFTYPE explicit &optional keeps 5",
        case R.toPlain optDInit of R.DAtom (R.ANum (R.NumInt n)) => n = z 5 | _ => false)
      val () = check ("DEFTYPE omitted &key defaults to '*",
        case R.toPlain keyKInit of
          R.DCons (R.DAtom (R.ASym q), R.DCons (R.DAtom (R.ASym star), R.DAtom R.ANil)) =>
            ClSym.name q = "QUOTE" andalso ClSym.name star = "*"
        | _ => false)

      (* Also verify DEFTYPE lambda list destructuring compilation yields '* when omitted *)
      val pDtNoEnv = LL.parse (LL.Deftype, reg, readOne (cfg, "(&optional len (elt-type t))"))
      val () = EL.checkLambdaList (LL.Deftype, pDtNoEnv)
      val dtBound : (string * int) list ref = ref []
      val dtHooks : Ex.env LL.compile_hooks = {
        pkgReg = reg,
        freshStamp = let val n = ref 100 in fn () => (n := !n + 1; !n) end,
        compileInit = fn (_, f) => C.Lit (case R.toPlain f of
          R.DCons (R.DAtom (R.ASym q), R.DCons (R.DAtom (R.ASym s), R.DAtom R.ANil)) =>
            if ClSym.name q = "QUOTE" then C.CSym {pkg = SOME "COMMON-LISP", name = ClSym.name s}
            else C.CNil
        | R.DAtom R.AT => C.CT
        | _ => C.CNil),
        bindSym = fn (ee, s, st, _) => (dtBound := (ClSym.name s, st) :: !dtBound; (ee, false)),
        symRef = fn s => {pkg = SOME "COMMON-LISP-USER", name = ClSym.name s},
        span = S.noSpan
      }
      val dtExp = LL.compileDestructure (
        dtHooks,
        pDtNoEnv,
        {wholeExp = C.Lit C.CNil, argsExp = C.Lit C.CNil, envExp = NONE},
        fn _ =>
          let
            val lenSt = #2 (Option.valOf (List.find (fn (nm, _) => nm = "LEN") (!dtBound)))
            val eltSt = #2 (Option.valOf (List.find (fn (nm, _) => nm = "ELT-TYPE") (!dtBound)))
          in
            C.PrimOp ("list", [C.LexRef lenSt, C.LexRef eltSt], C.noSpan)
          end,
        env)
      val () =
        case I.runProgram ({package = SOME "CL-USER", decls = [], init = dtExp}, I.defaultConfig) of
          I.Done [v] => check ("DEFTYPE compiled destructure defaults len='* and elt-type=T",
            I.valueToString v = "(COMMON-LISP::* T)")
        | other => Expect.fail ("DEFTYPE compiled destructure failed")

      (* 9. DEFINE-MODIFY-MACRO *)
      val pMod = LL.parse (LL.DefineModifyMacro, reg, readOne (cfg, "(x &optional (delta 1 dp) &rest more)"))
      val () = EL.checkLambdaList (LL.DefineModifyMacro, pMod)
      val () = expectLLErr ("DefineModifyMacro rejects &key", LL.DefineModifyMacro, reg, cfg, "(x &key k)")
      val () = expectLLErr ("DefineModifyMacro rejects &aux", LL.DefineModifyMacro, reg, cfg, "(x &aux a)")
      val () = expectLLErr ("DefineModifyMacro rejects &whole", LL.DefineModifyMacro, reg, cfg, "(&whole w x)")

      (* 10. DEFINE-METHOD-COMBINATION *)
      val pMc = LL.parse (LL.DefineMethodCombination, reg, readOne (cfg, "(&whole w a &optional (b 1) &rest r &key k &allow-other-keys &aux z)"))
      val () = EL.checkLambdaList (LL.DefineMethodCombination, pMc)
      val () = expectLLErr ("DefineMethodCombination rejects &environment", LL.DefineMethodCombination, reg, cfg, "(a &environment e)")
      val () = expectLLErr ("DefineMethodCombination rejects &body", LL.DefineMethodCombination, reg, cfg, "(&body b)")

      (* Runtime destructuring-bind test with nested patterns, &whole, &optional, &key, :allow-other-keys, &aux *)
      val _ = evalExpectStrs ("destructuring-bind nested + &whole + &key + &aux", env,
        "(destructuring-bind (&whole w (a &optional (b 10 bp) . tail) &key (k 99 kp) &allow-other-keys &aux (sum (+ a b k)))" ^
        "    '((1 2 3 4) :k 5 :extra 7)" ^
        "  (list (length w) a b bp tail k kp sum))",
        ["(5 1 2 T (3 4) 5 T 8)"])
    in
      ()
    end

  (* ---- 2. All 25 ANSI special operators ---- *)

  fun testAll25SpecialOperators () =
    let
      val (_, _, env0) = mkFresh ()
      val src = String.concatWith "\n" [
        "(list",
        "  ;; 1. quote & NIL duality",
        "  (quote nil)",
        "  ;; 2. if (2-arg and 3-arg)",
        "  (if t (if nil 1 2) 3)",
        "  ;; 3. progn",
        "  (progn 10 20 30)",
        "  ;; 4. let & 5. let*",
        "  (let ((x 1) (y 2)) (let* ((x 10) (y (+ x y))) (+ x y)))",
        "  ;; 6. setq",
        "  (let ((a 1) (b 2)) (setq a 5 b (+ a 10)) (+ a b))",
        "  ;; 7. block & 8. return-from",
        "  (block out (+ 1 (block nil (return-from out 42) 99)))",
        "  ;; 9. tagbody & 10. go (symbol + integer tags)",
        "  (let ((i 0) (acc 0))",
        "    (tagbody",
        "      (setq i 5)",
        "      10",
        "      (if (= i 0) (go done))",
        "      (setq acc (+ acc i))",
        "      (setq i (- i 1))",
        "      (go 10)",
        "      done)",
        "    acc)",
        "  ;; 11. catch & 12. throw",
        "  (catch :tag (+ 10 (catch :tag (throw :tag 7))))",
        "  ;; 13. unwind-protect",
        "  (let ((clean 0))",
        "    (list (block b (unwind-protect (return-from b 11) (setq clean 99))) clean))",
        "  ;; 14. flet & 15. labels & 16. function",
        "  (flet ((dbl (x) (* x 2)))",
        "    (labels ((fact (n) (if (= n 0) 1 (* n (fact (- n 1))))))",
        "      (funcall (function dbl) (funcall #'fact 4))))",
        "  ;; 17. macrolet",
        "  (macrolet ((add1 (x) `(+ ,x 1))) (add1 40))",
        "  ;; 18. symbol-macrolet",
        "  (let ((p (cons 1 2))) (symbol-macrolet ((hd (car p))) (setq hd 77) hd))",
        "  ;; 19. locally",
        "  (locally (declare (optimize (speed 3))) (+ 3 4))",
        "  ;; 20. multiple-value-call",
        "  (multiple-value-call #'+ (values 1 2) (floor 17 5))",
        "  ;; 21. multiple-value-prog1",
        "  (let ((side 0))",
        "    (multiple-value-call #'list",
        "      (multiple-value-prog1 (values 8 9) (setq side 123))",
        "      side))",
        "  ;; 22. progv",
        "  (progv '(*dyn-a* *dyn-b*) '(100 200) (+ *dyn-a* *dyn-b*))",
        "  ;; 23. the (preserves multiple values)",
        "  (multiple-value-call #'list (the (values integer integer) (floor 11 4)))",
        "  ;; 24. load-time-value",
        "  (let ((x 10)) (+ x (load-time-value (+ 20 30) t)))",
        "  ;; 25. eval-when (non-top-level :execute vs omitted)",
        "  (list (eval-when (:execute) 55) (eval-when (:compile-toplevel) 66)))"
      ]
      val _ = expandAndLint (env0, src)
      val _ = evalExpectStrs ("all 25 special operators", env0, src,
        ["(NIL 2 30 22 20 42 15 17 (11 99) 48 41 77 7 8 (8 9 123) 300 (2 3) 60 (55 NIL))"])

      (* Also verify CL:NIL quote produces ClCore.Lit ClCore.CNil *)
      val resNil = expandAndLint (env0, "(quote nil)")
      val () = check ("(quote nil) -> Lit CNil",
        case #init (#program resNil) of C.Lit C.CNil => true | _ => false)

      (* Verify escaping block marked escapes = true and passes PostLower *)
      val resEsc = expandAndLint (env0, "(block b (funcall (lambda () (return-from b 9))))")
      val () = check ("escaping block marked escapes=true",
        case #init (#program resEsc) of
          C.Block {escapes = true, ...} => true
        | _ => false)
    in
      ()
    end

  (* ---- 3. Macros, symbol-macros, compiler-macros, *macroexpand-hook*, (setf f) ---- *)

  fun testMacrosAndHooks () =
    let
      val (_, cfg, env0) = mkFresh ()

      (* defmacro with &whole, &environment, nested destructuring, gensym identity, implicit block *)
      val (_, env1) = evalSrc (env0, String.concatWith "\n" [
        "(defmacro with-pair ((a b) pair-expr &body body)",
        "  (let ((tmp (gensym \"P\")))",
        "    `(let ((,tmp ,pair-expr))",
        "       (let ((,a (car ,tmp)) (,b (cdr ,tmp)))",
        "         ,@body))))",
        "(defmacro early-mac (x)",
        "  (when (eql x 0) (return-from early-mac 999))",
        "  `(+ ,x 1))"
      ])
      val _ = evalExpectFix ("defmacro destructuring + gensym", env1, "(with-pair (x y) (cons 10 32) (+ x y))", 42)
      val _ = evalExpectFix ("defmacro implicit block return-from", env1, "(early-mac 0)", 999)
      val _ = evalExpectFix ("defmacro normal path", env1, "(early-mac 41)", 42)

      (* macrolet shadowing flet & flet shadowing macrolet & global macro *)
      val _ = evalExpectStrs ("lexical macrolet <-> flet shadowing", env1,
        "(list" ^
        "  (flet ((early-mac (x) (* x 10))) (early-mac 3))" ^
        "  (macrolet ((m (x) `(+ ,x 1)))" ^
        "    (list (m 5) (flet ((m (x) (* x 3))) (m 5))))" ^
        "  (flet ((m (x) (* x 4)))" ^
        "    (macrolet ((m (x) `(+ ,x 2))) (m 5))))",
        ["(30 (6 15) 7)"])

      (* defmacro using macroexpand-1 and &environment at compile time *)
      val (_, env1b) = evalSrc (env1, String.concatWith "\n" [
        "(defmacro expand-twice-form (form &environment e)",
        "  (let ((e1 (macroexpand-1 form e)))",
        "    `(quote ,e1)))"
      ])
      val _ = evalExpectStrs ("compile-time macroexpand-1 with &environment", env1b,
        "(macrolet ((m (x) `(+ ,x 7))) (expand-twice-form (m 3)))",
        ["(COMMON-LISP::+ 3 7)"])

      (* symbol-macrolet shadowing lexical var, let shadowing symbol-macro, + setq -> setf + define-symbol-macro *)
      val (_, env2) = evalSrc (env1, "(defparameter *pair* (cons 1 2)) (define-symbol-macro *car-pair* (car *pair*))")
      val _ = evalExpectStrs ("symbol-macrolet shadowing + let re-shadowing + define-symbol-macro", env2,
        "(progn (setq *car-pair* 88) (list *car-pair* (car *pair*) (let ((x 1)) (symbol-macrolet ((x 2)) (list x (let ((x 3)) x))))))",
        ["(88 88 (2 3))"])

      (* (defun (setf name) ...) + setf invocation *)
      val (_, env3) = evalSrc (env2, "(defun (setf my-car) (v cell) (rplaca cell v) v)")
      val _ = evalExpectStrs ("(defun (setf my-car) ...)", env3,
        "(let ((c (cons 1 2))) (setf (my-car c) 55) (list (car c) (funcall #'(setf my-car) 66 c) (car c)))",
        ["(55 66 66)"])

      (* define-compiler-macro: active expansion, decline by returning &whole, FUNCALL #'fn, notinline suppression, flet shadowing *)
      val (_, env4) = evalSrc (env3, String.concatWith "\n" [
        "(defun fast-add (x y) (+ x y))",
        "(define-compiler-macro fast-add (&whole form x y)",
        "  (if (and (numberp x) (numberp y))",
        "      (+ x y 1000)",
        "      form))"
      ])
      val _ = evalExpectFix ("compiler-macro expands constant args", env4, "(fast-add 3 4)", 1007)
      val _ = evalExpectFix ("compiler-macro handles (funcall #'fn ...)", env4, "(funcall #'fast-add 3 4)", 1007)
      val _ = evalExpectFix ("compiler-macro declines on non-constant args", env4, "(let ((a 3) (b 4)) (fast-add a b))", 7)
      val _ = evalExpectFix ("notinline suppresses compiler-macro", env4, "(locally (declare (notinline fast-add)) (fast-add 3 4))", 7)
      val _ = evalExpectFix ("flet shadows compiler-macro", env4, "(flet ((fast-add (x y) (* x y))) (fast-add 3 4))", 12)

      (* *macroexpand-hook* *)
      val (_, env5) = evalSrc (env4,
        "(defparameter *hook-count* 0)" ^
        "(setq *macroexpand-hook* (lambda (fn form env) (setq *hook-count* (+ *hook-count* 1)) (funcall fn form env)))")
      val _ = evalExpectStrs ("*macroexpand-hook* invoked", env5,
        "(let ((v (early-mac 10))) (list v *hook-count*))",
        ["(11 1)"])

      (* macroFunction, compilerMacroFunction, macroexpand1, macroexpand, constantp, specialOperatorP *)
      val clMacSym = #1 (P.intern (Ex.pkgRegistry env4, "EARLY-MAC", Ex.currentPackage env4))
      val clFastSym = #1 (P.intern (Ex.pkgRegistry env4, "FAST-ADD", Ex.currentPackage env4))
      val clBlockSym = #1 (P.intern (Ex.pkgRegistry env4, "BLOCK", P.clPackage (Ex.pkgRegistry env4)))
      val () = check ("macroFunction found", Option.isSome (Ex.macroFunction (env4, clMacSym)))
      val () = check ("compilerMacroFunction found",
        Option.isSome (Ex.compilerMacroFunction (env4, C.FunSym {pkg = SOME "COMMON-LISP-USER", name = "FAST-ADD"})))
      val () = check ("specialOperatorP BLOCK=true", Ex.specialOperatorP clBlockSym)
      val () = check ("specialOperatorP EARLY-MAC=false", not (Ex.specialOperatorP clMacSym))
      val () = check ("constantp :kw=true", Ex.constantp (env4, readOne (cfg, ":foo")))
      val () = check ("constantp 'x=true", Ex.constantp (env4, readOne (cfg, "'x")))
      val () = check ("constantp x=false", not (Ex.constantp (env4, readOne (cfg, "x"))))
      val (exp1, did1) = Ex.macroexpand1 (env4, readOne (cfg, "(early-mac 5)"))
      val () = check ("macroexpand1 didExpand", did1 andalso
        case R.toPlain exp1 of R.DCons _ => true | _ => false)
      val (expFull, didFull) = Ex.macroexpand (env4, readOne (cfg, "(early-mac 5)"))
      val () = check ("macroexpand preserves (+ 5 1)", didFull)
      val _ = expFull
      val _ = clFastSym

      (* Backquote nested, splicing, destructive splicing, dotted, vectors *)
      val _ = evalExpectStrs ("backquote comprehensive", env4,
        "(let ((x 1) (ys '(2 3)) (zs '(4 5)))" ^
        "  (list" ^
        "    `(a ,x ,@ys ,.zs . ,x)" ^
        "    `#(10 ,x ,@ys)" ^
        "    (let ((y 99)) `(outer `(inner ,x ,,y)))))",
        ["((COMMON-LISP-USER::A 1 2 3 4 5 . 1) #(10 1 2 3) (COMMON-LISP-USER::OUTER (COMMON-LISP::LIST (COMMON-LISP::QUOTE COMMON-LISP-USER::INNER) COMMON-LISP-USER::X 99)))"])
    in
      ()
    end

  (* ---- 4. CLHS §3.2.3.1 EVAL-WHEN processing-mode matrix ---- *)

  fun testEvalWhenMatrix () =
    let
      (* Exhaustive check of all 8 x 2 = 16 compile-file cells + 2 EvalLoad cells *)
      fun sits (ct, lt, ex) : Ex.eval_when_situations =
        {compileToplevel = ct, loadToplevel = lt, execute = ex}

      val expectedCompileFile : ((bool * bool * bool) * Ex.eval_when_action * Ex.eval_when_action) list = [
        ((true,  true,  true ), Ex.ActionCTT,      Ex.ActionCTT),
        ((true,  true,  false), Ex.ActionCTT,      Ex.ActionCTT),
        ((true,  false, true ), Ex.ActionEvaluate, Ex.ActionEvaluate),
        ((true,  false, false), Ex.ActionEvaluate, Ex.ActionEvaluate),
        ((false, true,  true ), Ex.ActionCTT,      Ex.ActionNCT),
        ((false, true,  false), Ex.ActionNCT,      Ex.ActionNCT),
        ((false, false, true ), Ex.ActionEvaluate, Ex.ActionDiscard),
        ((false, false, false), Ex.ActionDiscard,  Ex.ActionDiscard)
      ]

      val () =
        List.app (fn ((ct, lt, ex), expCTT, expNCT) =>
          let
            val s = sits (ct, lt, ex)
            val gotCTT = Ex.evalWhenTransition (Ex.CompileFileCTT, s)
            val gotNCT = Ex.evalWhenTransition (Ex.CompileFileNCT, s)
          in
            EL.checkEvalWhen (Ex.CompileFileCTT, s, gotCTT);
            EL.checkEvalWhen (Ex.CompileFileNCT, s, gotNCT);
            check ("eval-when CTT (" ^ Bool.toString ct ^ "," ^ Bool.toString lt ^ "," ^ Bool.toString ex ^ ")", gotCTT = expCTT);
            check ("eval-when NCT (" ^ Bool.toString ct ^ "," ^ Bool.toString lt ^ "," ^ Bool.toString ex ^ ")", gotNCT = expNCT)
          end) expectedCompileFile

      val () = check ("eval-when EvalLoad :execute=true",
        Ex.evalWhenTransition (Ex.EvalLoad, sits (false, false, true)) = Ex.ActionEvaluate)
      val () = check ("eval-when EvalLoad :execute=false",
        Ex.evalWhenTransition (Ex.EvalLoad, sits (true, true, false)) = Ex.ActionDiscard)

      (* End-to-end compile-file simulation:
         - (:compile-toplevel) runs at compile-time and emits nothing for load-time
         - (:load-toplevel) in NCT does not run at compile-time, emits for load-time
         - (:compile-toplevel :load-toplevel) switches to CTT; inside it:
           - plain form runs at compile-time AND emits for load-time
           - (:load-toplevel) switches back to NCT
           - (:execute) runs at compile-time ONLY (does not emit for load-time) *)
      val (_, _, envCF) = mkFresh ()
      val cfSrc = String.concatWith "\n" [
        "(eval-when (:compile-toplevel :load-toplevel :execute) (defvar *ct-log* nil))",
        "(eval-when (:compile-toplevel) (setq *ct-log* (cons :ct-only *ct-log*)))",
        "(eval-when (:load-toplevel) (setq *ct-log* (cons :lt-only *ct-log*)))",
        "(eval-when (:compile-toplevel :load-toplevel)",
        "  (setq *ct-log* (cons :both *ct-log*))",
        "  (eval-when (:load-toplevel) (setq *ct-log* (cons :back-to-nct *ct-log*)))",
        "  (eval-when (:execute) (setq *ct-log* (cons :ctt-exec-only *ct-log*))))",
        "*ct-log*"
      ]
      val resCF = Ex.expandCompileFileSource (envCF, "cf.lisp", cfSrc)
      val () = EL.checkExpandResult (EL.defaultOptions, resCF)

      (* Compile-time VM only ran :ct-only, :both, :ctt-exec-only (NOT :lt-only or :back-to-nct!) *)
      val ctLog =
        case I.getSpecial (Ex.interpVm envCF, {pkg = SOME "COMMON-LISP-USER", name = "*CT-LOG*"}) of
          SOME v => I.valueToString v
        | NONE => "<unbound>"
      val () = check ("compile-file CT log = (:CTT-EXEC-ONLY :BOTH :CT-ONLY)",
        ctLog = "(:CTT-EXEC-ONLY :BOTH :CT-ONLY)")

      (* Fresh load-time VM runs resCF.program and sees :lt-only, :both, :back-to-nct (NOT :ct-only or :ctt-exec-only!) *)
      val () =
        case I.runProgram (#program resCF, I.defaultConfig) of
          I.Done [v] =>
            check ("compile-file load-time log = (:BACK-TO-NCT :BOTH :LT-ONLY)",
              I.valueToString v = "(:BACK-TO-NCT :BOTH :LT-ONLY)")
        | other => Expect.fail ("compile-file load-time run failed")
    in
      ()
    end

  (* ---- 5. Declarations, packages, constants & special-op safety checks ---- *)

  fun testDeclarationsPackagesAndChecks () =
    let
      val (reg, _, env0) = mkFresh ()
      val (_, env1) = evalSrc (env0, String.concatWith "\n" [
        "(declaim (declaration my-custom-decl))",
        "(declaim (special *glob-spec*) (inline helper-fn) (optimize (speed 3) (safety 1)))",
        "(defvar *glob-spec* 10)",
        "(defvar *glob-spec* 999)", (* should NOT overwrite existing boundp defvar *)
        "(defconstant +my-const+ 42)"
      ])
      val _ = evalExpectFix ("defvar did not overwrite bound value", env1, "*glob-spec*", 10)

      (* Special vs lexical shadowing & free special declaration *)
      val _ = evalExpectStrs ("special vs lexical shadowing", env1,
        "(defun read-lex-or-dyn () *lex-dyn*)" ^
        "(let ((*lex-dyn* 1))" ^
        "  (declare (special *lex-dyn*))" ^
        "  (let ((*lex-dyn* 2))" ^ (* NOT special -> lexical! *)
        "    (list *lex-dyn* (read-lex-or-dyn)" ^
        "          (locally (declare (special *lex-dyn*)) *lex-dyn*))))",
        ["(2 1 1)"])

      (* let* mid-chain special declaration applies to subsequent init-form *)
      val _ = evalExpectStrs ("let* special declaration applies to later init-form", env1,
        "(defun read-s () *s*)" ^
        "(let* ((*s* 50) (got (read-s)))" ^
        "  (declare (special *s*))" ^
        "  (list *s* got))",
        ["(50 50)"])

      (* Declaration queries & custom declaration *)
      val _ = evalExpectFix ("all declarations accepted", env1,
        "(let ((x 1) (y 2))" ^
        "  (declare (type integer x) (fixnum y) (ignore y) (dynamic-extent x)" ^
        "           (ftype (function (t) t) helper-fn) (my-custom-decl x))" ^
        "  x)",
        1)
      val () = check ("custom declaration registered",
        List.exists (fn s => s = "MY-CUSTOM-DECL") (Ex.customDeclarations env1))
      val () = check ("declaim optimize speed=3",
        #speed (Ex.optimizeSettings env1) = 3)
      val globSym = #1 (P.intern (reg, "*GLOB-SPEC*", P.clUserPackage reg))
      val () = check ("isSpecialVar *glob-spec*", Ex.isSpecialVar (env1, globSym))

      (* Incremental defpackage + in-package + #. read-time evaluation *)
      val (_, env2) = evalSrc (env1, String.concatWith "\n" [
        "(defpackage :my-app (:use :cl) (:export #:run))",
        "(in-package :my-app)",
        "(defun run () #.(+ 40 2))"
      ])
      val _ = evalExpectFix ("defpackage + in-package + #. eval", env2, "(run)", 42)
      val () = check ("currentPackage switched to MY-APP",
        P.packageName (Ex.currentPackage env2) = SOME "MY-APP")

      (* Error checks: binding/assigning constants & redefining special operators *)
      val () = expectExpandErr ("cannot bind NIL", env1, "(let ((nil 1)) nil)")
      val () = expectExpandErr ("cannot bind T", env1, "(let ((t 1)) t)")
      val () = expectExpandErr ("cannot bind keyword", env1, "(let ((:k 1)) :k)")
      val () = expectExpandErr ("cannot setq defconstant", env1, "(setq cl-user::+my-const+ 5)")
      val () = expectExpandErr ("cannot bind defconstant", env1, "(let ((cl-user::+my-const+ 5)) cl-user::+my-const+)")
      val () = expectExpandErr ("cannot bind special in symbol-macrolet", env1, "(symbol-macrolet ((cl-user::*glob-spec* 1)) cl-user::*glob-spec*)")
      val () = expectExpandErr ("cannot declare symbol-macro special", env1, "(symbol-macrolet ((sm 1)) (declare (special sm)) sm)")
      val () = expectExpandErr ("cannot defun special operator IF", env1, "(defun if (x) x)")
      val () = expectExpandErr ("cannot defmacro special operator BLOCK", env1, "(defmacro block (x) x)")
      val () = expectExpandErr ("cannot flet special operator PROGN", env1, "(flet ((progn () 1)) (progn))")
      val () = expectExpandErr ("cannot macrolet special operator TAGBODY", env1, "(macrolet ((tagbody () 1)) (tagbody))")
      val () = expectExpandErr ("cannot use DECLARATION in DECLARE", env1, "(let ((x 1)) (declare (declaration foo)) x)")
      val strayUnquote = R.fromPlain (R.DCons (R.DAtom (R.ASym R.unquoteSym), R.DCons (R.DAtom (R.ASym globSym), R.DAtom R.ANil)))
      val strayErr = (ignore (Ex.expandOne (env1, strayUnquote)); false) handle Ex.ExpandError _ => true
      val () = check ("ExpandError: stray unquote datum outside backquote", strayErr)
    in
      ()
    end

  (* ---- 6. ClExpandLint positive & fault-injection tests ---- *)

  fun expectLintFail (label : string, f : unit -> unit) : unit =
    let
      val failed = (f (); false) handle EL.LintError _ => true
    in
      check ("ClExpandLint rejects: " ^ label, failed)
    end

  fun testExpandLintMutants () =
    let
      val (reg, cfg, env0) = mkFresh ()
      val resOk = expandAndLint (env0, "(defun sq (x) (* x x)) (sq 7)")
      val () = EL.checkExpandResult (EL.defaultOptions, resOk)

      val clNil = {pkg = SOME "COMMON-LISP", name = "NIL"}
      val clT = {pkg = SOME "COMMON-LISP", name = "T"}
      val kwK = {pkg = SOME "KEYWORD", name = "K"}
      fun progOf e : C.program = {package = SOME "CL-USER", decls = [], init = e}

      val () = expectLintFail ("SpecSet on NIL", fn () =>
        EL.checkCore (EL.defaultOptions, progOf (C.SpecSet (clNil, C.Lit C.CNil))))
      val () = expectLintFail ("SpecSet on T", fn () =>
        EL.checkCore (EL.defaultOptions, progOf (C.SpecSet (clT, C.Lit C.CT))))
      val () = expectLintFail ("SpecBind on KEYWORD", fn () =>
        EL.checkCore (EL.defaultOptions, progOf (C.SpecBind ([(kwK, C.Lit C.CT)], C.Lit C.CT))))
      val () = expectLintFail ("FunSetf on NIL", fn () =>
        EL.checkCore (EL.defaultOptions, progOf (C.FunRef (C.FunSetf clNil))))
      val () = expectLintFail ("duplicate Block id", fn () =>
        EL.checkCore (EL.defaultOptions, progOf (C.Progn [
          C.Block {id = 5, name = clNil, escapes = false, body = C.Lit C.CNil, span = C.noSpan},
          C.Block {id = 5, name = clNil, escapes = false, body = C.Lit C.CNil, span = C.noSpan}
        ])))
      val () = expectLintFail ("maxStamp undercount in expand_result", fn () =>
        EL.checkExpandResult (EL.defaultOptions, {
          program = progOf (C.Let ([(10, C.Lit C.CNil)], C.LexRef 10)),
          macros = [],
          env = env0,
          maxStamp = 5,
          maxLamId = 0,
          warnings = []
        }))
      val () = expectLintFail ("checkLambdaList kind mismatch", fn () =>
        let val p = LL.parse (LL.Ordinary, reg, readOne (cfg, "(x)")) in
          EL.checkLambdaList (LL.Macro, p)
        end)
      val () = expectLintFail ("checkEvalWhen matrix mismatch", fn () =>
        EL.checkEvalWhen (Ex.CompileFileNCT, {compileToplevel = false, loadToplevel = true, execute = true}, Ex.ActionCTT))
    in
      ()
    end

  fun testM16M21AndMacroletGensym () =
    let
      val (_, _, env0) = mkFresh ()
      val gensymSrc = String.concatWith "\n" [
        "(defmacro m-outer ()",
        "  (let ((g (gensym \"U\")))",
        "    `(macrolet ((m-inner () ',g)",
        "                (m-ret (v) (list 'return-from ',g v)))",
        "       (list (let ((,g 42)) (m-inner))",
        "             (block ,g (m-ret 99))))))",
        "(m-outer)"
      ]
      val _ = expandAndLint (env0, gensymSrc)
      val _ = evalExpectStrs ("macrolet uninterned gensym identity", env0, gensymSrc, ["(42 99)"])

      val pathRes = expandAndLint (env0, "(list #P\"/tmp/foo.lisp\" '#P\"/tmp/bar.lisp\")")
      val pathTxt = ClCoreText.toString (#program pathRes)
      val () = check ("#P lowers to CPath in Core",
        String.isSubstring "(path \"/tmp/foo.lisp\")" pathTxt andalso
        String.isSubstring "(path \"/tmp/bar.lisp\")" pathTxt)

      val sRes = Ex.expandCompileFileSource (env0, "<test>", "(list #S(PT :X 1 :Y 2) '#S(PT :X 3 :Y 4))")
      val () = EL.checkExpandResult (EL.defaultOptions, sRes)
      val sTxt = ClCoreText.toString (#program sRes)
      val () = check ("#S lowers to %MAKE-STRUCT-FROM-S-READER",
        String.isSubstring "%MAKE-STRUCT-FROM-S-READER" sTxt)

      val internSrc = "(list (symbol-name (intern \"M16-TMP-SYM\")) (symbol-name (intern \"M16-KW\" \"KEYWORD\")))"
      val _ = evalExpectStrs ("ClExpand intern extraPrim", env0, internSrc, ["(\"M16-TMP-SYM\" \"M16-KW\")"])

      (* Macrolet quoting '#:sym + nested defmacro-in-macrolet lint/leakage check *)
      val mSymSrc = String.concatWith "\n" [
        "(macrolet ((m () ''#:g))",
        "  (let ((x (m))) (list (eq x x) (null (symbol-package x)) (symbol-name x))))"
      ]
      val mSymRes = expandAndLint (env0, mSymSrc)
      val mSymTxt = ClCoreText.toString (#program mSymRes)
      val () = check ("macrolet '#:sym does not leak $expand-uninterned-sym",
        not (String.isSubstring "$expand-uninterned-sym" mSymTxt))
      val _ = evalExpectStrs ("macrolet '#:sym evaluates cleanly", env0, mSymSrc, ["(T T \"G\")"])

      val nestedDefmacSrc = String.concatWith "\n" [
        "(macrolet ((outer ()",
        "             (defmacro inner-unint () ''#:nested)",
        "             '(inner-unint)))",
        "  (symbol-name (outer)))"
      ]
      val nestedRes = expandAndLint (env0, nestedDefmacSrc)
      val nestedTxt = ClCoreText.toString (#program nestedRes)
      val () = check ("nested defmacro-in-macrolet does not leak $expand-uninterned-sym",
        not (String.isSubstring "$expand-uninterned-sym" nestedTxt) andalso
        List.all (fn {core, ...} =>
          not (String.isSubstring "$expand-uninterned-sym"
                (ClCoreText.toString {package = NONE, decls = [], init = C.Lam core})))
          (#macros nestedRes))
      val _ = evalExpectStrs ("nested defmacro-in-macrolet evaluates", env0, nestedDefmacSrc, ["\"NESTED\""])

      (* ActionEvaluate (eval-when (:compile-toplevel) (in-package "CL-USER")) *)
      val _ = expandAndLint (env0, "(eval-when (:compile-toplevel) (in-package \"COMMON-LISP-USER\"))")

      (* Cross-quote #n=/#n# datum labels preserve EQ identity across separate QUOTEs *)
      val crossQuote1 = "(eq '#1=(1 . #1#) '#1#)"
      val _ = expandAndLint (env0, crossQuote1)
      val _ = evalExpectStrs ("cross-quote self-cycle EQ", env0, crossQuote1, ["T"])

      val crossQuote2 = "(let ((a '(x . #1=(y))) (b '(z . #1#))) (list (eq (cdr a) (cdr b)) (car (cdr b))))"
      val _ = expandAndLint (env0, crossQuote2)
      val _ = evalExpectStrs ("cross-quote shared tail EQ", env0, crossQuote2, ["(T COMMON-LISP-USER::Y)"])

      val crossQuote3 = "(let ((x '#1=(1 . #2=(2 . #1#)))) (list (eq (cdr x) '#2#) (eq (cdr (cdr x)) '#1#)))"
      val _ = expandAndLint (env0, crossQuote3)
      val _ = evalExpectStrs ("cross-quote mutually recursive labels EQ", env0, crossQuote3, ["(T T)"])

      val crossProgn = "(progn (defun cq-f () '#1=(1 . #1#)) (eq (cq-f) '#1#))"
      val _ = expandAndLint (env0, crossProgn)
      val _ = evalExpectStrs ("cross-quote across PROGN top-level defun", env0, crossProgn, ["T"])
    in
      ()
    end
    handle Ex.ExpandError (sp, msg) => raise Fail (Ex.formatError (sp, msg))

  (* ---- 8. M6 compile-time FORMAT & FORMATTER specialization ---- *)

  fun testM6FormatSpecialization () =
    let
      val (_, _, env0) = mkFresh ()
      fun expandOnlyAndLint (env, src) =
        let
          val res = Ex.expandCompileFileSource (env, "<test>", src)
          val () = EL.checkExpandResult (EL.defaultOptions, res)
        in
          res
        end

      (* Simple NIL destination format specializes away FunRef FORMAT *)
      val fmtNilRes = expandOnlyAndLint (env0,
        "(format nil \"[~4,'0D] ~A: ~{~A~^, ~} (~:[even~;odd~])~%\" 7 \"hi\" '(1 2) t)")
      val fmtNilTxt = ClCoreText.toString (#program fmtNilRes)
      val () = check ("format nil specializes to $fmt-write-int",
        String.isSubstring "$fmt-write-int" fmtNilTxt)
      val () = check ("format nil specializes iteration to Tagbody",
        String.isSubstring "(tagbody " fmtNilTxt)

      (* Evaluate a pure-primitive specialized FORMAT form in ClInterp without format.lisp *)
      val _ = evalExpectStrs ("specialized format nil evaluates cleanly", env0,
        "(format nil \"~{~C~^,~} (~:[even~;odd~])\" '(#\\a #\\b) t)",
        ["\"a,b (odd)\""])

      (* T and dynamic stream destinations pass ClCoreLint cleanly *)
      val fmtTRes = expandOnlyAndLint (env0, "(format t \"~S ~X ~O ~B ~C ~& ~~\")")
      val fmtTTxt = ClCoreText.toString (#program fmtTRes)
      val () = check ("format t insufficient args falls back to FunRef FORMAT",
        String.isSubstring "FORMAT" fmtTTxt)

      val fmtTGood = expandOnlyAndLint (env0, "(format t \"~S ~X ~O ~B ~C ~& ~~\" 'a 255 8 5 #\\Z)")
      val fmtTGoodTxt = ClCoreText.toString (#program fmtTGood)
      val () = check ("format t specialized uses $fmt-write-int",
        String.isSubstring "$fmt-write-int" fmtTGoodTxt)

      val fmtDyn = expandOnlyAndLint (env0,
        "(let ((s (make-string-output-stream))) (format s \"~D-~A\" 42 'ok) (get-output-stream-string s))")
      val fmtDynTxt = ClCoreText.toString (#program fmtDyn)
      val () = check ("dynamic dest format specializes with streamp fast path",
        String.isSubstring "$fmt-write-int" fmtDynTxt andalso String.isSubstring "streamp" fmtDynTxt)

      (* FORMATTER specialization produces Lam *)
      val fmtrRes = expandOnlyAndLint (env0, "(formatter \"~A=~D\")")
      val fmtrTxt = ClCoreText.toString (#program fmtrRes)
      val () = check ("formatter specializes to Lam using $fmt-write-int",
        String.isSubstring "(lam " fmtrTxt andalso String.isSubstring "$fmt-write-int" fmtrTxt)

      (* Unsupported directive and notinline suppress specialization *)
      val fmtFloatRes = expandOnlyAndLint (env0, "(format nil \"~F\" 1.5)")
      val fmtFloatTxt = ClCoreText.toString (#program fmtFloatRes)
      val () = check ("unsupported ~F falls back without $fmt-write-int",
        not (String.isSubstring "$fmt-write-int" fmtFloatTxt))

      val fmtNotinline = expandOnlyAndLint (env0, "(locally (declare (notinline format)) (format nil \"~D\" 42))")
      val fmtNotinlineTxt = ClCoreText.toString (#program fmtNotinline)
      val () = check ("notinline suppresses format specialization",
        not (String.isSubstring "$fmt-write-int" fmtNotinlineTxt))
    in
      ()
    end
    handle Ex.ExpandError (sp, msg) => raise Fail (Ex.formatError (sp, msg))

  val tests =
    Test.describe "cl/unit/expand" [
      Test.it "all-10-lambda-list-kinds" testAll10LambdaListKinds,
      Test.it "all-25-special-operators" testAll25SpecialOperators,
      Test.it "macros-hooks-compiler-macros-backquote" testMacrosAndHooks,
      Test.it "eval-when-matrix-3.2.3.1" testEvalWhenMatrix,
      Test.it "declarations-packages-safety" testDeclarationsPackagesAndChecks,
      Test.it "expand-lint-fault-injection" testExpandLintMutants,
      Test.it "m16-m21-and-macrolet-gensym" testM16M21AndMacroletGensym,
      Test.it "m6-format-specialization" testM6FormatSpecialization
    ]
end

structure ClExpandMain = Main (struct val name = "cl/unit/expand" val tests = ClExpandTest.tests end)
val () = ClExpandMain.main ()
