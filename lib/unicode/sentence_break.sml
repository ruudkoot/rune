(* Sentence boundaries (UAX #29): the rules SB1 to SB998 of Unicode Standard
   Annex #29, over the properties of lib/unicode/sentence_break_data.sml. *)

(* Implements: SENTENCE_BREAK *)
structure SentenceBreak :> SENTENCE_BREAK =
struct
  structure D = UnicodeSentenceBreakData

  val version = D.version

  datatype property =
      Other
    | CR
    | LF
    | Extend
    | Sep
    | Format
    | Sp
    | Lower
    | Upper
    | OLetter
    | Numeric
    | ATerm
    | SContinue
    | STerm
    | Close

  (* Property codes matching UnicodeSentenceBreakData (SB in unicode-config.json). *)
  val pOther = 0
  val pCR = 1
  val pLF = 2
  val pExtend = 3
  val pSep = 4
  val pFormat = 5
  val pSp = 6
  val pLower = 7
  val pUpper = 8
  val pOLetter = 9
  val pNumeric = 10
  val pATerm = 11
  val pSContinue = 12
  val pSTerm = 13
  val pClose = 14

  val propVec : property vector = Vector.fromList [
    Other, CR, LF, Extend, Sep, Format, Sp, Lower, Upper,
    OLetter, Numeric, ATerm, SContinue, STerm, Close
  ]

  fun lookup (v : int vector) c =
    let
      fun go (lo, hi) =
        if lo >= hi then 0
        else
          let val m = (lo + hi) div 2
          in
            if c < Vector.sub (v, 3 * m) then go (lo, m)
            else if c > Vector.sub (v, 3 * m + 1) then go (m + 1, hi)
            else Vector.sub (v, 3 * m + 2)
          end
    in
      go (0, Vector.length v div 3)
    end

  fun propCode c =
    if c < 0 orelse c > 0x10FFFF then pOther
    else if c < 0x100 then Char.ord (String.sub (D.latin1, c)) - 48
    else lookup (D.sentenceBreak ()) c

  fun property c = Vector.sub (propVec, propCode c)

  fun isIgnore p = p = pExtend orelse p = pFormat
  fun isParaSep p = p = pSep orelse p = pCR orelse p = pLF
  fun isSATerm p = p = pSTerm orelse p = pATerm

  datatype phase =
      PNormal
    | PATerm of bool (* true iff preceded by Upper or Lower *)
    | PSTerm
    | PClose of bool (* true iff terminator was ATerm *)
    | PSp of bool    (* true iff terminator was ATerm *)

  fun next (s, i) =
    let
      val n = String.size s

      (* SB8: ( ~(OLetter | Upper | Lower | ParaSep | SATerm) )* Lower *)
      fun sb8Match pos =
        if pos >= n then false
        else
          case Utf8.decode (s, pos) of
            NONE => false
          | SOME (d, m) =>
              let val p = propCode d
              in
                if p = pLower then true
                else if isIgnore p then sb8Match (pos + m)
                else if p = pOLetter orelse p = pUpper orelse isParaSep p
                        orelse isSATerm p then false
                else sb8Match (pos + m)
              end

      fun advancePhase (phase, prevNonIgn, q) =
        if q = pATerm then
          PATerm (prevNonIgn = pUpper orelse prevNonIgn = pLower)
        else if q = pSTerm then
          PSTerm
        else if q = pClose then
          (case phase of
             PATerm _ => PClose true
           | PSTerm => PClose false
           | PClose b => PClose b
           | _ => PNormal)
        else if q = pSp then
          (case phase of
             PATerm _ => PSp true
           | PSTerm => PSp false
           | PClose b => PSp b
           | PSp b => PSp b
           | _ => PNormal)
        else PNormal

      fun go (j, prevRaw, prevNonIgn, phase) =
        if j >= n then n
        else
          case Utf8.decode (s, j) of
            NONE => j
          | SOME (d, m) =>
              let val q = propCode d
              in
                if prevRaw = pCR andalso q = pLF then                       (* SB3 *)
                  go (j + m, q, q, PNormal)
                else if isParaSep prevRaw then j                            (* SB4 *)
                else if isIgnore q then                                     (* SB5 *)
                  go (j + m, q, prevNonIgn, phase)
                else
                  let
                    val keep =
                      case phase of
                        PNormal => true                                     (* SB998 *)
                      | PATerm afterUL =>
                          if q = pNumeric then true                         (* SB6 *)
                          else if afterUL andalso q = pUpper then true      (* SB7 *)
                          else if q = pClose orelse q = pSp
                                  orelse isParaSep q then true              (* SB9 *)
                          else if q = pSContinue orelse isSATerm q then true (* SB8a *)
                          else sb8Match j                                   (* SB8 / SB11 *)
                      | PSTerm =>
                          if q = pClose orelse q = pSp
                             orelse isParaSep q then true                   (* SB9 *)
                          else q = pSContinue orelse isSATerm q             (* SB8a / SB11 *)
                      | PClose isATerm =>
                          if q = pClose orelse q = pSp
                             orelse isParaSep q then true                   (* SB9 *)
                          else if q = pSContinue orelse isSATerm q then true (* SB8a *)
                          else isATerm andalso sb8Match j                   (* SB8 / SB11 *)
                      | PSp isATerm =>
                          if q = pSp orelse isParaSep q then true           (* SB10 *)
                          else if q = pSContinue orelse isSATerm q then true (* SB8a *)
                          else isATerm andalso sb8Match j                   (* SB8 / SB11 *)
                  in
                    if keep then
                      go (j + m, q, q, advancePhase (phase, prevNonIgn, q))
                    else j
                  end
              end
    in
      if i < 0 orelse i >= n then raise Subscript
      else
        case Utf8.decode (s, i) of
          NONE => i + #2 (Utf8.next (s, i))
        | SOME (c0, k0) =>
            let
              val p0 = propCode c0
              val ph0 =
                if p0 = pATerm then PATerm false
                else if p0 = pSTerm then PSTerm
                else PNormal
            in
              go (i + k0, p0, p0, ph0)
            end
    end

  fun boundaries s =
    let
      val n = String.size s
      fun go (i, acc) =
        if i >= n then rev acc
        else let val j = next (s, i) in go (j, j :: acc) end
    in
      if n = 0 then [] else go (0, [0])
    end

  fun sentences s =
    let
      val n = String.size s
      fun go (i, acc) =
        if i >= n then rev acc
        else let val j = next (s, i) in go (j, (i, j, String.substring (s, i, j - i)) :: acc) end
    in
      go (0, [])
    end
end
