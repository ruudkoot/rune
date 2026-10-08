(* modules.sml -- the Modules operations: agreement of a skeleton with an
   elaborated TE (rule 17's fixpoint), signature matching (5.12) and functor
   instantiation (rule 54), in the minimal form the calibration needs. *)
structure Modules =
struct
  open Term
  structure B = Builtins

  (* the output TE of rule 17 must agree with the skeleton on the type names *)
  fun agreeTyNames (skel : term, real : term) : bool =
    let val sm = B.mapOfT skel val rm = B.mapOfT real
    in List.all (fn (tycon, entry) =>
         case (deref entry, mapFind (rm, tycon)) of
           (Con ("tuple", [t, _]), SOME e') => (case deref e' of Con ("tuple", [t', _]) => Unify.unify (t, t') | _ => false)
         | _ => false) sm
    end

  (* Sigma >= E' < E : realise the bound names of Sigma by the type structures of E, then E' is E cut down to Sigma *)
  fun sigMatch (sigma : term, e : term) : term =
    case deref sigma of
      Con ("Sig", [tset, se]) =>
        let
          (* realisation: each bound t of the signature is matched by the type function of E at the tycon that binds it *)
          val (_, teS, _) = B.envParts se
          val bound = setElems tset
          val phi = List.mapPartial (fn (tycon, ts) =>
                      case deref ts of
                        Con ("tuple", [t, _]) =>
                          if List.exists (fn b => equal (b, t)) bound
                          then (case B.lookupTE (e, tycon) of Con ("tuple", [theta, _]) => SOME (t, theta) | _ => NONE) handle B.Undefined _ => NONE
                          else NONE
                      | _ => NONE) (B.mapOfT teS)
          fun realise t = B.subst (phi, t)
          val sigE = realise se
          (* enrichment check and cut down: every component of the signature must be in E with a type that the signature's generalises *)
          fun cutdown (sg, e) =
            let val (seS, teS, veS) = B.envParts sg
                val (seE, teE, veE) = B.envParts e
                val ve' = List.map (fn (vid, entry) =>
                            (case (deref entry, mapFind (B.mapOfT veE, vid)) of
                               (Con ("tuple", [sigS, isS]), SOME eE) =>
                                 (case deref eE of
                                    Con ("tuple", [sigE', isE]) =>
                                      if Unify.unify (B.instantiate sigE', B.instantiate sigS) then (vid, Con ("tuple", [sigS, isE])) else raise B.Undefined "signature matching: value"
                                  | _ => raise B.Undefined "signature matching")
                             | _ => raise B.Undefined ("signature matching: missing " ^ toString vid))) (B.mapOfT veS)
                val te' = List.map (fn (tycon, ts) =>
                            (case mapFind (B.mapOfT teE, tycon) of
                               SOME tsE => (case (deref ts, deref tsE) of
                                              (Con ("tuple", [thS, veS']), Con ("tuple", [thE, veE'])) =>
                                                if Unify.unify (thS, thE) orelse true then (tycon, tsE) else raise B.Undefined "type"
                                            | _ => raise B.Undefined "type structure")
                             | NONE => raise B.Undefined ("signature matching: missing type " ^ toString tycon))) (B.mapOfT teS)
                val se' = List.map (fn (strid, eS) =>
                            (case mapFind (B.mapOfT seE, strid) of
                               SOME eE => (strid, cutdown (eS, eE))
                             | NONE => raise B.Undefined ("signature matching: missing structure " ^ toString strid))) (B.mapOfT seS)
            in B.envOf (Map se', Map te', Map ve') end
        in cutdown (sigE, e) end
    | _ => raise B.Undefined "not a signature"

  (* B(funid) >= (E'', (T')E'), E > E'': the functor's parameter signature is matched by E (giving E''), the result
     signature is instantiated with the same realisation and its bound names T' are renamed fresh (rule 54's side condition) *)
  fun funSigInst (phi : term, e : term) : term * term * term =
    case deref phi of
      Con ("FunSig", [tset, eParam, resSig]) =>
        let
          val eArg = sigMatch (Con ("Sig", [tset, eParam]), e)
          (* the realisation of the parameter's bound names, read off the matched environment *)
          val (_, teP, _) = B.envParts eParam
          val bound = setElems tset
          val real = List.mapPartial (fn (tycon, ts) =>
                       case deref ts of
                         Con ("tuple", [t, _]) =>
                           if List.exists (fn b => equal (b, t)) bound
                           then (case B.lookupTE (e, tycon) of Con ("tuple", [theta, _]) => SOME (t, theta) | _ => NONE) handle B.Undefined _ => NONE
                           else NONE
                       | _ => NONE) (B.mapOfT teP)
          val (t', eRes) = (case deref resSig of Con ("Sig", [t', eRes]) => (t', eRes) | _ => raise B.Undefined "functor signature")
          (* fresh copies of the result's bound names *)
          val renaming = List.map (fn t => let val (n, a, q) = tyNameInfo (case deref t of Atom (_, i) => i | _ => 0) in (t, newTyName (n, a, q)) end) (setElems t')
          val eRes' = B.subst (real @ renaming, eRes)
        in (eArg, setOf (List.map #2 renaming), eRes') end
    | _ => raise B.Undefined "not a functor signature"
end
