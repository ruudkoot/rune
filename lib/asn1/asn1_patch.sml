(* Implements: ASN1_PATCH *)
structure Asn1Patch :> ASN1_PATCH =
struct
  datatype operation =
      Add of {path : Asn1Path.path, tlv : Asn1.tlv}
    | Remove of {path : Asn1Path.path}
    | Replace of {path : Asn1Path.path, tlv : Asn1.tlv}
    | Move of {from : Asn1Path.path, path : Asn1Path.path}
    | Copy of {from : Asn1Path.path, path : Asn1Path.path}
    | Test of {path : Asn1Path.path, tlv : Asn1.tlv}

  type patch = operation list

  fun patchFail (code, msg) =
    raise Asn1Pos.Asn1Error {
      category = Asn1Pos.Path,
      code = code,
      message = msg,
      span = Asn1Pos.emptySpan,
      context = NONE
    }

  fun tagOfTlv (Asn1.TlvPrimitive {tag, ...}) = tag
    | tagOfTlv (Asn1.TlvConstructed {tag, ...}) = tag

  fun splitLast segs =
    case List.rev segs of
        [] => NONE
      | last :: revRest => SOME (List.rev revRest, last)

  fun insertChildAt (children, idx, newTlv) =
    let
      val n = length children
      val i = if idx < 0 then n + idx + 1 else idx
    in
      if i < 0 orelse i > n then
        patchFail ("E_PATCH_INDEX", "patch insert index out of bounds")
      else
        List.take (children, i) @ [newTlv] @ List.drop (children, i)
    end

  fun resolveChildIdx (children, i) =
    let
      val n = length children
      val idx = if i < 0 then n + i else i
    in
      if idx < 0 orelse idx >= n then NONE else SOME idx
    end

  fun updateTlvAt ([], t, f) = f t
    | updateTlvAt (segs, t, f) =
        let
          fun go ([], cur) = f cur
            | go (Asn1Path.PemIndex 0 :: rest, cur) = go (rest, cur)
            | go (Asn1Path.Index i :: rest, Asn1.TlvConstructed {tag, children}) =
                (case resolveChildIdx (children, i) of
                     NONE => patchFail ("E_PATCH_INDEX", "patch index out of bounds")
                   | SOME idx =>
                       let
                         fun repl (_, []) = []
                           | repl (k, c :: cs) =
                               if k = idx then go (rest, c) :: cs
                               else c :: repl (k + 1, cs)
                       in
                         Asn1.TlvConstructed {tag = tag, children = repl (0, children)}
                       end)
            | go (Asn1Path.ByTag tg :: rest, Asn1.TlvConstructed {tag, children}) =
                let
                  fun repl [] = patchFail ("E_PATCH_TAG", "no child matching tag " ^ Asn1Tag.toString tg)
                    | repl (c :: cs) =
                        if Asn1Tag.sameIdentity (tagOfTlv c, tg) then go (rest, c) :: cs
                        else c :: repl cs
                in
                  Asn1.TlvConstructed {tag = tag, children = repl children}
                end
            | go _ = patchFail ("E_PATCH_PATH", "patch requires concrete Index/ByTag path into constructed TLV")
        in
          go (segs, t)
        end

  fun addAt (p, newTlv, root) =
    case splitLast (Asn1Path.segments p) of
        NONE => newTlv
      | SOME (parentSegs, Asn1Path.Index i) =>
          updateTlvAt (parentSegs, root, fn nd =>
            case nd of
                Asn1.TlvConstructed {tag, children} =>
                  Asn1.TlvConstructed {tag = tag, children = insertChildAt (children, i, newTlv)}
              | Asn1.TlvPrimitive _ =>
                  patchFail ("E_PATCH_PRIM", "cannot add child to primitive TLV"))
      | SOME (_, Asn1Path.PemIndex 0) => newTlv
      | SOME _ => patchFail ("E_PATCH_ADD", "Add requires root or trailing child index")

  fun replaceAt (p, newTlv, root) =
    case Asn1Path.segments p of
        [] => newTlv
      | segs => updateTlvAt (segs, root, fn _ => newTlv)

  fun removeAt (p, root) =
    case splitLast (Asn1Path.segments p) of
        NONE => patchFail ("E_PATCH_ROOT", "cannot remove root TLV")
      | SOME (parentSegs, Asn1Path.Index i) =>
          updateTlvAt (parentSegs, root, fn nd =>
            case nd of
                Asn1.TlvConstructed {tag, children} =>
                  (case resolveChildIdx (children, i) of
                       NONE => patchFail ("E_PATCH_INDEX", "remove index out of bounds")
                     | SOME idx =>
                         let
                           fun drop (_, []) = []
                             | drop (k, c :: cs) = if k = idx then cs else c :: drop (k + 1, cs)
                         in
                           Asn1.TlvConstructed {tag = tag, children = drop (0, children)}
                         end)
              | Asn1.TlvPrimitive _ =>
                  patchFail ("E_PATCH_PRIM", "cannot remove child from primitive TLV"))
      | SOME (parentSegs, Asn1Path.ByTag tg) =>
          updateTlvAt (parentSegs, root, fn nd =>
            case nd of
                Asn1.TlvConstructed {tag, children} =>
                  let
                    fun drop [] = patchFail ("E_PATCH_TAG", "tag not found for Remove")
                      | drop (c :: cs) =
                          if Asn1Tag.sameIdentity (tagOfTlv c, tg) then cs else c :: drop cs
                  in
                    Asn1.TlvConstructed {tag = tag, children = drop children}
                  end
              | Asn1.TlvPrimitive _ =>
                  patchFail ("E_PATCH_PRIM", "cannot remove child from primitive TLV"))
      | SOME _ => patchFail ("E_PATCH_REMOVE", "Remove requires trailing Index or ByTag segment")

  fun getConcrete (p, t) =
    case Asn1Path.getTlv (p, t) of
        SOME v => v
      | NONE => patchFail ("E_PATCH_MISSING", "path not found: " ^ Asn1Path.toString p)

  fun isProperPrefix (a, b) =
    let
      val sa = Asn1Path.segments a
      val sb = Asn1Path.segments b
      fun segEq (x, y) = Asn1Path.equal (Asn1Path.fromSegments [x], Asn1Path.fromSegments [y])
      fun lp ([], _ :: _) = true
        | lp (x :: xs, y :: ys) = segEq (x, y) andalso lp (xs, ys)
        | lp _ = false
    in lp (sa, sb) end

  fun applyOp (op1, t) =
    case op1 of
        Add {path, tlv} => addAt (path, tlv, t)
      | Remove {path} => removeAt (path, t)
      | Replace {path, tlv} => replaceAt (path, tlv, t)
      | Move {from, path} =>
          if Asn1Path.equal (from, path) then
            (ignore (getConcrete (from, t)); t)
          else if isProperPrefix (from, path) then
            patchFail ("E_PATCH_MOVE_SELF", "cannot move node into its own descendant")
          else
            let
              val v = getConcrete (from, t)
              val t1 = removeAt (from, t)
            in
              addAt (path, v, t1)
            end
      | Copy {from, path} =>
          let val v = getConcrete (from, t)
          in addAt (path, v, t) end
      | Test {path, tlv} =>
          let val actual = getConcrete (path, t)
          in
            if Asn1.equalTlv (actual, tlv) then t
            else patchFail ("E_PATCH_TEST", "Test operation failed at path: " ^ Asn1Path.toString path)
          end

  fun apply (ops, t) = List.foldl applyOp t ops

  fun diff (beforeTlv, afterTlv) =
    let
      fun lp (prefix, a, b, accRev) =
        if Asn1.equalTlv (a, b) then accRev
        else
          case (a, b) of
              (Asn1.TlvConstructed {tag = ta, children = ca},
               Asn1.TlvConstructed {tag = tb, children = cb}) =>
                if Asn1Tag.sameIdentity (ta, tb) then
                  let
                    val na = length ca
                    val nb = length cb
                    val common = Int.min (na, nb)
                    fun walkCommon (i, xs, ys, acc) =
                      if i >= common then acc
                      else
                        case (xs, ys) of
                            (x :: xrest, y :: yrest) =>
                              walkCommon (i + 1, xrest, yrest,
                                          lp (Asn1Path.index (prefix, i), x, y, acc))
                          | _ => acc
                    val acc1 = walkCommon (0, ca, cb, accRev)
                    fun walkAdds (i, ys, acc) =
                      if i >= nb then acc
                      else
                        case ys of
                            y :: yrest =>
                              walkAdds (i + 1, yrest,
                                        Add {path = Asn1Path.index (prefix, i), tlv = y} :: acc)
                          | [] => acc
                    fun walkRemoves (i, acc) =
                      if i < nb then acc
                      else walkRemoves (i - 1, Remove {path = Asn1Path.index (prefix, i)} :: acc)
                  in
                    if nb > na then walkAdds (na, List.drop (cb, na), acc1)
                    else if na > nb then walkRemoves (na - 1, acc1)
                    else acc1
                  end
                else
                  Replace {path = prefix, tlv = b} :: accRev
            | _ => Replace {path = prefix, tlv = b} :: accRev
    in
      List.rev (lp (Asn1Path.root, beforeTlv, afterTlv, []))
    end

  fun applyDocOp (op1, d) =
    case op1 of
        Add {path, tlv} =>
          (case splitLast (Asn1Path.segments path) of
               NONE => Asn1Doc.setTlv (d, Asn1Path.root, tlv)
             | SOME ([], Asn1Path.PemIndex _) => Asn1Doc.setTlv (d, path, tlv)
             | SOME (parentSegs, Asn1Path.Index i) =>
                 let
                   val parentPath = Asn1Path.fromSegments parentSegs
                   val () =
                     case Asn1Doc.get (d, parentPath) of
                         SOME (Asn1.TlvConstructed {children, ...}) =>
                           let
                             val n = length children
                             val idx = if i < 0 then n + i + 1 else i
                           in
                             if idx < 0 orelse idx > n then
                               patchFail ("E_PATCH_INDEX", "patch insert index out of bounds")
                             else ()
                           end
                       | SOME (Asn1.TlvPrimitive _) =>
                           patchFail ("E_PATCH_PRIM", "cannot add child to primitive TLV")
                       | NONE =>
                           patchFail ("E_PATCH_MISSING", "parent path not found: " ^ Asn1Path.toString parentPath)
                 in
                   Asn1Doc.insertAt (d, parentPath, i, tlv)
                 end
             | SOME _ => patchFail ("E_PATCH_ADD", "Add on doc requires root or trailing child index"))
      | Remove {path} => Asn1Doc.delete (d, path)
      | Replace {path, tlv} => Asn1Doc.setTlv (d, path, tlv)
      | Move {from, path} =>
          (case Asn1Doc.get (d, from) of
               NONE => patchFail ("E_PATCH_MISSING", "source path not found: " ^ Asn1Path.toString from)
             | SOME t =>
                 if Asn1Path.equal (from, path) then d
                 else if isProperPrefix (from, path) then
                   patchFail ("E_PATCH_MOVE_SELF", "cannot move node into its own descendant")
                 else applyDocOp (Add {path = path, tlv = t}, Asn1Doc.delete (d, from)))
      | Copy {from, path} =>
          (case Asn1Doc.get (d, from) of
               NONE => patchFail ("E_PATCH_MISSING", "source path not found: " ^ Asn1Path.toString from)
             | SOME t => applyDocOp (Add {path = path, tlv = t}, d))
      | Test {path, tlv} =>
          (case Asn1Doc.get (d, path) of
               SOME actual =>
                 if Asn1.equalTlv (actual, tlv) then d
                 else patchFail ("E_PATCH_TEST", "Test failed at path: " ^ Asn1Path.toString path)
             | NONE => patchFail ("E_PATCH_MISSING", "test path not found: " ^ Asn1Path.toString path))

  fun applyDoc (ops, d) = List.foldl applyDocOp d ops

  fun diffDoc (beforeDoc, afterDoc) =
    diff (Asn1Doc.toTlv beforeDoc, Asn1Doc.toTlv afterDoc)

  fun applyValue cfg (ops, v) =
    Asn1.fromTlv cfg (apply (ops, Asn1.toTlv cfg v))

  fun diffValue cfg (beforeVal, afterVal) =
    diff (Asn1.toTlv cfg beforeVal, Asn1.toTlv cfg afterVal)
end
