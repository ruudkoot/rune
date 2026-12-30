(* WebAssembly binary module and LLVM relocatable object codec
   (docs/plans/lib/binfmt.md, M8).

   Implements: BINFMT_WASM *)
structure BinfmtWasm :> BINFMT_WASM =
struct
  structure E = BinfmtError

  type section = {id : int, customName : string option, data : Word8Vector.vector}
  type import_entry = {moduleName : string, fieldName : string, kind : int}
  type export_entry = {name : string, kind : int, index : int}
  type linking_symbol = {name : string, kind : int, flags : int}
  type wasm = {version : int, sections : section list, imports : import_entry list, exports : export_entry list, linkingSymbols : linking_symbol list}

  val maxIntInf : IntInf.int = IntInf.fromInt (Option.getOpt (Int.maxInt, 1073741823))
  val maxU32Inf : IntInf.int =
    case IntInf.fromString "4294967295" of
      SOME x => x
    | NONE => IntInf.fromInt 2147483647

  fun isWasm (v : Word8Vector.vector) : bool =
    Word8Vector.length v >= 8
    andalso Word8Vector.sub (v, 0) = 0wx00 andalso Word8Vector.sub (v, 1) = 0wx61
    andalso Word8Vector.sub (v, 2) = 0wx73 andalso Word8Vector.sub (v, 3) = 0wx6D

  fun subVec (v, s, len) =
    if len <= 0 orelse s < 0 orelse s >= Word8Vector.length v then Word8Vector.fromList []
    else Word8VectorSlice.vector (Word8VectorSlice.slice (v, s, SOME (Int.min (len, Word8Vector.length v - s))))

  fun rdByte (v, p, limEnd) =
    if p < 0 orelse p >= limEnd then
      E.failAt (E.TruncatedData, "WASM-TRUNC", SOME p, "truncated WASM section")
    else Binary.getU8 (v, p)

  fun hasLebEnd (v, p, limEnd, maxB) =
    let
      fun ck i =
        if i >= maxB orelse p + i >= limEnd then false
        else if Word8.andb (Word8Vector.sub (v, p + i), 0wx80) = 0w0 then true
        else ck (i + 1)
    in p >= 0 andalso ck 0 end

  fun rdUleb (v, p, limEnd) =
    if not (hasLebEnd (v, p, limEnd, 5)) then
      E.failAt (E.InvalidSection, "WASM-ULEB", SOME p, "malformed WASM ULEB128")
    else
      case Leb128.decodeUnsigned (v, p) of
        SOME (x, p') =>
          if p' > limEnd orelse IntInf.< (x, IntInf.fromInt 0) orelse IntInf.> (x, maxU32Inf) orelse IntInf.> (x, maxIntInf) then
            E.failAt (E.InvalidSection, "WASM-ULEB", SOME p, "WASM ULEB128 out of range")
          else (IntInf.toInt x, p')
      | NONE => E.failAt (E.InvalidSection, "WASM-ULEB", SOME p, "malformed WASM ULEB128")

  fun skipUleb64 (v, p, limEnd) =
    if not (hasLebEnd (v, p, limEnd, 10)) then
      E.failAt (E.InvalidSection, "WASM-ULEB", SOME p, "malformed WASM ULEB128")
    else
      case Leb128.decodeUnsigned (v, p) of
        SOME (_, p') =>
          if p' > limEnd then E.failAt (E.TruncatedData, "WASM-TRUNC", SOME p, "truncated WASM ULEB128")
          else p'
      | NONE => E.failAt (E.InvalidSection, "WASM-ULEB", SOME p, "malformed WASM ULEB128")

  fun rdStr (v, p, limEnd) =
    let
      val (l, p1) = rdUleb (v, p, limEnd)
      val () =
        if l < 0 orelse l > limEnd - p1 then
          E.failAt (E.TruncatedData, "WASM-STR", SOME p, "truncated WASM string")
        else ()
    in
      (Byte.bytesToString (subVec (v, p1, l)), p1 + l)
    end

  fun skipLimits (v, q, limEnd) =
    let
      val flags = rdByte (v, q, limEnd)
      val hasMax = (flags mod 2) = 1
      val is64 = ((flags div 4) mod 2) = 1
      fun skipOne p = if is64 then skipUleb64 (v, p, limEnd) else #2 (rdUleb (v, p, limEnd))
      val q1 = skipOne (q + 1)
    in
      if hasMax then skipOne q1 else q1
    end

  fun parseImports (lim : BinfmtLimits.limits, v : Word8Vector.vector) : import_entry list =
    let
      val n = Word8Vector.length v
      fun go () =
        if n = 0 then []
        else
          let
            val (cnt, p0) = rdUleb (v, 0, n)
            val () =
              if cnt > #maxSymbols lim then
                E.fail (E.LimitExceeded, "WASM-IMPS", "WASM import count exceeds maxSymbols")
              else ()
            fun lp (i, p, acc) =
              if i >= cnt then List.rev acc
              else
                let
                  val (modNm, p1) = rdStr (v, p, n)
                  val (fldNm, p2) = rdStr (v, p1, n)
                  val k = rdByte (v, p2, n)
                  val p3 =
                    if k = 0 then #2 (rdUleb (v, p2 + 1, n))
                    else if k = 1 then
                      let val _ = rdByte (v, p2 + 1, n)
                      in skipLimits (v, p2 + 2, n) end
                    else if k = 2 then skipLimits (v, p2 + 1, n)
                    else if k = 3 then
                      let val _ = rdByte (v, p2 + 1, n)
                          val _ = rdByte (v, p2 + 2, n)
                      in p2 + 3 end
                    else if k = 4 then
                      let val _ = rdByte (v, p2 + 1, n)
                      in #2 (rdUleb (v, p2 + 2, n)) end
                    else E.failAt (E.InvalidSection, "WASM-IMP", SOME p2, "unknown WASM import kind")
                in
                  lp (i + 1, p3, {moduleName = modNm, fieldName = fldNm, kind = k} :: acc)
                end
          in lp (0, p0, []) end
    in
      go ()
      handle ex as E.Error {kind = E.LimitExceeded, ...} => raise ex
           | ex as E.Error _ => if #mode lim = BinfmtLimits.Strict then raise ex else []
           | _ => if #mode lim = BinfmtLimits.Strict then
                    E.fail (E.InvalidSection, "WASM-IMP", "malformed WASM import section")
                  else []
    end

  fun parseExports (lim : BinfmtLimits.limits, v : Word8Vector.vector) : export_entry list =
    let
      val n = Word8Vector.length v
      fun go () =
        if n = 0 then []
        else
          let
            val (cnt, p0) = rdUleb (v, 0, n)
            val () =
              if cnt > #maxSymbols lim then
                E.fail (E.LimitExceeded, "WASM-EXPS", "WASM export count exceeds maxSymbols")
              else ()
            fun lp (i, p, acc) =
              if i >= cnt then List.rev acc
              else
                let
                  val (nm, p1) = rdStr (v, p, n)
                  val k = rdByte (v, p1, n)
                  val (idx, p2) = rdUleb (v, p1 + 1, n)
                in lp (i + 1, p2, {name = nm, kind = k, index = idx} :: acc) end
          in lp (0, p0, []) end
    in
      go ()
      handle ex as E.Error {kind = E.LimitExceeded, ...} => raise ex
           | ex as E.Error _ => if #mode lim = BinfmtLimits.Strict then raise ex else []
           | _ => if #mode lim = BinfmtLimits.Strict then
                    E.fail (E.InvalidSection, "WASM-EXP", "malformed WASM export section")
                  else []
    end

  fun parseLinkingSymbols (lim : BinfmtLimits.limits, v : Word8Vector.vector) : linking_symbol list =
    let
      val n = Word8Vector.length v
      fun go () =
        if n = 0 then []
        else
          let
            val (ver, p0) = rdUleb (v, 0, n)
            fun walkSubs (p, totalSyms, acc) =
              if p >= n orelse ver <> 2 then List.rev acc
              else
                let
                  val st = rdByte (v, p, n)
                  val (slen, p1) = rdUleb (v, p + 1, n)
                  val () =
                    if slen < 0 orelse slen > n - p1 then
                      E.failAt (E.TruncatedData, "WASM-LINK", SOME p, "truncated WASM linking subsection")
                    else ()
                  val sEnd = p1 + slen
                in
                  if st = 8 then (* WASM_SYMBOL_TABLE *)
                    let
                      val (cnt, q0) = rdUleb (v, p1, sEnd)
                      val () =
                        if cnt > #maxSymbols lim orelse totalSyms > #maxSymbols lim - cnt then
                          E.fail (E.LimitExceeded, "WASM-SYMS", "WASM linking symbol count exceeds maxSymbols")
                        else ()
                      fun lpS (i, q, sAcc) =
                        if i >= cnt then sAcc
                        else
                          let
                            val k = rdByte (v, q, sEnd)
                            val (fl, q1) = rdUleb (v, q + 1, sEnd)
                            val isUndef = ((fl div 16) mod 2) = 1
                            val hasExplicitName = ((fl div 64) mod 2) = 1
                          in
                            if k = 0 orelse k = 2 orelse k = 4 orelse k = 5 then (* func/global/event/table *)
                              let
                                val (_, q2) = rdUleb (v, q1, sEnd)
                                val (nm, q3) =
                                  if (not isUndef) orelse hasExplicitName then rdStr (v, q2, sEnd)
                                  else ("", q2)
                              in lpS (i + 1, q3, if nm <> "" then {name = nm, kind = k, flags = fl} :: sAcc else sAcc) end
                            else if k = 1 then (* data *)
                              let
                                val (nm, q2) = rdStr (v, q1, sEnd)
                                val q3 =
                                  if not isUndef then
                                    let
                                      val (_, a) = rdUleb (v, q2, sEnd)
                                      val (_, b) = rdUleb (v, a, sEnd)
                                      val (_, c) = rdUleb (v, b, sEnd)
                                    in c end
                                  else q2
                              in lpS (i + 1, q3, {name = nm, kind = k, flags = fl} :: sAcc) end
                            else if k = 3 then (* section *)
                              let val (_, q2) = rdUleb (v, q1, sEnd) in lpS (i + 1, q2, sAcc) end
                            else E.failAt (E.InvalidSymbol, "WASM-SYM", SOME q, "unknown WASM linking symbol kind")
                          end
                    in walkSubs (sEnd, totalSyms + cnt, lpS (0, q0, acc)) end
                  else walkSubs (sEnd, totalSyms, acc)
                end
          in walkSubs (p0, 0, []) end
    in
      go ()
      handle ex as E.Error {kind = E.LimitExceeded, ...} => raise ex
           | ex as E.Error _ => if #mode lim = BinfmtLimits.Strict then raise ex else []
           | _ => if #mode lim = BinfmtLimits.Strict then
                    E.fail (E.InvalidSection, "WASM-LINK", "malformed WASM linking section")
                  else []
    end

  fun parse (lim : BinfmtLimits.limits) (v : Word8Vector.vector) : wasm =
    let
      val n = Word8Vector.length v
      val () =
        if #maxFileBytes lim < 0 orelse n > #maxFileBytes lim then
          E.fail (E.LimitExceeded, "WASM-SIZE", "WASM exceeds maxFileBytes")
        else if #maxSections lim < 0 orelse #maxSymbols lim < 0 then
          E.fail (E.LimitExceeded, "WASM-LIM", "negative WASM resource limit")
        else if not (isWasm v) then
          E.failAt (E.InvalidMagic, "WASM-MAG", SOME 0, "expected \\0asm header")
        else ()
      val ver = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, 4)), 1)
      fun walk (p, cnt, acc) =
        if p >= n then List.rev acc
        else if cnt >= #maxSections lim then E.fail (E.LimitExceeded, "WASM-SECS", "WASM section count exceeded")
        else
          let
            val id = rdByte (v, p, n)
            val (sz, p1) = rdUleb (v, p + 1, n)
            val () =
              if sz < 0 orelse sz > n - p1 then
                E.failAt (E.TruncatedData, "WASM-TRUNC", SOME p, "truncated WASM section")
              else ()
            val secBytes = subVec (v, p1, sz)
            val (cName, body) =
              if id = 0 then
                let val (nm, p2) = rdStr (secBytes, 0, sz)
                in (SOME nm, subVec (secBytes, p2, sz - p2)) end
              else (NONE, secBytes)
          in walk (p1 + sz, cnt + 1, {id = id, customName = cName, data = body} :: acc) end
      val secs = walk (8, 0, [])
      val imps = case List.find (fn s => #id s = 2) secs of SOME s => parseImports (lim, #data s) | NONE => []
      val exps = case List.find (fn s => #id s = 7) secs of SOME s => parseExports (lim, #data s) | NONE => []
      val lsyms = case List.find (fn s => #customName s = SOME "linking") secs of SOME s => parseLinkingSymbols (lim, #data s) | NONE => []
    in {version = ver, sections = secs, imports = imps, exports = exps, linkingSymbols = lsyms} end

  fun encode (secs : section list) : Word8Vector.vector =
    let
      val b = ByteBuf.new 256
      val () = ByteBuf.pushBytes (b, Word8Vector.fromList [0w0, 0wx61, 0wx73, 0wx6D, 0w1, 0w0, 0w0, 0w0])
      val () = List.app (fn {id, customName, data} =>
        let
          val () =
            if id < 0 orelse id > 255 then
              E.fail (E.InvalidSection, "WASM-ID", "WASM section id out of range 0..255")
            else ()
          val payload =
            if id = 0 then
              let
                val nm = Option.getOpt (customName, "")
                val nb = Byte.stringToBytes nm
                val sb = ByteBuf.new (5 + Word8Vector.length nb + Word8Vector.length data)
                val () = (
                  Leb128.pushUnsigned (sb, IntInf.fromInt (Word8Vector.length nb));
                  ByteBuf.pushBytes (sb, nb);
                  ByteBuf.pushBytes (sb, data)
                )
              in ByteBuf.toVector sb end
            else data
        in
          ByteBuf.pushIntByte (b, id);
          Leb128.pushUnsigned (b, IntInf.fromInt (Word8Vector.length payload));
          ByteBuf.pushBytes (b, payload)
        end) secs
    in ByteBuf.toVector b end
end
