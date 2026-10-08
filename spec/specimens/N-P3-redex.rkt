#lang racket
;; =====================================================================
;; N-P3-redex.rkt -- specimen N of The Definition of Standard ML (Revised)
;; in PLT Redex (P3, rewriting; here mostly define-judgment-form).
;; TEXT ONLY: not run (racket/redex not installed on this machine).
;;
;; Reading guide
;;   ;; [n]     the clause(s) that encode the book's rule (n)
;;   ;; [n-p]   a clause the EXCEPTION CONVENTION of 6.7 makes explicit
;;             (premise i yields a packet p: so does the conclusion)
;;   ;; [eng]   engine text the book does not have: constraints, mgu,
;;             substitution, the fresh-name supply, lookups
;;   ;; ?       Redex syntax I am not certain of
;;
;; Design (the choices, so the measure can count them):
;;   * Static judgements are define-judgment-form with #:mode (… I I O O):
;;     inputs C and phrase, outputs the type and a constraint set Cs.
;;     The book's "same tau in two premises" becomes a constraint; rule 2's
;;     sigma > tau instantiates with fresh unification variables (uv n);
;;     rule 15 solves (mgu) before Clos.  This is the H1 reading
;;     "2.instantiate / 15.close" written into the rules.
;;   * Dynamic judgements are define-judgment-form with the state s and the
;;     packet result threaded EXPLICITLY (mode I I I O O): the book's two
;;     conventions of 6.7 are expanded by hand (count in measure-P3.md).
;;     A reduction-relation would be the Redex-native alternative; it is a
;;     small-step semantics over evaluation contexts, so none of rules
;;     90-154 would survive as written.  The judgment form is the faithful
;;     encoding; see the note at the end.
;;   * Fresh names: no `fresh` clause exists in define-judgment-form (only in
;;     reduction-relation).  Static uv's and tynames are a Racket counter in
;;     an unquoted `where` (impure, as let-poly.rkt's variable-not-in is
;;     impure w.r.t. the continuation); dynamic addresses and exception
;;     names are PURE: `a notin Dom(mem of s)` is a metafunction on s.
;; =====================================================================

(require redex/reduction-semantics redex/pict racket/set)

;; ---------------------------------------------------------------------
;; 2  Syntax (Figures 2-4, 6-8) and the semantic objects (Figures 10, 13)
;; ---------------------------------------------------------------------
(define-language SML-N
  ;; 2.4 identifier classes
  (vid tycon strid funid ::= variable-not-otherwise-mentioned)
  (lab       ::= variable-not-otherwise-mentioned natural)
  (tyvar     ::= (tv variable-not-otherwise-mentioned))       ; 'a is (tv a)
  (longvid   ::= vid (strid · longvid))                       ; strid.vid
  (longtycon ::= tycon (strid · longtycon))
  (longstrid ::= strid (strid · longstrid))
  (scon      ::= integer string)
  ;; Figure 2/4
  (atexp   ::= scon longvid (op longvid) (rec exprow) (rec) (let dec in exp end) (paren exp))
  (exprow  ::= (row lab exp) (row lab exp exprow))            ; lab = exp <, exprow>
  (exp     ::= atexp (app exp atexp) (handle exp match) (raise exp) (fn match))
  (match   ::= mrule (bar mrule match))                       ; mrule <| match>
  (mrule   ::= (pat => exp))
  (dec     ::= (val tyvarseq valbind) (datatype datbind) (exception exbind) (seq dec dec) (empty))
  (valbind ::= (pat = exp) (pat = exp and valbind) (rec valbind))
  (datbind ::= (tyvarseq tycon = conbind) (tyvarseq tycon = conbind and datbind))
  (conbind ::= vid (vid of ty) (vid bar conbind) (vid of ty bar conbind))
  (exbind  ::= vid (vid of ty) (vid and exbind) (vid of ty and exbind))
  ;; Figure 3  (`_` and `...` are Redex's; the book's are `wild` and `dots`)
  (atpat   ::= wild scon longvid (op longvid) (rec patrow) (rec) (paren pat))
  (patrow  ::= dots (prow lab pat) (prow lab pat patrow))
  (pat     ::= atpat (con longvid atpat) (pat : ty) (vid as pat) (vid : ty as pat))
  (ty      ::= tyvar (tyseq longtycon) (ty -> ty) (paren ty))
  (tyseq   ::= (ty ...))                                      ; the book's ty1 ... tyk
  (tyvarseq ::= (tyvar ...))
  ;; Figure 6-8, the Modules slice
  (strexp  ::= (struct strdec end) longstrid (strexp : sigexp) (fapp funid strexp))
  (strdec  ::= dec (structure strbind) (seq strdec strdec) (empty))
  (strbind ::= (strid = strexp) (strid = strexp and strbind))
  (sigexp  ::= (sigexp-of Σ))         ; sigexp elaboration is outside N: the result is carried
  (funbind ::= (funid (strid : sigexp) = strexp) (funid (strid : sigexp) = strexp and funbind))
  (topdec  ::= strdec (functor funbind) (seq topdec topdec))
  ;; derived forms (Appendix A), as source syntax to be desugared
  (exp     ::= .... (case exp of match) (if exp then exp else exp) (e-seq exp exp)
               (infix exp vid exp))
  (atexp   ::= .... (tuple exp exp exp ...))
  (atpat   ::= .... (ptuple pat pat pat ...))
  (dec     ::= .... (fun tyvarseq vid atpat = exp))           ; one clause, one argument (N)
  ;; ---- Figure 10, static objects
  (t   ::= (tn natural))                                      ; TyName
  (α   ::= tyvar (uv natural))                                ; TyVar, and [eng] unification variables
  (τ   ::= α (rec-τ (lab τ) ...) (τ -> τ) (con (τ ...) t))     ; the row is a sequence of pairs
  (σ   ::= (∀ (α ...) τ))
  (θ   ::= (Λ (tyvar ...) τ))
  (is  ::= v c e)
  (VE  ::= ((vid (σ is)) ...))
  (TE  ::= ((tycon (θ VE)) ...))
  (SE  ::= ((strid E) ...))
  (E   ::= (env SE TE VE))
  (T   ::= (t ...))
  (U   ::= (tyvar ...))
  (C   ::= (ctx T U E))
  (Σ   ::= (sig T E))
  (Φ   ::= (funsig T E Σ))
  (F   ::= ((funid Φ) ...))
  (B   ::= (basis T F E))                                     ; G is not needed in N
  (Cs  ::= ((τ = τ) ...))                                     ; [eng] constraints
  (S   ::= (((uv natural) τ) ...))                            ; [eng] a substitution
  (ρ   ::= (rec-τ (lab τ) ...))
  ;; ---- Figure 13, dynamic objects
  (a   ::= (addr natural))
  (en  ::= (en natural) Match Bind)
  (b   ::= = + - * < print toString ^ not length)             ; BasVal
  (sv  ::= scon)
  (v   ::= sv b (convid vid) (conv vid v) en (exv en v) a (rec-v (lab v) ...) (clos match DE VEd) ref :=)
  (p   ::= (pack v))                                          ; [e], e an ExVal
  (r   ::= v p)                                               ; the book's v/p
  (VEd ::= ((vid (v is)) ...))
  (TEd ::= ((tycon VEd) ...))
  (SEd ::= ((strid DE) ...))
  (DE  ::= (denv SEd TEd VEd))
  (mem ::= ((a v) ...))
  (ens ::= (en ...))
  (s   ::= (state mem ens))
  (vf  ::= VEd FAIL)                                          ; the book's VE/FAIL
  (I   ::= (inter IE TEd VEd))
  (IE  ::= ((strid I) ...))
  (FC  ::= (funclos strid I strexp DB))
  (DF  ::= ((funid FC) ...))
  (DB  ::= (dbasis DF DE)))

;; ---------------------------------------------------------------------
;; Appendix A: derived forms as a metafunction (applied before elaboration)
;; ---------------------------------------------------------------------
(define-metafunction SML-N
  desugar : any -> any
  ;; [A] Figure 15/17
  [(desugar (case exp of match))        (desugar (app (paren (fn match)) (paren exp)))]
  [(desugar (if exp_1 then exp_2 else exp_3))
   (desugar (case exp_1 of (bar ((convid true) => exp_2) ((convid false) => exp_3))))]
  [(desugar (e-seq exp_1 exp_2))        (desugar (case exp_1 of (wild => exp_2)))]
  [(desugar (tuple exp_1 exp_2 ...))    (rec (desugar (numbered-row 1 (exp_1 exp_2 ...))))]
  [(desugar (ptuple pat_1 pat_2 ...))   (rec (desugar (numbered-prow 1 (pat_1 pat_2 ...))))]
  [(desugar (infix exp_1 vid exp_2))    (desugar (app vid (tuple exp_1 exp_2)))]   ; 2.6
  [(desugar (fun tyvarseq vid atpat = exp))
   (desugar (val tyvarseq (rec (vid = (fn (atpat => exp))))))]                      ; Fig. 17, n = 1
  [(desugar (op longvid))               longvid]
  [(desugar (any_1 ...))                ((desugar any_1) ...)]
  [(desugar any)                        any])
(define-metafunction SML-N
  numbered-row : natural (exp ...) -> exprow
  [(numbered-row natural (exp))         (row natural exp)]
  [(numbered-row natural (exp_1 exp_2 ...))
   (row natural exp_1 (numbered-row ,(add1 (term natural)) (exp_2 ...)))])
(define-metafunction SML-N
  numbered-prow : natural (pat ...) -> patrow
  [(numbered-prow natural (pat))        (prow natural pat)]
  [(numbered-prow natural (pat_1 pat_2 ...))
   (prow natural pat_1 (numbered-prow ,(add1 (term natural)) (pat_2 ...)))])

