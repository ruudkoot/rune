(* Pure-SML Unicode UAX #9 Bidirectional Algorithm, UAX #24 Script
   Itemization, and UAX #14 Line Breaking delegating to `lib/unicode`
   (`Bidi`, `LineBreak`, and `Script`). *)

(* Implements: FONT_BIDI *)
structure FontBidi :> FONT_BIDI =
struct
  datatype base_dir = DirAuto | DirLtr | DirRtl
  datatype dir = Ltr | Rtl
  datatype break_kind = BreakMandatory | BreakAllowed | BreakProhibited

  type bidi_run = {
    startByte : int,
    endByte : int,
    level : int,
    dir : dir,
    script : string
  }

  fun toBidiBaseDir DirAuto = Bidi.DirAuto
    | toBidiBaseDir DirLtr = Bidi.DirLtr
    | toBidiBaseDir DirRtl = Bidi.DirRtl

  fun mirrorCodepoint (cp : int) : int option = Bidi.mirrorCodepoint cp

  fun scriptOf (cp : int) : string = Script.script cp

  fun itemize (baseDir : base_dir) (s : string) : {baseLevel : int, runs : bidi_run list} =
    let
      val nBytes = String.size s
      fun decode (i, acc) =
        if i >= nBytes then Vector.fromList (List.rev acc)
        else
          let val (cp, len) = Utf8.next (s, i)
          in decode (i + len, (cp, i, i + len) :: acc) end
      val chars = decode (0, [])
      val n = Vector.length chars
    in
      if n = 0 then
        {baseLevel = (case baseDir of DirRtl => 1 | _ => 0), runs = []}
      else
        let
          val cps = Vector.tabulate (n, fn i => #1 (Vector.sub (chars, i)))
          val {baseLevel, levels} = Bidi.resolveLevels (toBidiBaseDir baseDir) cps
          fun buildRuns (i, acc) =
            if i >= n then List.rev acc
            else
              let
                val lv = Vector.sub (levels, i)
                fun endLvl j =
                  if j < n andalso Vector.sub (levels, j) = lv then endLvl (j + 1) else j
                val lvEnd = endLvl (i + 1)
                val sliceCps = Vector.tabulate (lvEnd - i, fn k => Vector.sub (cps, i + k))
                val scVec = Script.resolveScripts sliceCps
                val d = if lv mod 2 = 0 then Ltr else Rtl
                fun emitSc (k, a) =
                  if k >= lvEnd - i then a
                  else
                    let
                      val sc = Vector.sub (scVec, k)
                      fun endSc j =
                        if j < lvEnd - i andalso Vector.sub (scVec, j) = sc then endSc (j + 1)
                        else j
                      val ke = endSc (k + 1)
                      val run : bidi_run = {
                        startByte = #2 (Vector.sub (chars, i + k)),
                        endByte = #3 (Vector.sub (chars, i + ke - 1)),
                        level = lv,
                        dir = d,
                        script = sc
                      }
                    in
                      emitSc (ke, run :: a)
                    end
              in
                buildRuns (lvEnd, emitSc (0, acc))
              end
        in
          {baseLevel = baseLevel, runs = buildRuns (0, [])}
        end
    end

  fun reorderLineVisual (runs : bidi_run list) : bidi_run list =
    Bidi.reorderByLevel #level runs

  fun mapBreak LineBreak.BreakMandatory = BreakMandatory
    | mapBreak LineBreak.BreakAllowed = BreakAllowed
    | mapBreak LineBreak.BreakProhibited = BreakProhibited

  fun lineBreakOpportunities (s : string) : (int * break_kind) vector =
    Vector.map (fn (off, k) => (off, mapBreak k)) (LineBreak.opportunities s)
end
