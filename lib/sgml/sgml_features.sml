(* Optional ISO 8879 feature engines: RANK, DATATAG, LINK (SIMPLE/IMPLICIT/
   EXPLICIT + IDLINK/USELINK), CONCUR (concurrent DTD instances), and SCOPE
   INSTANCE syntax switching. *)
structure SgmlFeatures =
struct
  structure M = SgmlModel

  (* ---- RANK (ISO 8879 Clause 7.3.1.2 / 11.2.1) ---- *)

  type rank_state = string StringMap.map

  val emptyRank : rank_state = StringMap.empty

  fun recordRank (dtd : M.dtd_data, rst : rank_state, gi : string) : rank_state =
    case StringMap.find (#elements dtd, gi) of
      SOME {rankStem = SOME stem, rankSuffix = SOME suf, ...} =>
        StringMap.insert (rst, stem, suf)
    | _ => rst

  fun resolveRankGi (dtd : M.dtd_data, rst : rank_state, gi : string) : string =
    if StringMap.member (#elements dtd, gi) then gi
    else
      case StringMap.find (#rankStems dtd, gi) of
        NONE => gi
      | SOME pairs =>
          (case StringMap.find (rst, gi) of
             SOME suf => gi ^ suf
           | NONE =>
               (case pairs of
                  (firstGi, _) :: _ => firstGi
                | [] => gi))

  (* ---- DATATAG (ISO 8879 Clause 7.3.1.1 / 11.2.4.1) ---- *)

  (* Given active parent GI's DataTag templates and current element GI, search
     `text` from byte `startIdx` for the earliest matching template string.
     Returns `SOME (matchIdx, matchLen, nextGi)` if matched. *)
  fun findDataTag (dtd : M.dtd_data, parentGi : string, curGi : string, text : string, startIdx : int)
      : (int * int * string) option =
    case StringMap.find (#dataTags dtd, parentGi) of
      NONE => NONE
    | SOME entries =>
        let
          val templates =
            List.concat (List.map (fn (g, ts) => if g = curGi then ts else []) entries)
        in
          if null templates then NONE
          else
            let
              val n = String.size text
              fun matchAt (i, pat) =
                let
                  val pn = String.size pat
                  fun lp k =
                    if k >= pn then true
                    else if String.sub (text, i + k) = String.sub (pat, k) then lp (k + 1)
                    else false
                in pn > 0 andalso i + pn <= n andalso lp 0
                end
              fun scan i =
                if i >= n then NONE
                else
                  let
                    fun tryT [] = scan (i + 1)
                      | tryT (t :: ts) =
                          if matchAt (i, t) then SOME (i, String.size t, curGi)
                          else tryT ts
                  in tryT templates
                  end
            in scan startIdx
            end
        end

  (* ---- LINK (ISO 8879 Clause 12: SIMPLE, IMPLICIT, EXPLICIT) ---- *)

  type active_link = {
    decl : M.linktype_decl,
    currentSet : string
  }

  type link_state = active_link list

  fun initLinks (ltypes : M.linktype_decl list, activeNames : string list) : link_state =
    let
      val activeSet =
        List.map Ascii.toUpper activeNames
      fun keep (lt : M.linktype_decl) =
        null activeSet orelse List.exists (fn a => a = Ascii.toUpper (#name lt)) activeSet
    in
      List.map (fn lt => {decl = lt, currentSet = "#INITIAL"})
               (List.filter keep ltypes)
    end

  fun setUseLink (ls : link_state, linkType : string, setOpt : string option) : link_state =
    let
      val target = Ascii.toUpper linkType
      val nextSet = Option.getOpt (setOpt, "#INITIAL")
    in
      List.map (fn al =>
        if Ascii.toUpper (#name (#decl al)) = target then
          {decl = #decl al, currentSet = nextSet}
        else al) ls
    end

  (* Evaluate all active LPDs on opening element `gi` with optional `idOpt`.
     Returns `(linkAttrsByType, explicitResultGiOpt, updatedLinkState)`. *)
  fun applyLinkOnStart (ls : link_state, gi : string, idOpt : string option)
      : (string * (string * string) list) list * string option * link_state =
    let
      fun findRule (rules : M.link_rule list) =
        List.find (fn r => #sourceGi r = gi) rules

      fun findSetRules (sets : (string * M.link_rule list) list, sname : string) =
        case List.find (fn (sn, _) => sn = sname) sets of
          SOME (_, rs) => rs
        | NONE =>
            (case List.find (fn (sn, _) => sn = "#INITIAL") sets of
               SOME (_, rs) => rs
             | NONE => [])

      fun stepOne (al : active_link, (attrAcc, resGiAcc, stAcc)) =
        let
          val lt = #decl al
          (* Check IDLINK first if element has an ID attribute. *)
          val idRuleOpt =
            case idOpt of
              NONE => NONE
            | SOME idv =>
                (case List.find (fn (k, _) => k = idv) (#idLinks lt) of
                   SOME (_, r :: _) => SOME r
                 | _ => NONE)
          val setRuleOpt =
            case idRuleOpt of
              SOME _ => idRuleOpt
            | NONE => findRule (findSetRules (#linkSets lt, #currentSet al))
          (* Merge link ATTLIST defaults for this GI/linktype. *)
          val attDefaults =
            case List.find (fn (k, _) => k = gi) (#attlists lt) of
              SOME (_, adecls) =>
                List.mapPartial (fn (ad : M.attr_decl) =>
                  case #default ad of
                    M.Default v => SOME (#name ad, v)
                  | M.Fixed v => SOME (#name ad, v)
                  | _ => NONE) adecls
            | NONE => []
          fun mergePairs (base, extra) =
            List.foldl (fn ((k, v), acc) =>
              if List.exists (fn (k0, _) => k0 = k) acc then
                List.map (fn (k0, v0) => if k0 = k then (k, v) else (k0, v0)) acc
              else acc @ [(k, v)]) base extra
        in
          case setRuleOpt of
            NONE =>
              let
                val attrAcc' =
                  if null attDefaults then attrAcc
                  else (#name lt, attDefaults) :: attrAcc
              in (attrAcc', resGiAcc, al :: stAcc)
              end
          | SOME r =>
              let
                val merged = mergePairs (attDefaults, #linkAttrs r)
                val attrAcc' =
                  if null merged then attrAcc
                  else (#name lt, merged) :: attrAcc
                val resGiAcc' =
                  case #resultGi r of
                    SOME rg => SOME rg
                  | NONE => resGiAcc
                val nextSet =
                  case #postLinkSet r of
                    SOME ps => ps
                  | NONE => #currentSet al
              in
                (attrAcc', resGiAcc', {decl = lt, currentSet = nextSet} :: stAcc)
              end
        end

      val (attrsRev, resGiOpt, stRev) = List.foldl stepOne ([], NONE, []) ls
    in
      (List.rev attrsRev, resGiOpt, List.rev stRev)
    end
end
