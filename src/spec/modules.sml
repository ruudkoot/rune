(* modules.sml -- the Modules operations of Chapter 5 that the rules state as
   defines and the engine runs as functions: the agreement of a skeleton with
   an elaborated TE (rules 17 and 71), signature instantiation and matching
   (5.3, 5.5, 5.6: Sigma >= E' < E, reading 5.6.match) and functor signature
   instantiation (5.4, rule 54, reading 54.names).  A failure raises
   Builtins.Undefined with the oracle's wording (README.md). *)
structure Modules =
struct
  open Term
  structure B = Builtins

  (* the output TE of rule 17 must agree with the skeleton on the type names *)
  fun agreeTyNames (skel : term, real : term) : bool =
    let val sm = B.mapOfT skel val rm = B.mapTreeOf real
    in List.all (fn (tycon, entry) =>
         case (deref entry, mapFind (rm, tycon)) of
           (Con ("tuple", [t, _]), SOME e') => (case deref e' of Con ("tuple", [t', _]) => SpecUnify.unify (t, t') | _ => false)
         | _ => false) sm
    end

  exception Mismatch of string
  fun fail m = raise B.Undefined ("signature matching: " ^ m)

  (* ---- 5.5 enrichment ---- *)
  (* sigma1 > sigma2 (4.5): the type of sigma2 is an instance of sigma1; sigma2's bound variables are kept rigid under fresh names *)
  val skolems = ref 0
  fun skolemise (sigma : term) : term =
    case deref sigma of
      Con ("forall", [Con ("tyvars", bs), body]) =>
        B.subst (List.map (fn b => (b, (skolems := !skolems + 1;
                                        Con ("tyvar", [Str ((case deref b of Con ("tyvar", [Str n]) => if String.isPrefix "''" n then "''" else "'" | _ => "'") ^ "%" ^ Int.toString (!skolems))])))) bs, body)
    | t => t
  fun generalises (sigma1 : term, sigma2 : term) : bool =
    let val m = SpecUnify.mark ()
    in SpecUnify.unify (B.instantiate sigma1, skolemise sigma2) orelse (SpecUnify.undo m; false) end
  fun schemeEq (s1, s2) = generalises (s1, s2) andalso generalises (s2, s1)
  (* theta1 = theta2 up to the names of the bound variables; a type name t is the type function Lambda alpha^(k). alpha^(k) t *)
  fun tyfcnEq (th1 : term, th2 : term) : bool =
    case (deref th1, deref th2) of
      (Atom _, Atom _) => equal (th1, th2)
    | _ =>
        let val k = B.fcnArity th1
        in B.fcnArity th2 = k andalso
           let val args = Con ("tys", List.tabulate (k, fn _ => (skolems := !skolems + 1; Con ("tyvar", [Str ("'%" ^ Int.toString (!skolems))]))))
               val m = SpecUnify.mark ()
               val ok = SpecUnify.unify (B.tyapp (args, th1), B.tyapp (args, th2))
           in SpecUnify.undo m; ok end
        end
  fun statusWord is = (case deref is of Con ("c", []) => "a constructor" | Con ("e", []) => "an exception" | _ => "a value")
  fun veEq (ve1 : term, ve2 : term) : bool =
    let val m1 = B.mapOfT ve1 val m2 = B.mapOfT ve2
    in List.length m1 = List.length m2 andalso
       List.all (fn (vid, en2) => case alistFind (m1, vid) of
                     SOME en1 => (case (deref en1, deref en2) of
                                    (Con ("tuple", [s1, is1]), Con ("tuple", [s2, is2])) => equal (is1, is2) andalso schemeEq (s1, s2)
                                  | _ => false)
                   | NONE => false) m2
    end
  (* E1 > E2 by the clauses of 5.5, or the wording of the first clause that fails *)
  fun enriches (e1 : term, e2 : term, path : string) : unit =
    let
      val (se1, te1, ve1) = B.envParts e1
      val (se2, te2, ve2) = B.envParts e2
      fun name id = (if path = "" then "" else path ^ ".") ^ Pretty.id id
    in
      List.app (fn (tycon, ts2) =>
        case mapFind (B.mapTreeOf te1, tycon) of
          NONE => fail ("type " ^ name tycon ^ " is not defined in the structure")
        | SOME ts1 =>
            (case (deref ts1, deref ts2) of
               (Con ("tuple", [th1, ve1']), Con ("tuple", [th2, ve2'])) =>
                 if not (tyfcnEq (th1, th2)) then fail ("type " ^ name tycon ^ " is " ^ B.fcnText th1 ^ " in the structure but " ^ B.fcnText th2 ^ " in the signature")
                 else if not (List.null (B.mapOfT ve2') orelse veEq (ve1', ve2')) then
                   (if List.null (B.mapOfT ve1') then fail ("type " ^ name tycon ^ " is a datatype in the signature but not in the structure")
                    else fail ("datatype " ^ name tycon ^ " has different constructors"))
                 else ()
             | _ => fail ("type " ^ name tycon))) (B.mapOfT te2);
      List.app (fn (vid, en2) =>
        case mapFind (B.mapTreeOf ve1, vid) of
          NONE => fail ("value " ^ name vid ^ " is not defined in the structure")
        | SOME en1 =>
            (case (deref en1, deref en2) of
               (Con ("tuple", [s1, is1]), Con ("tuple", [s2, is2])) =>
                 if not (equal (is1, is2) orelse equal (is2, Con ("v", []))) then fail (name vid ^ " is " ^ statusWord is2 ^ " in the signature but not in the structure")
                 else if not (generalises (s1, s2)) then fail ("value " ^ name vid ^ " has type " ^ toString (SpecUnify.resolve s1) ^ " in the structure but " ^ toString s2 ^ " in the signature")
                 else ()
             | _ => fail ("value " ^ name vid))) (B.mapOfT ve2);
      List.app (fn (strid, e2') =>
        case mapFind (B.mapTreeOf se1, strid) of
          NONE => fail ("structure " ^ name strid ^ " is not defined in the structure")
        | SOME e1' => enriches (e1', e2', name strid)) (B.mapOfT se2)
    end

  (* ---- 5.3, 5.6: the realisation of the bound names T of (T) E0 by E (reading 5.6.match): for each t in T located at a
     type constructor of E0 (through its structures), phi(t) is the type function E binds to that constructor; phi is a
     realisation (arity) and preserves equality (5.2) ---- *)
  fun realisationOf (tset : term, e0 : term, e : term) : term =
    let
      val bound = setElems tset
      val phi : (term * term) list ref = ref []
      fun isBound t = List.exists (fn b => equal (b, t)) bound
      fun found t = List.exists (fn (a, _) => equal (a, t)) (!phi)
      fun walk (e0, e, path) =
        let
          val (se0, te0, _) = B.envParts e0
          val (seE, teE, _) = B.envParts e
          fun name id = (if path = "" then "" else path ^ ".") ^ Pretty.id id
        in
          List.app (fn (tycon, ts) =>
            case deref ts of
              Con ("tuple", [t, _]) =>
                if isBound t andalso not (found t) then
                  (case mapFind (B.mapTreeOf teE, tycon) of
                     SOME tsE =>
                       (case deref tsE of
                          Con ("tuple", [theta, _]) =>
                            (if B.fcnArity theta <> arityOf t
                             then fail ("type " ^ name tycon ^ " has " ^ Int.toString (arityOf t) ^ " parameter(s) in the signature but " ^ Int.toString (B.fcnArity theta) ^ " in the structure")
                             else if B.tyNameEq t andalso not (B.fcnAdmitsEq theta)
                             then fail ("type " ^ name tycon ^ " must admit equality but " ^ B.fcnText theta ^ " does not")
                             else phi := (t, theta) :: !phi)
                        | _ => ())
                   | NONE => fail ("type " ^ name tycon ^ " is not defined in the structure"))
                else ()
            | _ => ()) (B.mapOfT te0);
          List.app (fn (strid, e0') =>
            case mapFind (B.mapTreeOf seE, strid) of
              SOME e' => walk (e0', e', name strid)
            | NONE => fail ("structure " ^ name strid ^ " is not defined in the structure")) (B.mapOfT se0)
        end
      val _ = walk (e0, e, "")
    in mapOf (!phi) end

  (* Sigma >= E' < E (5.6): E' = phi(E0) for the realisation above, and E > E' (5.5) *)
  fun sigMatch (sigma : term, e : term) : term =
    case deref sigma of
      Con ("Sig", [tset, e0]) =>
        let val phi = realisationOf (tset, e0, e)
            val e' = B.realise (phi, e0)
        in enriches (e, e', ""); e' end
    | _ => raise B.Undefined "not a signature"

  (* B(funid) >= (E'', (T') E'), E > E'' (5.4, rule 54): the parameter signature (T) E0 is matched by E as above, the same
     realisation is applied to the result signature, whose bound names are renamed apart (reading 54.names) *)
  fun funSigInst (phiT : term, e : term) : term * term * term =
    case deref phiT of
      Con ("FunSig", [tset, e0, resSig]) =>
        let
          val phi = realisationOf (tset, e0, e)
          val e'' = B.realise (phi, e0)
          val _ = enriches (e, e'', "")
          val (t0', e0') = (case deref resSig of Con ("Sig", [a, b]) => (a, b) | _ => raise B.Undefined "functor signature")
          val renaming = List.map (fn t => let val (n, a, q) = tyNameInfo (case deref t of Atom (_, i) => i | _ => 0) in (t, newTyName (n, a, q)) end) (setElems t0')
          val e' = B.realise (mapOf (B.mapOfT phi @ renaming), e0')
        in (e'', setOf (List.map #2 renaming), e') end
    | _ => raise B.Undefined "not a functor signature"
end
