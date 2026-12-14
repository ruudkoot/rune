(* Implements: ASN1_CURSOR *)
structure Asn1Cursor :> ASN1_CURSOR =
struct
  (* Clean Huet zipper layered directly over `Asn1Doc.doc` and `Asn1Path.segment`
     for O(1) step navigation while preserving exact lossless CST sharing. *)
  type cursor = {
    doc : Asn1Doc.doc,
    pemIdx : int option,
    indicesRev : int list (* reversed list of 0-based child indices from root *)
  }

  fun curPath ({pemIdx, indicesRev, ...} : cursor) =
    let
      val base = case pemIdx of SOME k => [Asn1Path.PemIndex k] | NONE => []
      val steps = List.map Asn1Path.Index (List.rev indicesRev)
    in Asn1Path.fromSegments (base @ steps) end

  fun fromDoc d : cursor =
    {doc = d, pemIdx = if Asn1Doc.isPem d then SOME 0 else NONE, indicesRev = []}

  fun fromPemBlock (d, idx) =
    if Asn1Doc.isPem d andalso idx >= 0 andalso idx < Asn1Doc.pemBlockCount d then
      SOME {doc = d, pemIdx = SOME idx, indicesRev = []}
    else NONE

  fun toDoc ({doc, ...} : cursor) = doc

  fun node c =
    case Asn1Doc.get (#doc c, curPath c) of
        SOME t => t
      | NONE => raise Fail "Asn1Cursor invariant violated"

  fun tagOfTlv (Asn1.TlvPrimitive {tag, ...}) = tag
    | tagOfTlv (Asn1.TlvConstructed {tag, ...}) = tag

  fun tag c = tagOfTlv (node c)

  fun rawBytes c =
    case Asn1Doc.rawSlice (#doc c, curPath c) of
        SOME bv => bv
      | NONE => Asn1.encodeTlvDer (node c)

  val path = curPath
  fun depth ({indicesRev, ...} : cursor) = length indicesRev

  fun up ({doc, pemIdx, indicesRev} : cursor) =
    case indicesRev of
        [] => NONE
      | _ :: rest => SOME {doc = doc, pemIdx = pemIdx, indicesRev = rest}

  fun top ({doc, pemIdx, ...} : cursor) = {doc = doc, pemIdx = pemIdx, indicesRev = []}

  fun childrenOf c =
    case node c of
        Asn1.TlvConstructed {children, ...} => children
      | Asn1.TlvPrimitive _ => []

  fun nthChild (c as {doc, pemIdx, indicesRev}, i) =
    let
      val ch = childrenOf c
      val n = length ch
      val idx = if i < 0 then n + i else i
    in
      if idx < 0 orelse idx >= n then NONE
      else SOME {doc = doc, pemIdx = pemIdx, indicesRev = idx :: indicesRev}
    end

  fun firstChild c = nthChild (c, 0)
  fun lastChild c = nthChild (c, ~1)

  fun findTag (c as {doc, pemIdx, indicesRev}, tg) =
    let
      val ch = childrenOf c
      fun lp _ [] = NONE
        | lp i (t :: ts) =
            if Asn1Tag.sameIdentity (tagOfTlv t, tg) then
              SOME {doc = doc, pemIdx = pemIdx, indicesRev = i :: indicesRev}
            else lp (i + 1) ts
    in lp 0 ch end

  fun nextSibling (c as {indicesRev, ...}) =
    case (indicesRev, up c) of
        (i :: _, SOME p) => nthChild (p, i + 1)
      | _ => NONE

  fun prevSibling (c as {indicesRev, ...}) =
    case (indicesRev, up c) of
        (i :: _, SOME p) => if i > 0 then nthChild (p, i - 1) else NONE
      | _ => NONE

  fun goto (d, p) =
    let
      val segs = Asn1Path.segments p
      val (startOpt, rest0) =
        case segs of
            Asn1Path.PemIndex k :: rest => (fromPemBlock (d, k), rest)
          | _ => (SOME (fromDoc d), segs)
      fun walk (_, []) = NONE
        | walk (c, seg :: more) =
            let
              val nextOpt =
                case seg of
                    Asn1Path.Index i => nthChild (c, i)
                  | Asn1Path.ByTag tg => findTag (c, tg)
                  | _ => NONE
            in
              case (nextOpt, more) of
                  (NONE, _) => NONE
                | (SOME c', []) => SOME c'
                | (SOME c', _) => walk (c', more)
            end
    in
      case (startOpt, rest0) of
          (NONE, _) => NONE
        | (SOME c0, []) => SOME c0
        | (SOME c0, _) => walk (c0, rest0)
    end

  fun replaceTlv (c, t) =
    {doc = Asn1Doc.setTlv (#doc c, curPath c, t), pemIdx = #pemIdx c, indicesRev = #indicesRev c}

  fun replaceValue (c, v) =
    {doc = Asn1Doc.setValue (#doc c, curPath c, v), pemIdx = #pemIdx c, indicesRev = #indicesRev c}

  fun modifyTlv (c, f) =
    {doc = Asn1Doc.modifyTlv (#doc c, curPath c, f), pemIdx = #pemIdx c, indicesRev = #indicesRev c}

  fun insertBefore (c as {doc, pemIdx, indicesRev}, t) =
    case (indicesRev, up c) of
        (i :: rest, SOME p) =>
          let val d' = Asn1Doc.insertAt (doc, curPath p, i, t)
          in {doc = d', pemIdx = pemIdx, indicesRev = (i + 1) :: rest} end
      | _ => Asn1Cst.cstFail (Asn1Pos.Path, "E_INSERT_ROOT", "cannot insert sibling before root TLV", 0)

  fun insertAfter (c as {doc, pemIdx, indicesRev}, t) =
    case (indicesRev, up c) of
        (i :: rest, SOME p) =>
          let val d' = Asn1Doc.insertAt (doc, curPath p, i + 1, t)
          in {doc = d', pemIdx = pemIdx, indicesRev = i :: rest} end
      | _ => Asn1Cst.cstFail (Asn1Pos.Path, "E_INSERT_ROOT", "cannot insert sibling after root TLV", 0)

  fun appendChild (c, t) =
    {doc = Asn1Doc.appendChild (#doc c, curPath c, t), pemIdx = #pemIdx c, indicesRev = #indicesRev c}

  fun delete c =
    case up c of
        NONE => NONE
      | SOME p =>
          let val d' = Asn1Doc.delete (#doc c, curPath c)
          in SOME {doc = d', pemIdx = #pemIdx p, indicesRev = #indicesRev p} end

  fun reencodeDer c =
    {doc = Asn1Doc.reencodeDerAt (#doc c, curPath c), pemIdx = #pemIdx c, indicesRev = #indicesRev c}
end