;; ---------------------------------------------------------------------
;; [eng] The fresh-name supply (static): Racket counters.  There is no
;; `fresh` in define-judgment-form; `variable-not-in` needs a term that
;; contains every name chosen so far, which two sibling premises do not
;; share (let-poly.rkt threads a continuation for exactly this reason).
;; ---------------------------------------------------------------------
(define uv-counter 0)
(define (fresh-uv) (set! uv-counter (add1 uv-counter)) (term (uv ,uv-counter)))
(define tn-counter 100)                         ; 0..99 are the initial basis
(define (fresh-tn) (set! tn-counter (add1 tn-counter)) (term (tn ,tn-counter)))
;; σ > τ  (4.5): instantiate the bound variables with fresh uv's.  A Racket
;; function, not a metafunction: metafunction results are cached.
(define (inst σ)
  (match σ
    [`(∀ ,αs ,τ)
     (for/fold ([τ τ]) ([α αs]) (term (subst-τ ,τ ,α ,(fresh-uv))))]))

;; ---------------------------------------------------------------------
;; 4.3 - 4.9  Operations on static objects (metafunctions).  Those marked
;; [builtin] are given by a clause schema only; the book has them in prose.
;; ---------------------------------------------------------------------
(define-metafunction SML-N
  type-of-scon : scon -> τ                                   ; 4.1
  [(type-of-scon integer) (con () (tn 0))]                   ; int
  [(type-of-scon string)  (con () (tn 1))])                  ; string
(define-metafunction SML-N
  C-vid : C longvid -> (σ is) or #f                          ; C(longvid), 4.3  [builtin]
  [(C-vid (ctx T U (env SE TE ((vid_0 any_0) ... (vid (σ is)) (vid_1 any_1) ...))) vid) (σ is)
   (side-condition (not (member (term vid) (term (vid_0 ...)))))]
  [(C-vid (ctx T U (env ((strid_0 any_0) ... (strid E) (strid_1 any_1) ...) TE VE)) (strid · longvid))
   (C-vid (ctx T U E) longvid)]
  [(C-vid C longvid) #f])
(define-metafunction SML-N
  C-tycon : C longtycon -> (θ VE) or #f                       ; C(longtycon)  [builtin]
  [(C-tycon (ctx T U (env SE ((tycon_0 any_0) ... (tycon (θ VE)) any_1 ...) VE_1)) tycon) (θ VE)
   (side-condition (not (member (term tycon) (term (tycon_0 ...)))))]
  [(C-tycon (ctx T U (env ((strid_0 any_0) ... (strid E) any_1 ...) TE VE)) (strid · longtycon))
   (C-tycon (ctx T U E) longtycon)]
  [(C-tycon C longtycon) #f])
(define-metafunction SML-N
  in-Dom-C : vid C -> boolean
  [(in-Dom-C vid C) ,(and (term (C-vid C vid)) #t)])
(define-metafunction SML-N T-of : C -> T [(T-of (ctx T U E)) T])
(define-metafunction SML-N U-of : C -> U [(U-of (ctx T U E)) U])
(define-metafunction SML-N E-of : C -> E [(E-of (ctx T U E)) E])
(define-metafunction SML-N
  C+VE : C VE -> C                                            ; C + VE
  [(C+VE (ctx T U (env SE TE VE_1)) VE_2) (ctx T U (env SE TE (VE+ VE_1 VE_2)))])
(define-metafunction SML-N
  C+U : C U -> C
  [(C+U (ctx T (tyvar_1 ...) E) (tyvar_2 ...)) (ctx T (tyvar_1 ... tyvar_2 ...) E)])
(define-metafunction SML-N
  C⊕E : C E -> C                                              ; C (+) E : T of C grows by tynames E
  [(C⊕E (ctx T U E_1) E_2) (ctx (T∪ T (tynames-E E_2)) U (E+ E_1 E_2))])
(define-metafunction SML-N
  C⊕TE : C TE -> C
  [(C⊕TE (ctx T U (env SE TE_1 VE)) TE_2) (ctx (T∪ T (tynames-TE TE_2)) U (env SE (TE+ TE_1 TE_2) VE))])
(define-metafunction SML-N
  E+ : E E -> E                                               ; E1 + E2, right-biased
  [(E+ (env SE_1 TE_1 VE_1) (env SE_2 TE_2 VE_2)) (env (SE+ SE_1 SE_2) (TE+ TE_1 TE_2) (VE+ VE_1 VE_2))])
(define-metafunction SML-N
  VE+ : VE VE -> VE                                           ; finite-map override  [builtin]
  [(VE+ ((vid_1 any_1) ...) ((vid_2 any_2) ...))
   ,(let ([m (for/fold ([h (hash)]) ([k (term (vid_1 ... vid_2 ...))] [x (term (any_1 ... any_2 ...))]) (hash-set h k x))])
      (for/list ([(k x) (in-hash m)]) (list k x)))])
(define-metafunction SML-N TE+ : TE TE -> TE [(TE+ TE_1 TE_2) ,(term (VE+ ,(term TE_1) ,(term TE_2)))]) ; ? reuses VE+
(define-metafunction SML-N SE+ : SE SE -> SE [(SE+ SE_1 SE_2) ,(term (VE+ ,(term SE_1) ,(term SE_2)))]) ; ?
(define-metafunction SML-N T∪ : T T -> T [(T∪ (t_1 ...) (t_2 ...)) ,(remove-duplicates (term (t_1 ... t_2 ...)))])
(define-metafunction SML-N
  ⊆ : (any ...) (any ...) -> boolean
  [(⊆ (any_1 ...) (any_2 ...)) ,(subset? (list->set (term (any_1 ...))) (list->set (term (any_2 ...))))])
(define-metafunction SML-N
  disjoint : (any ...) (any ...) -> boolean
  [(disjoint (any_1 ...) (any_2 ...)) ,(set-empty? (set-intersect (list->set (term (any_1 ...))) (list->set (term (any_2 ...)))))])
(define-metafunction SML-N
  set- : (any ...) (any ...) -> (any ...)
  [(set- (any_1 ...) (any_2 ...)) ,(set->list (set-subtract (list->set (term (any_1 ...))) (list->set (term (any_2 ...)))))])
(define-metafunction SML-N ∪ : Cs Cs -> Cs [(∪ (any_1 ...) (any_2 ...)) (any_1 ... any_2 ...)])
;; 4.2 tyvars / tynames  [builtin]: structural recursion over τ, VE, E, C
(define-metafunction SML-N
  tyvars-τ : τ -> (α ...)
  [(tyvars-τ α) (α)]
  [(tyvars-τ (rec-τ (lab τ) ...)) ,(apply append (term ((tyvars-τ τ) ...)))]
  [(tyvars-τ (τ_1 -> τ_2)) ,(append (term (tyvars-τ τ_1)) (term (tyvars-τ τ_2)))]
  [(tyvars-τ (con (τ ...) t)) ,(apply append (term ((tyvars-τ τ) ...)))])
(define-metafunction SML-N
  tyvars-VE : VE -> (α ...)
  [(tyvars-VE ((vid ((∀ (α ...) τ) is)) ...)) ,(apply append (term ((set- (tyvars-τ τ) (α ...)) ...)))])
(define-metafunction SML-N
  tyvars-C : C -> (α ...)                                     ; tyvars C = U of C ∪ tyvars (E of C)
  [(tyvars-C (ctx T (tyvar ...) E)) ,(append (term (tyvar ...)) (term (tyvars-E E)))])
(define-metafunction SML-N
  tyvars-E : E -> (α ...)
  [(tyvars-E (env ((strid E) ...) TE VE)) ,(apply append (term (tyvars-VE VE)) (term ((tyvars-E E) ...)))])
(define-metafunction SML-N
  tynames-τ : τ -> T
  [(tynames-τ α) ()]
  [(tynames-τ (rec-τ (lab τ) ...)) ,(apply append (term ((tynames-τ τ) ...)))]
  [(tynames-τ (τ_1 -> τ_2)) ,(append (term (tynames-τ τ_1)) (term (tynames-τ τ_2)))]
  [(tynames-τ (con (τ ...) t)) ,(cons (term t) (apply append (term ((tynames-τ τ) ...))))])
(define-metafunction SML-N
  tynames-VE : VE -> T
  [(tynames-VE ((vid ((∀ (α ...) τ) is)) ...)) ,(apply append (term ((tynames-τ τ) ...)))])
(define-metafunction SML-N
  tynames-TE : TE -> T
  [(tynames-TE ((tycon ((Λ (tyvar ...) τ) VE)) ...)) ,(apply append (term ((tynames-τ τ) ...)))])
(define-metafunction SML-N
  tynames-E : E -> T
  [(tynames-E (env ((strid E) ...) TE VE))
   ,(apply append (term (tynames-TE TE)) (term (tynames-VE VE)) (term ((tynames-E E) ...)))])
(define-metafunction SML-N
  subst-τ : τ α τ -> τ                                        ; τ{α := τ'}  [builtin]
  [(subst-τ α α τ) τ]
  [(subst-τ α_1 α τ) α_1]
  [(subst-τ (rec-τ (lab τ_1) ...) α τ) (rec-τ (lab (subst-τ τ_1 α τ)) ...)]
  [(subst-τ (τ_1 -> τ_2) α τ) ((subst-τ τ_1 α τ) -> (subst-τ τ_2 α τ))]
  [(subst-τ (con (τ_1 ...) t) α τ) (con ((subst-τ τ_1 α τ) ...) t)])
(define-metafunction SML-N
  type-app : (τ ...) θ -> τ                                   ; τ^(k) θ, 4.4
  [(type-app () (Λ () τ)) τ]
  [(type-app (τ_1 τ_2 ...) (Λ (tyvar_1 tyvar_2 ...) τ)) (type-app (τ_2 ...) (Λ (tyvar_2 ...) (subst-τ τ tyvar_1 τ_1)))])
(define-metafunction SML-N
  arity : t -> natural                                        ; [builtin] a table
  [(arity (tn 0)) 0] [(arity (tn 1)) 0] [(arity (tn 2)) 0] [(arity (tn 3)) 1] [(arity (tn 4)) 1] [(arity (tn 5)) 0]
  [(arity t) ,(hash-ref arity-table (term t))])
(define arity-table (make-hash))                              ; filled by rule 28's skeleton
(define-metafunction SML-N
  maximise-equality : TE -> TE                                ; 4.9  [builtin]: the fixpoint is not written here
  [(maximise-equality TE) TE])
(define-metafunction SML-N
  nonexpansive : valbind -> boolean                           ; 4.7  [builtin]
  [(nonexpansive (pat = exp)) (nonexp-exp exp)]
  [(nonexpansive (pat = exp and valbind)) ,(and (term (nonexp-exp exp)) (term (nonexpansive valbind)))]
  [(nonexpansive (rec valbind)) (nonexpansive valbind)])
(define-metafunction SML-N
  nonexp-exp : exp -> boolean
  [(nonexp-exp scon) #t] [(nonexp-exp longvid) #t] [(nonexp-exp (fn match)) #t]
  [(nonexp-exp (paren exp)) (nonexp-exp exp)]
  [(nonexp-exp (app longvid atexp)) (nonexp-exp atexp)]       ; constructor application: approximated
  [(nonexp-exp (rec (row lab exp))) (nonexp-exp exp)]
  [(nonexp-exp (rec (row lab exp exprow))) ,(and (term (nonexp-exp exp)) (term (nonexp-exp (rec exprow))))]
  [(nonexp-exp exp) #f])
;; 4.8  Clos_{C,valbind} VE, with the value restriction; the substitution S is
;; applied first (the book's VE is already solved; ours is not until here)
(define-metafunction SML-N
  Clos : C valbind VE S -> VE
  [(Clos C valbind VE S) (Clos-ve (tyvars-C (apply-S-C S C)) (apply-S-VE S VE))
   (side-condition (term (nonexpansive valbind)))]
  [(Clos C valbind VE S) (apply-S-VE S VE)])
(define-metafunction SML-N
  Clos-ve : (α ...) VE -> VE                                  ; Clos VE relative to a set of tyvars
  [(Clos-ve (α_C ...) ((vid ((∀ () τ) is)) ...))
   ((vid ((∀ (set- (tyvars-τ τ) (α_C ...)) τ) is)) ...)])
(define-metafunction SML-N
  tyvars-seq : tyvarseq -> U
  [(tyvars-seq (tyvar ...)) (tyvar ...)])
(define-metafunction SML-N
  mono-VE : (vid ...) -> VE                                   ; [eng] rule 26's guessed VE
  [(mono-VE (vid ...)) ((vid ((∀ () ,(fresh-uv)) v)) ...)])
(define-metafunction SML-N
  bound-vids : valbind -> (vid ...)                           ; [builtin]
  [(bound-vids (pat = exp)) (pat-vids pat)]
  [(bound-vids (pat = exp and valbind)) ,(append (term (pat-vids pat)) (term (bound-vids valbind)))]
  [(bound-vids (rec valbind)) (bound-vids valbind)])
(define-metafunction SML-N
  pat-vids : pat -> (vid ...)
  [(pat-vids vid) (vid)] [(pat-vids (vid as pat)) ,(cons (term vid) (term (pat-vids pat)))]
  [(pat-vids (vid : ty as pat)) ,(cons (term vid) (term (pat-vids pat)))]
  [(pat-vids (con longvid atpat)) (pat-vids atpat)] [(pat-vids (pat : ty)) (pat-vids pat)]
  [(pat-vids (paren pat)) (pat-vids pat)] [(pat-vids any) ()])
(define-metafunction SML-N
  eq-VE : VE VE -> Cs                                         ; [eng] rule 26: guessed = found
  [(eq-VE ((vid ((∀ () τ_1) is_1)) ...) VE_2) ((τ_1 = (lookup-mono VE_2 vid)) ...)])
(define-metafunction SML-N
  lookup-mono : VE vid -> τ
  [(lookup-mono ((vid_0 any_0) ... (vid ((∀ () τ) is)) any_1 ...) vid) τ])
;; 5.x signature instantiation Σ ≥ E' ≺ E, functor instance: [builtin]
(define-metafunction SML-N
  sig-match : Σ E -> E or #f                                  ; returns E' with Σ ≥ E' < E
  [(sig-match (sig T E_Σ) E) ,(sig-match/racket (term T) (term E_Σ) (term E))])
(define (sig-match/racket T EΣ E) (error "builtin: realisation + enrichment (5.12)"))
(define-metafunction SML-N
  fun-match : T E E -> S or #f                                ; the realisation phi with Supp phi ⊆ T, E ≻ phi(E_F)
  [(fun-match T E_F E) ,(fun-match/racket (term T) (term E_F) (term E))])
(define (fun-match/racket T EF E) (error "builtin: functor instantiation (5.13)"))
(define-metafunction SML-N
  apply-real-E : S E -> E                                     ; [builtin]
  [(apply-real-E S E) E])
(define-metafunction SML-N
  rename-tn : (t ...) E -> (T E)                              ; rule 54: fresh T' (impure counter)
  [(rename-tn () E) (() E)]
  [(rename-tn (t_1 t_2 ...) E)
   ((t_f t_r ...) E_r)
   (where t_f ,(fresh-tn))
   (where ((t_r ...) E_r) (rename-tn (t_2 ...) (rename-tn-E t_1 t_f E)))])
(define-metafunction SML-N
  rename-tn-E : t t E -> E                                    ; [builtin]
  [(rename-tn-E t_1 t_2 any) ,(let loop ([x (term any)]) (cond [(equal? x (term t_1)) (term t_2)] [(pair? x) (map loop x)] [else x]))])
(define-metafunction SML-N
  tyname-skeleton : C datbind -> TE                           ; [eng] rule 17's pre-pass: t notin T of C, by the counter
  [(tyname-skeleton C ((tyvar ...) tycon = conbind))
   ((tycon ((Λ (tyvar ...) (con (tyvar ...) t_f)) ())))
   (where t_f ,(fresh-tn))
   (side-condition (hash-set! arity-table (term t_f) (length (term (tyvar ...)))))]
  [(tyname-skeleton C ((tyvar ...) tycon = conbind and datbind))
   ((tycon ((Λ (tyvar ...) (con (tyvar ...) t_f)) ())) (tycon_r any_r) ...)
   (where t_f ,(fresh-tn))
   (side-condition (hash-set! arity-table (term t_f) (length (term (tyvar ...)))))
   (where ((tycon_r any_r) ...) (tyname-skeleton C datbind))])
(define-metafunction SML-N
  ran-tynames : TE -> T
  [(ran-tynames ((tycon ((Λ (tyvar ...) (con (τ ...) t)) VE)) ...)) (t ...)])
(define-metafunction SML-N
  all-notin : T T -> boolean
  [(all-notin T_1 T_2) (disjoint T_1 T_2)])

;; ---------------------------------------------------------------------
;; [eng] Unification, as let-poly.rkt does it (Baader-Snyder rules), over
;; our τ: decomposition for ->, con (same t), rec-τ (same labels); variable
;; elimination for (uv n).  TyVars (tv a) are rigid.
;; ---------------------------------------------------------------------
(define-judgment-form SML-N
  #:mode (unify I O)
  #:contract (unify Cs S)
  [(uh Cs S) ---------------- (unify Cs S)])
(define-judgment-form SML-N
  #:mode (uh I O)
  #:contract (uh Cs S)
  [---------- "u-done"
   (uh () ())]
  [(uh ((τ_1 = τ_2) ...) S) ------------------------------------------ "u-refl"
   (uh ((τ = τ) (τ_1 = τ_2) ...) S)]
  [(uh (((uv natural) = τ) any ...) S) ------------------------------- "u-orient"
   (uh ((τ = (uv natural)) any ...) S) (side-condition (not (redex-match? SML-N (uv natural_2) (term τ))))]  ; ?
  [(uh ((τ_1 = τ_3) (τ_2 = τ_4) any ...) S) -------------------------- "u-arrow"
   (uh (((τ_1 -> τ_2) = (τ_3 -> τ_4)) any ...) S)]
  [(uh ((τ_1 = τ_2) ... any ...) S) ---------------------------------- "u-con"
   (uh (((con (τ_1 ...) t) = (con (τ_2 ...) t)) any ...) S)]
  [(uh ((τ_1 = τ_2) ... any ...) S) ---------------------------------- "u-rec"
   (uh (((rec-τ (lab τ_1) ...) = (rec-τ (lab τ_2) ...)) any ...) S)]   ; same labels, same order (sorted rows)
  [(side-condition (not (member (term (uv natural)) (term (tyvars-τ τ)))))
   (uh (elim-Cs (uv natural) τ (any ...)) S_1)
   ------------------------------------------------------------------ "u-elim"
   (uh (((uv natural) = τ) any ...) (((uv natural) (apply-S-τ S_1 τ)) ,@(term S_1)))])   ; ?
(define-metafunction SML-N
  elim-Cs : α τ Cs -> Cs
  [(elim-Cs α τ ((τ_1 = τ_2) ...)) (((subst-τ τ_1 α τ) = (subst-τ τ_2 α τ)) ...)])
(define-metafunction SML-N
  apply-S-τ : S τ -> τ
  [(apply-S-τ () τ) τ]
  [(apply-S-τ ((α τ_1) any ...) τ) (apply-S-τ (any ...) (subst-τ τ α τ_1))])
(define-metafunction SML-N
  apply-S-VE : S VE -> VE
  [(apply-S-VE S ((vid ((∀ (α ...) τ) is)) ...)) ((vid ((∀ (α ...) (apply-S-τ S τ)) is)) ...)])
(define-metafunction SML-N
  apply-S-C : S C -> C
  [(apply-S-C S (ctx T U (env SE TE VE))) (ctx T U (env SE TE (apply-S-VE S VE)))])   ; SE not descended: [builtin]
(define-metafunction SML-N
  mgu : Cs -> S or #f
  [(mgu Cs) S (judgment-holds (unify Cs S))]
  [(mgu Cs) #f])

;; =====================================================================
;; 4.10  Inference rules of the static semantics for the Core
;;       Every judgement carries one extra output Cs (the constraints).
;; =====================================================================
(define-judgment-form SML-N
  #:mode (⊢atexp I I O O)
  #:contract (⊢atexp C atexp τ Cs)
  ;; [1]
  [-------------------------------------------- "1"
   (⊢atexp C scon (type-of-scon scon) ())]
  ;; [2]  C(longvid) = (σ, is)   σ > τ
  [(where (σ is) (C-vid C longvid))
   (where τ ,(inst (term σ)))
   -------------------------------------------- "2"
   (⊢atexp C longvid τ ())]
  ;; [3]  <C ⊢ exprow ⇒ ρ>
  [(⊢exprow C exprow ρ Cs)
   -------------------------------------------- "3"
   (⊢atexp C (rec exprow) ρ Cs)]
  [-------------------------------------------- "3'"
   (⊢atexp C (rec) (rec-τ) ())]
  ;; [4]  C ⊢ dec ⇒ E   C ⊕ E ⊢ exp ⇒ τ   tynames τ ⊆ T of C
  [(⊢dec C dec E Cs_1)
   (⊢exp (C⊕E C E) exp τ Cs_2)
   (side-condition (⊆ (tynames-τ τ) (T-of C)))
   -------------------------------------------- "4"
   (⊢atexp C (let dec in exp end) τ (∪ Cs_1 Cs_2))]
  ;; [5]
  [(⊢exp C exp τ Cs)
   -------------------------------------------- "5"
   (⊢atexp C (paren exp) τ Cs)])

(define-judgment-form SML-N
  #:mode (⊢exprow I I O O)
  #:contract (⊢exprow C exprow ρ Cs)
  ;; [6]  C ⊢ exp ⇒ τ   <C ⊢ exprow ⇒ ρ>
  [(⊢exp C exp τ Cs)
   -------------------------------------------- "6"
   (⊢exprow C (row lab exp) (rec-τ (lab τ)) Cs)]
  [(⊢exp C exp τ Cs_1)
   (⊢exprow C exprow (rec-τ (lab_1 τ_1) ...) Cs_2)
   -------------------------------------------- "6'"
   (⊢exprow C (row lab exp exprow) (rec-τ (lab τ) (lab_1 τ_1) ...) (∪ Cs_1 Cs_2))])

(define-judgment-form SML-N
  #:mode (⊢exp I I O O)
  #:contract (⊢exp C exp τ Cs)
  ;; [7]
  [(⊢atexp C atexp τ Cs)
   -------------------------------------------- "7"
   (⊢exp C atexp τ Cs)]
  ;; [8]  C ⊢ exp ⇒ τ' → τ   C ⊢ atexp ⇒ τ'
  [(⊢exp C exp τ_1 Cs_1)
   (⊢atexp C atexp τ_2 Cs_2)
   (where τ ,(fresh-uv))
   -------------------------------------------- "8"
   (⊢exp C (app exp atexp) τ ((τ_1 = (τ_2 -> τ)) ,@(term (∪ Cs_1 Cs_2))))]    ; ?  splice
  ;; [10]  C ⊢ exp ⇒ τ   C ⊢ match ⇒ exn → τ
  [(⊢exp C exp τ Cs_1)
   (⊢match C match τ_m Cs_2)
   -------------------------------------------- "10"
   (⊢exp C (handle exp match) τ ((τ_m = ((con () (tn 5)) -> τ)) ,@(term (∪ Cs_1 Cs_2))))]
  ;; [11]  C ⊢ exp ⇒ exn        (τ arbitrary)
  [(⊢exp C exp τ_1 Cs)
   (where τ ,(fresh-uv))
   -------------------------------------------- "11"
   (⊢exp C (raise exp) τ ((τ_1 = (con () (tn 5))) ,@(term Cs)))]
  ;; [12]
  [(⊢match C match τ Cs)
   -------------------------------------------- "12"
   (⊢exp C (fn match) τ Cs)])

(define-judgment-form SML-N
  #:mode (⊢match I I O O)
  #:contract (⊢match C match τ Cs)
  ;; [13]  C ⊢ mrule ⇒ τ   <C ⊢ match ⇒ τ>
  [(⊢mrule C mrule τ Cs)
   -------------------------------------------- "13"
   (⊢match C mrule τ Cs)]
  [(⊢mrule C mrule τ Cs_1)
   (⊢match C match τ_2 Cs_2)
   -------------------------------------------- "13'"
   (⊢match C (bar mrule match) τ ((τ = τ_2) ,@(term (∪ Cs_1 Cs_2))))])

(define-judgment-form SML-N
  #:mode (⊢mrule I I O O)
  #:contract (⊢mrule C mrule τ Cs)
  ;; [14]  C ⊢ pat ⇒ (VE, τ)   C + VE ⊢ exp ⇒ τ'   tynames VE ⊆ T of C
  [(⊢pat C pat (VE τ) Cs_1)
   (⊢exp (C+VE C VE) exp τ_1 Cs_2)
   (side-condition (⊆ (tynames-VE VE) (T-of C)))
   -------------------------------------------- "14"
   (⊢mrule C (pat => exp) (τ -> τ_1) (∪ Cs_1 Cs_2))])

(define-judgment-form SML-N
  #:mode (⊢dec I I O O)
  #:contract (⊢dec C dec E Cs)
  ;; [15]  U = tyvars(tyvarseq)   C + U ⊢ valbind ⇒ VE   VE' = Clos_{C,valbind} VE   U ∩ tyvars VE' = ∅
  [(where U (tyvars-seq tyvarseq))
   (⊢valbind (C+U C U) valbind VE Cs)
   (where S (mgu Cs))
   (where VE_1 (Clos C valbind VE S))
   (side-condition (disjoint U (tyvars-VE VE_1)))
   -------------------------------------------- "15"
   (⊢dec C (val tyvarseq valbind) (env () () VE_1) Cs)]
  ;; [17]  C ⊕ TE ⊢ datbind ⇒ VE, TE   ∀(t,VE') ∈ Ran TE, t ∉ T of C   TE maximises equality
  [(where TE_0 (tyname-skeleton C datbind))
   (⊢datbind (C⊕TE C TE_0) datbind (VE TE) Cs)
   (side-condition (all-notin (ran-tynames TE) (T-of C)))
   (where TE_1 (maximise-equality TE))
   -------------------------------------------- "17"
   (⊢dec C (datatype datbind) (env () TE_1 VE) Cs)]
  ;; [20]  C ⊢ exbind ⇒ VE
  [(⊢exbind C exbind VE Cs)
   -------------------------------------------- "20"
   (⊢dec C (exception exbind) (env () () VE) Cs)]
  ;; [23]
  [-------------------------------------------- "23"
   (⊢dec C (empty) (env () () ()) ())]
  ;; [24]  C ⊢ dec1 ⇒ E1   C ⊕ E1 ⊢ dec2 ⇒ E2
  [(⊢dec C dec_1 E_1 Cs_1)
   (⊢dec (C⊕E C E_1) dec_2 E_2 Cs_2)
   -------------------------------------------- "24"
   (⊢dec C (seq dec_1 dec_2) (E+ E_1 E_2) (∪ Cs_1 Cs_2))])

(define-judgment-form SML-N
  #:mode (⊢valbind I I O O)
  #:contract (⊢valbind C valbind VE Cs)
  ;; [25]  C ⊢ pat ⇒ (VE, τ)   C ⊢ exp ⇒ τ   <C ⊢ valbind ⇒ VE'>
  [(⊢pat C pat (VE τ) Cs_1)
   (⊢exp C exp τ_1 Cs_2)
   -------------------------------------------- "25"
   (⊢valbind C (pat = exp) VE ((τ = τ_1) ,@(term (∪ Cs_1 Cs_2))))]
  [(⊢pat C pat (VE τ) Cs_1)
   (⊢exp C exp τ_1 Cs_2)
   (⊢valbind C valbind VE_1 Cs_3)
   -------------------------------------------- "25'"
   (⊢valbind C (pat = exp and valbind) (VE+ VE VE_1) ((τ = τ_1) ,@(term (∪ Cs_1 (∪ Cs_2 Cs_3)))))]
  ;; [26]  C + VE ⊢ valbind ⇒ VE   tynames VE ⊆ T of C        (VE on the left is guessed, then equated)
  [(where VE_0 (mono-VE (bound-vids valbind)))
   (⊢valbind (C+VE C VE_0) valbind VE Cs)
   (side-condition (⊆ (tynames-VE VE) (T-of C)))
   -------------------------------------------- "26"
   (⊢valbind C (rec valbind) VE (∪ (eq-VE VE_0 VE) Cs))])

(define-judgment-form SML-N
  #:mode (⊢datbind I I O O)
  #:contract (⊢datbind C datbind (VE TE) Cs)
  ;; [28]  tyvarseq = α^(k)   C, α^(k) t ⊢ conbind ⇒ VE   arity t = k
  ;;       <C ⊢ datbind' ⇒ VE', TE'   ∀(t',VE'') ∈ Ran TE', t ≠ t'>
  [(where (θ VE_0) (C-tycon C tycon))                           ; t comes from the skeleton in C
   (where (con (τ_α ...) t) (type-app ((tv tyvar_name) ...) θ))  ; ? binds t
   (⊢conbind C (con ((tv tyvar_name) ...) t) conbind VE Cs)
   (side-condition (= (term (arity t)) (length (term (tyvar_name ...)))))
   -------------------------------------------- "28"
   (⊢datbind C (((tv tyvar_name) ...) tycon = conbind) ((Clos-ve () VE) ((tycon (θ (Clos-ve () VE))))) Cs)]
  [(where (θ VE_0) (C-tycon C tycon))
   (where (con (τ_α ...) t) (type-app ((tv tyvar_name) ...) θ))
   (⊢conbind C (con ((tv tyvar_name) ...) t) conbind VE Cs_1)
   (side-condition (= (term (arity t)) (length (term (tyvar_name ...)))))
   (⊢datbind C datbind (VE_1 TE_1) Cs_2)
   (side-condition (not (member (term t) (term (ran-tynames TE_1)))))
   -------------------------------------------- "28'"
   (⊢datbind C (((tv tyvar_name) ...) tycon = conbind and datbind)
             ((VE+ (Clos-ve () VE) VE_1) (TE+ ((tycon (θ (Clos-ve () VE)))) TE_1)) (∪ Cs_1 Cs_2))])

(define-judgment-form SML-N
  #:mode (⊢conbind I I I O O)
  #:contract (⊢conbind C τ conbind VE Cs)
  ;; [29]  <C ⊢ ty ⇒ τ'>   <<C, τ ⊢ conbind ⇒ VE>>
  [-------------------------------------------- "29"
   (⊢conbind C τ vid ((vid ((∀ () τ) c))) ())]
  [(⊢ty C ty τ_1 Cs)
   -------------------------------------------- "29a"
   (⊢conbind C τ (vid of ty) ((vid ((∀ () (τ_1 -> τ)) c))) Cs)]
  [(⊢conbind C τ conbind VE Cs)
   -------------------------------------------- "29b"
   (⊢conbind C τ (vid bar conbind) (VE+ ((vid ((∀ () τ) c))) VE) Cs)]
  [(⊢ty C ty τ_1 Cs_1)
   (⊢conbind C τ conbind VE Cs_2)
   -------------------------------------------- "29c"
   (⊢conbind C τ (vid of ty bar conbind) (VE+ ((vid ((∀ () (τ_1 -> τ)) c))) VE) (∪ Cs_1 Cs_2))])

(define-judgment-form SML-N
  #:mode (⊢exbind I I O O)
  #:contract (⊢exbind C exbind VE Cs)
  ;; [30]  <C ⊢ ty ⇒ τ>   <<C ⊢ exbind ⇒ VE>>
  [-------------------------------------------- "30"
   (⊢exbind C vid ((vid ((∀ () (con () (tn 5))) e))) ())]
  [(⊢ty C ty τ Cs)
   -------------------------------------------- "30a"
   (⊢exbind C (vid of ty) ((vid ((∀ () (τ -> (con () (tn 5)))) e))) Cs)]
  [(⊢exbind C exbind VE Cs)
   -------------------------------------------- "30b"
   (⊢exbind C (vid and exbind) (VE+ ((vid ((∀ () (con () (tn 5))) e))) VE) Cs)]
  [(⊢ty C ty τ Cs_1)
   (⊢exbind C exbind VE Cs_2)
   -------------------------------------------- "30c"
   (⊢exbind C (vid of ty and exbind) (VE+ ((vid ((∀ () (τ -> (con () (tn 5)))) e))) VE) (∪ Cs_1 Cs_2))])

(define-judgment-form SML-N
  #:mode (⊢atpat I I O O)
  #:contract (⊢atpat C atpat (VE τ) Cs)
  ;; [32]
  [(where τ ,(fresh-uv))
   -------------------------------------------- "32"
   (⊢atpat C wild (() τ) ())]
  ;; [33]
  [-------------------------------------------- "33"
   (⊢atpat C scon (() (type-of-scon scon)) ())]
  ;; [34]  vid ∉ Dom C  or  is of C(vid) = v
  [(side-condition (or (not (term (in-Dom-C vid C))) (equal? (term (C-vid C vid)) (term (σ-of-v C vid)))))  ; ? see note
   (where τ ,(fresh-uv))
   -------------------------------------------- "34"
   (⊢atpat C vid (((vid ((∀ () τ) v))) τ) ())]
  ;; [35]  C(longvid) = (σ, is)   is ≠ v   σ > τ^(k) t
  [(where (σ is) (C-vid C longvid))
   (side-condition (not (equal? (term is) 'v)))
   (where (con (τ ...) t) ,(inst (term σ)))
   -------------------------------------------- "35"
   (⊢atpat C longvid (() (con (τ ...) t)) ())]
  ;; [37]
  [(⊢pat C pat (VE τ) Cs)
   -------------------------------------------- "37"
   (⊢atpat C (paren pat) (VE τ) Cs)])
(define-metafunction SML-N
  σ-of-v : C vid -> (σ is) or #f                                ; helper for "is of C(vid) = v"
  [(σ-of-v C vid) (σ v) (where (σ v) (C-vid C vid))]
  [(σ-of-v C vid) #f])

(define-judgment-form SML-N
  #:mode (⊢pat I I O O)
  #:contract (⊢pat C pat (VE τ) Cs)
  ;; [40]
  [(⊢atpat C atpat (VE τ) Cs)
   -------------------------------------------- "40"
   (⊢pat C atpat (VE τ) Cs)]
  ;; [41]  C(longvid) = (σ, is)   is ≠ v   σ > τ' → τ   C ⊢ atpat ⇒ (VE, τ')
  [(where (σ is) (C-vid C longvid))
   (side-condition (not (equal? (term is) 'v)))
   (where τ_σ ,(inst (term σ)))
   (⊢atpat C atpat (VE τ_1) Cs)
   (where τ ,(fresh-uv))
   -------------------------------------------- "41"
   (⊢pat C (con longvid atpat) (VE τ) ((τ_σ = (τ_1 -> τ)) ,@(term Cs)))]
  ;; [42]  C ⊢ pat ⇒ (VE, τ)   C ⊢ ty ⇒ τ
  [(⊢pat C pat (VE τ) Cs_1)
   (⊢ty C ty τ_1 Cs_2)
   -------------------------------------------- "42"
   (⊢pat C (pat : ty) (VE τ) ((τ = τ_1) ,@(term (∪ Cs_1 Cs_2))))]
  ;; [43]  vid ∉ Dom C or is of C(vid) = v   <C ⊢ ty ⇒ τ>   C ⊢ pat ⇒ (VE, τ)   vid ∉ Dom VE
  [(side-condition (or (not (term (in-Dom-C vid C))) (term (σ-of-v C vid))))
   (⊢pat C pat (VE τ) Cs)
   (side-condition (not (assq (term vid) (term VE))))
   -------------------------------------------- "43"
   (⊢pat C (vid as pat) ((VE+ ((vid ((∀ () τ) v))) VE) τ) Cs)]
  [(side-condition (or (not (term (in-Dom-C vid C))) (term (σ-of-v C vid))))
   (⊢ty C ty τ Cs_1)
   (⊢pat C pat (VE τ_1) Cs_2)
   (side-condition (not (assq (term vid) (term VE))))
   -------------------------------------------- "43'"
   (⊢pat C (vid : ty as pat) ((VE+ ((vid ((∀ () τ) v))) VE) τ) ((τ = τ_1) ,@(term (∪ Cs_1 Cs_2))))])

(define-judgment-form SML-N
  #:mode (⊢ty I I O O)
  #:contract (⊢ty C ty τ Cs)
  ;; [44]
  [-------------------------------------------- "44"
   (⊢ty C tyvar tyvar ())]
  ;; [46]  tyseq = ty1 ... tyk   C ⊢ tyi ⇒ τi (1 ≤ i ≤ k)   C(longtycon) = (θ, VE)
  [(⊢ty C ty τ Cs) ...
   (where (θ VE) (C-tycon C longtycon))
   -------------------------------------------- "46"
   (⊢ty C ((ty ...) longtycon) (type-app (τ ...) θ) ,(apply append (term (Cs ...))))]
  ;; [47]
  [(⊢ty C ty_1 τ_1 Cs_1)
   (⊢ty C ty_2 τ_2 Cs_2)
   -------------------------------------------- "47"
   (⊢ty C (ty_1 -> ty_2) (τ_1 -> τ_2) (∪ Cs_1 Cs_2))]
  [(⊢ty C ty τ Cs)
   -------------------------------------------- "47p"
   (⊢ty C (paren ty) τ Cs)])

;; =====================================================================
;; 5.14  Structure expressions and functor bindings (static).  B = (T, F, E);
;; the Core judgements take C of B = (T, {}, E).
;; =====================================================================
(define-metafunction SML-N C-of-B : B -> C [(C-of-B (basis T F E)) (ctx T () E)])
(define-metafunction SML-N T-of-B : B -> T [(T-of-B (basis T F E)) T])
(define-metafunction SML-N
  B-funid : B funid -> Φ or #f
  [(B-funid (basis T ((funid_0 any_0) ... (funid Φ) any_1 ...) E) funid) Φ]
  [(B-funid B funid) #f])
(define-metafunction SML-N
  B⊕E : B E -> B
  [(B⊕E (basis T F E_1) E_2) (basis (T∪ T (tynames-E E_2)) F (E+ E_1 E_2))])
(define-judgment-form SML-N
  #:mode (⊢strexp I I O O)
  #:contract (⊢strexp B strexp E Cs)
  ;; [50]
  [(⊢strdec B strdec E Cs)
   -------------------------------------------- "50"
   (⊢strexp B (struct strdec end) E Cs)]
  ;; [52]  B ⊢ strexp ⇒ E   B ⊢ sigexp ⇒ Σ   Σ ≥ E' ≺ E
  [(⊢strexp B strexp E Cs)
   (where E_1 (sig-match Σ E))
   -------------------------------------------- "52"
   (⊢strexp B (strexp : (sigexp-of Σ)) E_1 Cs)]
  ;; [54]  B ⊢ strexp ⇒ E   B(funid) ≥ (E'', (T')E'), E ≻ E''   (tynames E ∪ T of B) ∩ T' = ∅
  [(⊢strexp B strexp E Cs)
   (where (funsig T E_F (sig T_1 E_1)) (B-funid B funid))
   (where S (fun-match T E_F E))                               ; the realisation; E ≻ phi(E_F) checked inside
   (where (T_2 E_2) (rename-tn T_1 (apply-real-E S E_1)))      ; T' fresh: the side condition by renaming
   -------------------------------------------- "54"
   (⊢strexp B (fapp funid strexp) E_2 Cs)])
(define-judgment-form SML-N
  #:mode (⊢strdec I I O O)
  #:contract (⊢strdec B strdec E Cs)
  ;; (57, outside N: a strdec that is a dec)
  [(⊢dec (C-of-B B) dec E Cs)
   -------------------------------------------- "57"
   (⊢strdec B dec E Cs)])
(define-judgment-form SML-N
  #:mode (⊢funbind I I O O)
  #:contract (⊢funbind B funbind F Cs)
  ;; [86]  B ⊢ sigexp ⇒ (T)E   B ⊕ {strid ↦ E} ⊢ strexp ⇒ E'   T ∩ (T of B) = ∅
  ;;       T' = tynames E' \ ((T of B) ∪ T)   <B ⊢ funbind ⇒ F>
  [(side-condition (disjoint T (T-of-B B)))
   (⊢strexp (B⊕E B (env ((strid E)) () ())) strexp E_1 Cs)
   (where T_1 (set- (tynames-E E_1) (T∪ (T-of-B B) T)))
   -------------------------------------------- "86"
   (⊢funbind B (funid (strid : (sigexp-of (sig T E))) = strexp) ((funid (funsig T E (sig T_1 E_1)))) Cs)]
  [(side-condition (disjoint T (T-of-B B)))
   (⊢strexp (B⊕E B (env ((strid E)) () ())) strexp E_1 Cs_1)
   (where T_1 (set- (tynames-E E_1) (T∪ (T-of-B B) T)))
   (⊢funbind B funbind F Cs_2)
   -------------------------------------------- "86'"
   (⊢funbind B (funid (strid : (sigexp-of (sig T E))) = strexp and funbind)
             (VE+ ((funid (funsig T E (sig T_1 E_1)))) F) (∪ Cs_1 Cs_2))])   ; ? VE+ reused on F

;; =====================================================================
;; 6.3 / 6.6  Operations on dynamic objects
;; =====================================================================
(define-metafunction SML-N
  val-of-scon : scon -> v                                      ; 6.2
  [(val-of-scon scon) scon])
(define-metafunction SML-N
  E-vid : DE longvid -> (v is) or #f                           ; E(longvid)  [builtin]
  [(E-vid (denv SEd TEd ((vid_0 any_0) ... (vid (v is)) any_1 ...)) vid) (v is)
   (side-condition (not (member (term vid) (term (vid_0 ...)))))]
  [(E-vid (denv ((strid_0 any_0) ... (strid DE) any_1 ...) TEd VEd) (strid · longvid)) (E-vid DE longvid)]
  [(E-vid DE longvid) #f])
(define-metafunction SML-N
  in-Dom-E : vid DE -> boolean
  [(in-Dom-E vid DE) ,(and (term (E-vid DE vid)) #t)])
(define-metafunction SML-N
  E+E : DE DE -> DE
  [(E+E (denv SEd_1 TEd_1 VEd_1) (denv SEd_2 TEd_2 VEd_2)) (denv (VE+ SEd_1 SEd_2) (VE+ TEd_1 TEd_2) (VE+ VEd_1 VEd_2))])   ; ? VE+ generic
(define-metafunction SML-N
  E+VE : DE VEd -> DE
  [(E+VE (denv SEd TEd VEd_1) VEd_2) (denv SEd TEd (VE+ VEd_1 VEd_2))])
(define-metafunction SML-N
  Rec : VEd -> VEd                                            ; 6.6
  [(Rec VEd) (Rec-aux VEd VEd)])
(define-metafunction SML-N
  Rec-aux : VEd VEd -> VEd
  [(Rec-aux () VEd) ()]
  [(Rec-aux ((vid ((clos match DE VEd_1) is)) any ...) VEd) ((vid ((clos match DE VEd) is)) ,@(term (Rec-aux (any ...) VEd)))]
  [(Rec-aux ((vid any_v) any ...) VEd) ((vid any_v) ,@(term (Rec-aux (any ...) VEd)))])
;; the state s = (mem, ens), 6.3; `a ∉ Dom(mem of s)` and `en ∉ ens of s` as choices
(define-metafunction SML-N
  mem-of : s -> mem [(mem-of (state mem ens)) mem])
(define-metafunction SML-N
  s+a : s a v -> s                                             ; s + {a ↦ v}
  [(s+a (state mem ens) a v) (state (VE+ mem ((a v))) ens)])   ; ? VE+ generic
(define-metafunction SML-N
  s+en : s en -> s                                             ; s + {en}
  [(s+en (state mem (en_1 ...)) en) (state mem (en en_1 ...))])
(define-metafunction SML-N
  fresh-a : s -> a                                             ; the least a ∉ Dom(mem of s)
  [(fresh-a (state ((( addr natural) v) ...) ens)) (addr ,(add1 (apply max 0 (term (natural ...)))))])
(define-metafunction SML-N
  fresh-en : s -> en                                           ; the least en ∉ ens of s
  [(fresh-en (state mem (en ...))) (en ,(add1 (apply max 0 (filter number? (map (λ (e) (if (pair? e) (cadr e) -1)) (term (en ...)))))))])
(define-metafunction SML-N
  s-at : s a -> v                                              ; s(a)
  [(s-at (state (any_0 ... (a v) any_1 ...) ens) a) v])
(define-metafunction SML-N
  APPLY : b v -> r                                             ; 6.4  [builtin]
  [(APPLY + (rec-v (1 integer_1) (2 integer_2))) ,(+ (term integer_1) (term integer_2))]
  [(APPLY - (rec-v (1 integer_1) (2 integer_2))) ,(- (term integer_1) (term integer_2))]
  [(APPLY * (rec-v (1 integer_1) (2 integer_2))) ,(* (term integer_1) (term integer_2))]
  [(APPLY < (rec-v (1 integer_1) (2 integer_2))) (convid ,(if (< (term integer_1) (term integer_2)) 'true 'false))]
  [(APPLY = (rec-v (1 v_1) (2 v_2))) (convid ,(if (equal? (term v_1) (term v_2)) 'true 'false))]
  [(APPLY ^ (rec-v (1 string_1) (2 string_2))) ,(string-append (term string_1) (term string_2))]
  [(APPLY toString integer) ,(number->string (term integer))]
  [(APPLY not (convid true)) (convid false)] [(APPLY not (convid false)) (convid true)]
  [(APPLY print string) (rec-v)])
(define-metafunction SML-N
  cutdown : DE I -> DE                                         ; E ↓ I, 7.2  [builtin]
  [(cutdown DE I) DE])
(define-metafunction SML-N
  B-funid-d : DB funid -> FC
  [(B-funid-d (dbasis ((funid_0 any_0) ... (funid FC) any_1 ...) DE) funid) FC])
(define-metafunction SML-N
  DB+strid : DB strid DE -> DB
  [(DB+strid (dbasis DF (denv SEd TEd VEd)) strid DE) (dbasis DF (denv (VE+ SEd ((strid DE))) TEd VEd))])
(define-metafunction SML-N E-of-DB : DB -> DE [(E-of-DB (dbasis DF DE)) DE])

;; =====================================================================
;; 6.7  Inference rules of the dynamic semantics for the Core
;;      Judgements:  s, E ⊢ phrase ⇒ r, s'   written (⇓phrase s DE phrase r s')
;;      The STATE CONVENTION is expanded: every judgement has s in, s' out,
;;      and premises are chained s → s_1 → s_2 (left to right).
;;      The EXCEPTION CONVENTION is expanded: clauses "n-p" below.  Where the
;;      last premise's result is passed through unchanged, writing r (not v)
;;      makes the packet pass through for free.
;; =====================================================================
(define-judgment-form SML-N
  #:mode (⇓atexp I I I O O)
  #:contract (⇓atexp s DE atexp r s)
  ;; [90]
  [-------------------------------------------- "90"
   (⇓atexp s DE scon (val-of-scon scon) s)]
  ;; [91]  E(longvid) = (v, is)
  [(where (v is) (E-vid DE longvid))
   -------------------------------------------- "91"
   (⇓atexp s DE longvid v s)]
  ;; [93]  E ⊢ dec ⇒ E'   E + E' ⊢ exp ⇒ v
  [(⇓dec s DE dec DE_1 s_1)
   (⇓exp s_1 (E+E DE DE_1) exp r s_2)
   -------------------------------------------- "93"
   (⇓atexp s DE (let dec in exp end) r s_2)]
  ;; [93-p]
  [(⇓dec s DE dec p s_1)
   -------------------------------------------- "93-p"
   (⇓atexp s DE (let dec in exp end) p s_1)]
  ;; [94]
  [(⇓exp s DE exp r s_1)
   -------------------------------------------- "94"
   (⇓atexp s DE (paren exp) r s_1)]
  ;; (92/95, records: outside N; given for the calibration programs)
  [-------------------------------------------- "92"
   (⇓atexp s DE (rec) (rec-v) s)]
  [(⇓exprow s DE exprow (rec-v (lab v) ...) s_1)
   -------------------------------------------- "92'"
   (⇓atexp s DE (rec exprow) (rec-v (lab v) ...) s_1)]
  [(⇓exprow s DE exprow p s_1)
   -------------------------------------------- "92-p"
   (⇓atexp s DE (rec exprow) p s_1)])
(define-judgment-form SML-N
  #:mode (⇓exprow I I I O O)
  #:contract (⇓exprow s DE exprow r s)
  [(⇓exp s DE exp v s_1)
   -------------------------------------------- "95"
   (⇓exprow s DE (row lab exp) (rec-v (lab v)) s_1)]
  [(⇓exp s DE exp v s_1)
   (⇓exprow s_1 DE exprow (rec-v (lab_1 v_1) ...) s_2)
   -------------------------------------------- "95'"
   (⇓exprow s DE (row lab exp exprow) (rec-v (lab v) (lab_1 v_1) ...) s_2)]
  [(⇓exp s DE exp p s_1)
   -------------------------------------------- "95-p1"
   (⇓exprow s DE (row lab exp exprow) p s_1)]
  [(⇓exp s DE exp v s_1)
   (⇓exprow s_1 DE exprow p s_2)
   -------------------------------------------- "95-p2"
   (⇓exprow s DE (row lab exp exprow) p s_2)])

(define-judgment-form SML-N
  #:mode (⇓exp I I I O O)
  #:contract (⇓exp s DE exp r s)
  ;; [96]
  [(⇓atexp s DE atexp r s_1)
   -------------------------------------------- "96"
   (⇓exp s DE atexp r s_1)]
  ;; [97]  E ⊢ exp ⇒ vid   vid ≠ ref   E ⊢ atexp ⇒ v
  [(⇓exp s DE exp (convid vid) s_1)
   (⇓atexp s_1 DE atexp v s_2)
   -------------------------------------------- "97"
   (⇓exp s DE (app exp atexp) (conv vid v) s_2)]
  ;; [98]  E ⊢ exp ⇒ en   E ⊢ atexp ⇒ v
  [(⇓exp s DE exp en s_1)
   (⇓atexp s_1 DE atexp v s_2)
   -------------------------------------------- "98"
   (⇓exp s DE (app exp atexp) (exv en v) s_2)]
  ;; [99]  s, E ⊢ exp ⇒ ref, s'   s', E ⊢ atexp ⇒ v, s''   a ∉ Dom(mem of s'')
  [(⇓exp s DE exp ref s_1)
   (⇓atexp s_1 DE atexp v s_2)
   (where a (fresh-a s_2))
   -------------------------------------------- "99"
   (⇓exp s DE (app exp atexp) a (s+a s_2 a v))]
  ;; [100]  s, E ⊢ exp ⇒ :=, s'   s', E ⊢ atexp ⇒ {1 ↦ a, 2 ↦ v}, s''
  [(⇓exp s DE exp := s_1)
   (⇓atexp s_1 DE atexp (rec-v (1 a) (2 v)) s_2)
   -------------------------------------------- "100"
   (⇓exp s DE (app exp atexp) (rec-v) (s+a s_2 a v))]
  ;; [101]  E ⊢ exp ⇒ b   E ⊢ atexp ⇒ v   APPLY(b, v) = v'/p
  [(⇓exp s DE exp b s_1)
   (⇓atexp s_1 DE atexp v s_2)
   -------------------------------------------- "101"
   (⇓exp s DE (app exp atexp) (APPLY b v) s_2)]
  ;; [102]  E ⊢ exp ⇒ (match, E', VE)   E ⊢ atexp ⇒ v   E' + Rec VE, v ⊢ match ⇒ v'
  [(⇓exp s DE exp (clos match DE_1 VEd) s_1)
   (⇓atexp s_1 DE atexp v s_2)
   (⇓match s_2 (E+VE DE_1 (Rec VEd)) v match r s_3)
   -------------------------------------------- "102"
   (⇓exp s DE (app exp atexp) r s_3)]
  ;; [103]  ... E' + Rec VE, v ⊢ match ⇒ FAIL
  [(⇓exp s DE exp (clos match DE_1 VEd) s_1)
   (⇓atexp s_1 DE atexp v s_2)
   (⇓match s_2 (E+VE DE_1 (Rec VEd)) v match FAIL s_3)
   -------------------------------------------- "103"
   (⇓exp s DE (app exp atexp) (pack Match) s_3)]
  ;; [97..103-p]  the two shared premises of application, raising
  [(⇓exp s DE exp p s_1)
   -------------------------------------------- "app-p1"
   (⇓exp s DE (app exp atexp) p s_1)]
  [(⇓exp s DE exp v s_1)
   (⇓atexp s_1 DE atexp p s_2)
   -------------------------------------------- "app-p2"
   (⇓exp s DE (app exp atexp) p s_2)]
  ;; [104]  E ⊢ exp ⇒ v        (exempt from the exception convention)
  [(⇓exp s DE exp v s_1)
   -------------------------------------------- "104"
   (⇓exp s DE (handle exp match) v s_1)]
  ;; [105]  E ⊢ exp ⇒ [e]   E, e ⊢ match ⇒ v
  [(⇓exp s DE exp (pack v_e) s_1)
   (⇓match s_1 DE v_e match r s_2)
   -------------------------------------------- "105"
   (⇓exp s DE (handle exp match) r s_2)]
  ;; [106]  E ⊢ exp ⇒ [e]   E, e ⊢ match ⇒ FAIL
  [(⇓exp s DE exp (pack v_e) s_1)
   (⇓match s_1 DE v_e match FAIL s_2)
   -------------------------------------------- "106"
   (⇓exp s DE (handle exp match) (pack v_e) s_2)]
  ;; [107]  E ⊢ exp ⇒ e
  [(⇓exp s DE exp v_e s_1)
   -------------------------------------------- "107"
   (⇓exp s DE (raise exp) (pack v_e) s_1)]
  [(⇓exp s DE exp p s_1)
   -------------------------------------------- "107-p"
   (⇓exp s DE (raise exp) p s_1)]
  ;; [108]
  [-------------------------------------------- "108"
   (⇓exp s DE (fn match) (clos match DE ()) s)])

(define-judgment-form SML-N
  #:mode (⇓match I I I I O O)
  #:contract (⇓match s DE v match any s)                      ; any = r or FAIL
  ;; [109]  E, v ⊢ mrule ⇒ v'
  [(⇓mrule s DE v mrule r s_1)
   -------------------------------------------- "109"
   (⇓match s DE v (bar mrule match) r s_1)]
  ;; [110]  E, v ⊢ mrule ⇒ FAIL
  [(⇓mrule s DE v mrule any s_1)
   -------------------------------------------- "110"
   (⇓match s DE v mrule any s_1)]
  ;; [111]  E, v ⊢ mrule ⇒ FAIL   E, v ⊢ match ⇒ v'/FAIL
  [(⇓mrule s DE v mrule FAIL s_1)
   (⇓match s_1 DE v match any s_2)
   -------------------------------------------- "111"
   (⇓match s DE v (bar mrule match) any s_2)])
(define-judgment-form SML-N
  #:mode (⇓mrule I I I I O O)
  #:contract (⇓mrule s DE v mrule any s)
  ;; [112]  E, v ⊢ pat ⇒ VE   E + VE ⊢ exp ⇒ v'
  [(⇓pat s DE v pat VEd)
   (⇓exp s (E+VE DE VEd) exp r s_1)
   -------------------------------------------- "112"
   (⇓mrule s DE v (pat => exp) r s_1)]
  ;; [113]  E, v ⊢ pat ⇒ FAIL
  [(⇓pat s DE v pat FAIL)
   -------------------------------------------- "113"
   (⇓mrule s DE v (pat => exp) FAIL s)])

(define-judgment-form SML-N
  #:mode (⇓dec I I I O O)
  #:contract (⇓dec s DE dec any s)                            ; any = DE or p
  ;; [114]
  [(⇓valbind s DE valbind VEd s_1)
   -------------------------------------------- "114"
   (⇓dec s DE (val tyvarseq valbind) (denv () () VEd) s_1)]
  [(⇓valbind s DE valbind p s_1)
   -------------------------------------------- "114-p"
   (⇓dec s DE (val tyvarseq valbind) p s_1)]
  ;; [116]  ⊢ datbind ⇒ VE, TE
  [(⊨datbind datbind (VEd TEd))
   -------------------------------------------- "116"
   (⇓dec s DE (datatype datbind) (denv () TEd VEd) s)]
  ;; [119]
  [(⇓exbind s DE exbind VEd s_1)
   -------------------------------------------- "119"
   (⇓dec s DE (exception exbind) (denv () () VEd) s_1)]
  ;; [122]
  [-------------------------------------------- "122"
   (⇓dec s DE (empty) (denv () () ()) s)]
  ;; [123]  E ⊢ dec1 ⇒ E1   E + E1 ⊢ dec2 ⇒ E2
  [(⇓dec s DE dec_1 DE_1 s_1)
   (⇓dec s_1 (E+E DE DE_1) dec_2 DE_2 s_2)
   -------------------------------------------- "123"
   (⇓dec s DE (seq dec_1 dec_2) (E+E DE_1 DE_2) s_2)]
  [(⇓dec s DE dec_1 p s_1)
   -------------------------------------------- "123-p1"
   (⇓dec s DE (seq dec_1 dec_2) p s_1)]
  [(⇓dec s DE dec_1 DE_1 s_1)
   (⇓dec s_1 (E+E DE DE_1) dec_2 p s_2)
   -------------------------------------------- "123-p2"
   (⇓dec s DE (seq dec_1 dec_2) p s_2)])

(define-judgment-form SML-N
  #:mode (⇓valbind I I I O O)
  #:contract (⇓valbind s DE valbind any s)                    ; any = VEd or p
  ;; [124]  E ⊢ exp ⇒ v   E, v ⊢ pat ⇒ VE   <E ⊢ valbind ⇒ VE'>
  [(⇓exp s DE exp v s_1)
   (⇓pat s_1 DE v pat VEd)
   -------------------------------------------- "124"
   (⇓valbind s DE (pat = exp) VEd s_1)]
  [(⇓exp s DE exp v s_1)
   (⇓pat s_1 DE v pat VEd)
   (⇓valbind s_1 DE valbind VEd_1 s_2)
   -------------------------------------------- "124'"
   (⇓valbind s DE (pat = exp and valbind) (VE+ VEd VEd_1) s_2)]
  ;; [125]  E ⊢ exp ⇒ v   E, v ⊢ pat ⇒ FAIL
  [(⇓exp s DE exp v s_1)
   (⇓pat s_1 DE v pat FAIL)
   -------------------------------------------- "125"
   (⇓valbind s DE (pat = exp) (pack Bind) s_1)]
  [(⇓exp s DE exp v s_1)
   (⇓pat s_1 DE v pat FAIL)
   -------------------------------------------- "125'"
   (⇓valbind s DE (pat = exp and valbind) (pack Bind) s_1)]
  [(⇓exp s DE exp p s_1)
   -------------------------------------------- "124-p1"
   (⇓valbind s DE (pat = exp) p s_1)]
  [(⇓exp s DE exp p s_1)
   -------------------------------------------- "124-p1'"
   (⇓valbind s DE (pat = exp and valbind) p s_1)]
  [(⇓exp s DE exp v s_1)
   (⇓pat s_1 DE v pat VEd)
   (⇓valbind s_1 DE valbind p s_2)
   -------------------------------------------- "124-p2"
   (⇓valbind s DE (pat = exp and valbind) p s_2)]
  ;; [126]  E ⊢ valbind ⇒ VE
  [(⇓valbind s DE valbind VEd s_1)
   -------------------------------------------- "126"
   (⇓valbind s DE (rec valbind) (Rec VEd) s_1)]
  [(⇓valbind s DE valbind p s_1)
   -------------------------------------------- "126-p"
   (⇓valbind s DE (rec valbind) p s_1)])

(define-judgment-form SML-N
  #:mode (⊨datbind I O)
  #:contract (⊨datbind datbind (VEd TEd))
  ;; [128]  ⊢ conbind ⇒ VE   <⊢ datbind' ⇒ VE', TE'>
  [(⊨conbind conbind VEd)
   -------------------------------------------- "128"
   (⊨datbind (tyvarseq tycon = conbind) (VEd ((tycon VEd))))]
  [(⊨conbind conbind VEd)
   (⊨datbind datbind (VEd_1 TEd_1))
   -------------------------------------------- "128'"
   (⊨datbind (tyvarseq tycon = conbind and datbind) ((VE+ VEd VEd_1) (VE+ ((tycon VEd)) TEd_1)))])
(define-judgment-form SML-N
  #:mode (⊨conbind I O)
  #:contract (⊨conbind conbind VEd)
  ;; [129]  <⊢ conbind ⇒ VE>
  [-------------------------------------------- "129"
   (⊨conbind vid ((vid ((convid vid) c))))]
  [-------------------------------------------- "129a"
   (⊨conbind (vid of ty) ((vid ((convid vid) c))))]
  [(⊨conbind conbind VEd)
   -------------------------------------------- "129b"
   (⊨conbind (vid bar conbind) (VE+ ((vid ((convid vid) c))) VEd))]
  [(⊨conbind conbind VEd)
   -------------------------------------------- "129c"
   (⊨conbind (vid of ty bar conbind) (VE+ ((vid ((convid vid) c))) VEd))])

(define-judgment-form SML-N
  #:mode (⇓exbind I I I O O)
  #:contract (⇓exbind s DE exbind any s)                      ; any = VEd or p
  ;; [130]  en ∉ ens of s   s' = s + {en}   <s', E ⊢ exbind ⇒ VE, s''>
  [(where en (fresh-en s))
   (where s_1 (s+en s en))
   -------------------------------------------- "130"
   (⇓exbind s DE vid ((vid (en e))) s_1)]
  [(where en (fresh-en s))
   (where s_1 (s+en s en))
   -------------------------------------------- "130a"
   (⇓exbind s DE (vid of ty) ((vid (en e))) s_1)]
  [(where en (fresh-en s))
   (where s_1 (s+en s en))
   (⇓exbind s_1 DE exbind VEd s_2)
   -------------------------------------------- "130b"
   (⇓exbind s DE (vid and exbind) (VE+ ((vid (en e))) VEd) s_2)]
  [(where en (fresh-en s))
   (where s_1 (s+en s en))
   (⇓exbind s_1 DE exbind VEd s_2)
   -------------------------------------------- "130c"
   (⇓exbind s DE (vid of ty and exbind) (VE+ ((vid (en e))) VEd) s_2)]
  ;; (no 130-p: an exbind cannot yield a packet, the convention is vacuous here, as for 119)
  )

;; Patterns  s, E, v ⊢ atpat ⇒ VE/FAIL  (s is read by 148 only, never changed:
;; the mode gives s as input and omits the output s)
(define-judgment-form SML-N
  #:mode (⇓atpat I I I I O)
  #:contract (⇓atpat s DE v atpat vf)
  ;; [132]
  [-------------------------------------------- "132"
   (⇓atpat s DE v wild ())]
  ;; [133]  v = val(scon)
  [(side-condition (equal? (term v) (term (val-of-scon scon))))
   -------------------------------------------- "133"
   (⇓atpat s DE v scon ())]
  ;; [134]  v ≠ val(scon)
  [(side-condition (not (equal? (term v) (term (val-of-scon scon)))))
   -------------------------------------------- "134"
   (⇓atpat s DE v scon FAIL)]
  ;; [135]  vid ∉ Dom E  or  is of E(vid) = v
  [(side-condition (or (not (term (in-Dom-E vid DE))) (equal? (cadr (term (E-vid DE vid))) 'v)))
   -------------------------------------------- "135"
   (⇓atpat s DE v vid ((vid (v v))))]
  ;; [136]  E(longvid) = (v, is)   is ≠ v
  [(where (v is) (E-vid DE longvid))
   (side-condition (not (equal? (term is) 'v)))
   -------------------------------------------- "136"
   (⇓atpat s DE v longvid ())]
  ;; [137]  E(longvid) = (v', is)   is ≠ v   v ≠ v'
  [(where (v_1 is) (E-vid DE longvid))
   (side-condition (not (equal? (term is) 'v)))
   (side-condition (not (equal? (term v) (term v_1))))
   -------------------------------------------- "137"
   (⇓atpat s DE v longvid FAIL)]
  ;; [139]
  [(⇓pat s DE v pat vf)
   -------------------------------------------- "139"
   (⇓atpat s DE v (paren pat) vf)])
(define-judgment-form SML-N
  #:mode (⇓pat I I I I O)
  #:contract (⇓pat s DE v pat vf)
  ;; [143]
  [(⇓atpat s DE v atpat vf)
   -------------------------------------------- "143"
   (⇓pat s DE v atpat vf)]
  ;; [144]  E(longvid) = (vid, c)   vid ≠ ref   v = (vid, v')   E, v' ⊢ atpat ⇒ VE/FAIL
  [(where ((convid vid) c) (E-vid DE longvid))
   (⇓atpat s DE v_1 atpat vf)
   -------------------------------------------- "144"
   (⇓pat s DE (conv vid v_1) (con longvid atpat) vf)]
  ;; [145]  E(longvid) = (vid, c)   vid ≠ ref   v ∉ {vid} × Val
  [(where ((convid vid) c) (E-vid DE longvid))
   (side-condition (not (redex-match? SML-N (conv vid v_1) (term v))))   ; ? vid bound
   -------------------------------------------- "145"
   (⇓pat s DE v (con longvid atpat) FAIL)]
  ;; [146]  E(longvid) = (en, e)   v = (en, v')   E, v' ⊢ atpat ⇒ VE/FAIL
  [(where (en e) (E-vid DE longvid))
   (⇓atpat s DE v_1 atpat vf)
   -------------------------------------------- "146"
   (⇓pat s DE (exv en v_1) (con longvid atpat) vf)]
  ;; [147]  E(longvid) = (en, e)   v ∉ {en} × Val
  [(where (en e) (E-vid DE longvid))
   (side-condition (not (redex-match? SML-N (exv en v_1) (term v))))     ; ?
   -------------------------------------------- "147"
   (⇓pat s DE v (con longvid atpat) FAIL)]
  ;; [148]  s(a) = v   s, E, v ⊢ atpat ⇒ VE/FAIL, s
  [(where (ref c) (E-vid DE longvid))
   (where v (s-at s a))
   (⇓atpat s DE v atpat vf)
   -------------------------------------------- "148"
   (⇓pat s DE a (con longvid atpat) vf)]
  ;; [149]  E, v ⊢ pat ⇒ VE/FAIL
  [(⇓pat s DE v pat VEd)
   -------------------------------------------- "149"
   (⇓pat s DE v (vid as pat) (VE+ ((vid (v v))) VEd))]
  [(⇓pat s DE v pat FAIL)
   -------------------------------------------- "149-f"
   (⇓pat s DE v (vid as pat) FAIL)]
  [(⇓pat s DE v pat vf)
   -------------------------------------------- "149'"
   (⇓pat s DE v (vid : ty as pat) ,(if (eq? (term vf) 'FAIL) 'FAIL (term (VE+ ((vid (v v))) vf))))])   ; ? the /FAIL in one clause, Racket-side

;; =====================================================================
;; 7.3  Structure expressions (dynamic)
;; =====================================================================
(define-judgment-form SML-N
  #:mode (⇓strexp I I I O O)
  #:contract (⇓strexp s DB strexp any s)                      ; any = DE or p
  ;; [150]
  [(⇓strdec s DB strdec any s_1)
   -------------------------------------------- "150"
   (⇓strexp s DB (struct strdec end) any s_1)]
  ;; [154]  B(funid) = (strid : I, strexp', B')   B ⊢ strexp ⇒ E   B' + {strid ↦ E ↓ I} ⊢ strexp' ⇒ E'
  [(where (funclos strid I strexp_1 DB_1) (B-funid-d DB funid))
   (⇓strexp s DB strexp DE s_1)
   (⇓strexp s_1 (DB+strid DB_1 strid (cutdown DE I)) strexp_1 any s_2)
   -------------------------------------------- "154"
   (⇓strexp s DB (fapp funid strexp) any s_2)]
  [(⇓strexp s DB strexp p s_1)
   -------------------------------------------- "154-p"
   (⇓strexp s DB (fapp funid strexp) p s_1)])
(define-judgment-form SML-N
  #:mode (⇓strdec I I I O O)
  #:contract (⇓strdec s DB strdec any s)
  [(⇓dec s (E-of-DB DB) dec any s_1)
   -------------------------------------------- "157"
   (⇓strdec s DB dec any s_1)])

;; =====================================================================
;; What Redex gives back
;; =====================================================================
;; Derivation trees (not traces): modes make every judgement computable;
;; build-derivations returns derivation structs (term, rule name, subs).
;; (define C0 (term (ctx ((tn 0) (tn 1) (tn 2) (tn 3) (tn 4) (tn 5)) () (env () () ()))))
;; (build-derivations (⊢dec ,C0 (val () (x = 1)) E Cs))
;;   => (list (derivation '(⊢dec … (env () () ((x ((∀ () (con () (tn 0))) v)))) ()) "15"
;;              (list (derivation '(⊢valbind … ) "25" (list (derivation … "40" (list (derivation … "34" '())))
;;                                                        (derivation … "7" (list (derivation … "1" '()))))))))
;; (derivation->pict SML-N (car (build-derivations …)))  draws it as a tree.
;;
;; Typesetting: render-judgment-form draws every clause as an inference
;; rule, premises in a row above a horizontal line, conclusion below, name
;; at the right.  Terms are drawn as s-expressions unless rewritten:
(define (sml-rewriters thunk)
  (with-compound-rewriters
   (['⊢dec      (λ (lws) (list "" (list-ref lws 2) " ⊢ " (list-ref lws 3) " ⇒ " (list-ref lws 4) " ∣ " (list-ref lws 5)))]
    ['⊢valbind  (λ (lws) (list "" (list-ref lws 2) " ⊢ " (list-ref lws 3) " ⇒ " (list-ref lws 4) " ∣ " (list-ref lws 5)))]
    ['⊢strexp   (λ (lws) (list "" (list-ref lws 2) " ⊢ " (list-ref lws 3) " ⇒ " (list-ref lws 4) " ∣ " (list-ref lws 5)))]
    ['Clos      (λ (lws) (list "Clos" (list-ref lws 2) "," (list-ref lws 3) " " (list-ref lws 4) " [" (list-ref lws 5) "]"))]
    ['C+U       (λ (lws) (list "" (list-ref lws 2) " + " (list-ref lws 3)))]
    ['tyvars-seq (λ (lws) (list "tyvars(" (list-ref lws 2) ")"))]
    ['tyvars-VE (λ (lws) (list "tyvars " (list-ref lws 2)))]
    ['disjoint  (λ (lws) (list "" (list-ref lws 2) " ∩ " (list-ref lws 3) " = ∅"))]
    ['mgu       (λ (lws) (list "mgu(" (list-ref lws 2) ")"))]
    ['env       (λ (lws) (list "(" (list-ref lws 2) ", " (list-ref lws 3) ", " (list-ref lws 4) ")"))]
    ['B-funid   (λ (lws) (list "" (list-ref lws 2) "(" (list-ref lws 3) ")"))]
    ['fun-match (λ (lws) (list "φ with " (list-ref lws 4) " ≻ φ(" (list-ref lws 3) "), Supp φ ⊆ " (list-ref lws 2)))]
    ['rename-tn (λ (lws) (list "" (list-ref lws 2) " fresh in " (list-ref lws 3)))]
    ['apply-real-E (λ (lws) (list "φ(" (list-ref lws 3) ")"))])
   (thunk)))
(define (render-rule-15) (sml-rewriters (λ () (parameterize ([judgment-form-cases '("15")]) (render-judgment-form ⊢dec)))))
(define (render-rule-54) (sml-rewriters (λ () (parameterize ([judgment-form-cases '("54")]) (render-judgment-form ⊢strexp)))))
;; Rendered, rule 15 reads (sketch; Redex's pict, not the book's LaTeX):
;;
;;   U = tyvars(tyvarseq)   C + U ⊢ valbind ⇒ VE ∣ Cs   S = mgu(Cs)   VE₁ = Clos C,valbind VE [S]   U ∩ tyvars VE₁ = ∅
;;   ───────────────────────────────────────────────────────────────────────────────────────────────────── [15]
;;                         C ⊢ (val tyvarseq valbind) ⇒ ((), (), VE₁) ∣ Cs
;;
;; i.e. the book's four premises plus one engine premise (S = mgu(Cs)) and
;; one extra output (∣ Cs) everywhere; the premises run on in one row (Redex
;; does not break them into two lines as the book does); `(val tyvarseq
;; valbind)` is an s-expression unless a rewriter for `val` is added.
;;
;; Rule 54 renders as:
;;
;;   B ⊢ strexp ⇒ E ∣ Cs   (funsig T E_F (sig T₁ E₁)) = B(funid)   S = φ with E ≻ φ(E_F), Supp φ ⊆ T   (T₂ E₂) = T₁ fresh in φ(E₁)
;;   ───────────────────────────────────────────────────────────────────────────────────────────────────────────────── [54]
;;                                  B ⊢ (fapp funid strexp) ⇒ E₂ ∣ Cs
;;
;; where the book's "B(funid) ≥ (E'', (T')E'), E ≻ E''" has become two
;; where-premises and its side condition "(tynames E ∪ T of B) ∩ T' = ∅"
;; has become the renaming premise.  Nothing in Redex writes `≥`, `≻` or
;; `∩ … = ∅` for us; each is a rewriter we supply.
;;
;; Testing: (redex-check SML-N exp (let ([ts (judgment-holds (⊢exp ,C0 exp τ Cs) τ)]) (<= (length ts) 1)))
;; random exps are generated from the grammar; most are ill-scoped, so a
;; #:source or a generator (generate-term SML-N #:satisfying (⊢exp C exp τ Cs)) is needed.
;;
;; A reduction-relation alternative (not written): (reduction-relation SML-N
;; #:domain (s DE exp) (--> (s DE (in-hole Ctx (app (clos match DE_1 VEd) v))) …)) would be
;; the Redex-native small-step form; it needs evaluation contexts Ctx, a
;; frame stack for handle, and none of 90-154 keeps the book's shape.  It is
;; what `traces` and `stepper` visualise; judgment forms are what
;; build-derivations visualises.  N uses the latter because the book is big-step.
