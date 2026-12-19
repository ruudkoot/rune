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

  fun isWasm (v : Word8Vector.vector) : bool =
    Word8Vector.length v >= 8
    andalso Word8Vector.sub (v, 0) = 0wx00 andalso Word8Vector.sub (v, 1) = 0wx61
    andalso Word8Vector.sub (v, 2) = 0wx73 andalso Word8Vector.sub (v, 3) = 0wx6D

  fun subVec (v, s, len) =
    if len <= 0 orelse s < 0 orelse s >= Word8Vector.length v then Word8Vector.fromList []
    else Word8VectorSlice.vector (Word8VectorSlice.slice (v, s, SOME (Int.min (len, Word8Vector.length v - s))))

  fun hasLebEnd (v, p, maxB) =
    let
      val n = Word8Vector.length v
      fun ck i =
        if i >= maxB orelse p + i >= n then false
        else if Word8.andb (Word8Vector.sub (v, p + i), 0wx80) = 0w0 then true
        else ck (i + 1)
    in p >= 0 andalso ck 0 end

  fun rdUleb (v, p) =
    if not (hasLebEnd (v, p, 5)) then E.failAt (E.InvalidSection, "WASM-ULEB", SOME p, "malformed WASM ULEB128")
    else
      case Leb128.decodeUnsigned (v, p) of
        SOME (x, p') => (IntInf.toInt x, p')
      | NONE => E.failAt (E.InvalidSection, "WASM-ULEB", SOME p, "malformed WASM ULEB128")

  fun rdStr (v, p) =
    let val (l, p1) = rdUleb (v, p)
    in (Byte.bytesToString (subVec (v, p1, l)), p1 + l) end

  fun parseExports (v : Word8Vector.vector) : export_entry list =
    let
      val n = Word8Vector.length v
      val (cnt, p0) = if n = 0 then (0, 0) else rdUleb (v, 0)
      fun lp (i, p, acc) =
        if i >= cnt orelse p >= n then List.rev acc
        else
          let val (nm, p1) = rdStr (v, p)
              val k = Binary.getU8 (v, p1)
              val (idx, p2) = rdUleb (v, p1 + 1)
          in lp (i + 1, p2, {name = nm, kind = k, index = idx} :: acc) end
    in lp (0, p0, []) end handle _ => []

  fun parseLinkingSymbols (v : Word8Vector.vector) : linking_symbol list =
    let
      val n = Word8Vector.length v
      val (ver, p0) = if n = 0 then (0, 0) else rdUleb (v, 0)
      fun walkSubs (p, acc) =
        if p >= n orelse ver <> 2 then List.rev acc
        else
          let val st = Binary.getU8 (v, p)
              val (slen, p1) = rdUleb (v, p + 1)
              val sEnd = Int.min (n, p1 + slen)
          in
            if st = 8 then (* WASM_SYMBOL_TABLE *)
              let
                val (cnt, q0) = rdUleb (v, p1)
                fun lpS (i, q, sAcc) =
                  if i >= cnt orelse q >= sEnd then sAcc
                  else
                    let
                      val k = Binary.getU8 (v, q)
                      val (fl, q1) = rdUleb (v, q + 1)
                      val isUndef = ((fl div 16) mod 2) = 1
                      val hasExplicitName = ((fl div 64) mod 2) = 1
                    in
                      if k = 0 orelse k = 2 orelse k = 4 orelse k = 5 then (* func/global/event/table *)
                        let
                          val (_, q2) = rdUleb (v, q1)
                          val (nm, q3) = if (not isUndef) orelse hasExplicitName then rdStr (v, q2) else ("", q2)
                        in lpS (i + 1, q3, if nm <> "" then {name = nm, kind = k, flags = fl} :: sAcc else sAcc) end
                      else if k = 1 then (* data *)
                        let
                          val (nm, q2) = rdStr (v, q1)
                          val q3 =
                            if not isUndef then
                              let val (_, a) = rdUleb (v, q2) val (_, b) = rdUleb (v, a) val (_, c) = rdUleb (v, b) in c end
                            else q2
                        in lpS (i + 1, q3, {name = nm, kind = k, flags = fl} :: sAcc) end
                      else if k = 3 then (* section *)
                        let val (_, q2) = rdUleb (v, q1) in lpS (i + 1, q2, sAcc) end
                      else sAcc
                    end
              in walkSubs (sEnd, lpS (0, q0, acc)) end
            else walkSubs (sEnd, acc)
          end
    in walkSubs (p0, []) end handle _ => []

  fun parse (lim : BinfmtLimits.limits) (v : Word8Vector.vector) : wasm =
    let
      val n = Word8Vector.length v
      val () =
        if n > #maxFileBytes lim then E.fail (E.LimitExceeded, "WASM-SIZE", "WASM exceeds maxFileBytes")
        else if not (isWasm v) then E.failAt (E.InvalidMagic, "WASM-MAG", SOME 0, "expected \\0asm header")
        else ()
      val ver = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, 4)), 1)
      fun walk (p, cnt, acc) =
        if p >= n then List.rev acc
        else if cnt >= #maxSections lim then E.fail (E.LimitExceeded, "WASM-SECS", "WASM section count exceeded")
        else
          let
            val id = Binary.getU8 (v, p)
            val (sz, p1) = rdUleb (v, p + 1)
            val () = if p1 + sz > n then E.failAt (E.TruncatedData, "WASM-TRUNC", SOME p, "truncated WASM section") else ()
            val (cName, body) =
              if id = 0 then
                let val (nm, p2) = rdStr (v, p1)
                in (SOME nm, subVec (v, p2, Int.max (0, p1 + sz - p2))) end
              else (NONE, subVec (v, p1, sz))
          in walk (p1 + sz, cnt + 1, {id = id, customName = cName, data = body} :: acc) end
      val secs = walk (8, 0, [])
      val exps = case List.find (fn s => #id s = 7) secs of SOME s => parseExports (#data s) | NONE => []
      val lsyms = case List.find (fn s => #customName s = SOME "linking") secs of SOME s => parseLinkingSymbols (#data s) | NONE => []
    in {version = ver, sections = secs, imports = [], exports = exps, linkingSymbols = lsyms} end

  fun encode (secs : section list) : Word8Vector.vector =
    let
      val b = ByteBuf.new 256
      val () = (ByteBuf.pushBytes (b, Word8Vector.fromList [0w0, 0wx61, 0wx73, 0wx6D, 0w1, 0w0, 0w0, 0w0]))
      val () = List.app (fn {id, customName, data} =>
        let
          val payload =
            case customName of
              SOME nm =>
                let val nb = Byte.stringToBytes nm
                    val sb = ByteBuf.new (5 + Word8Vector.length nb + Word8Vector.length data)
                    val () = (Leb128.pushUnsigned (sb, IntInf.fromInt (Word8Vector.length nb)); ByteBuf.pushBytes (sb, nb); ByteBuf.pushBytes (sb, data))
                in ByteBuf.toVector sb end
            | NONE => data
        in
          ByteBuf.pushIntByte (b, id);
          Leb128.pushUnsigned (b, IntInf.fromInt (Word8Vector.length payload));
          ByteBuf.pushBytes (b, payload)
        end) secs
    in ByteBuf.toVector b end
end
