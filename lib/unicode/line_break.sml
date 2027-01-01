(* Pure-SML Unicode UAX #14 Line Breaking Algorithm over Unicode 18.0.0
   tables in lib/unicode/line_break_data.sml. *)

(* Implements: LINE_BREAK *)
structure LineBreak :> LINE_BREAK =
struct
  structure D = UnicodeLineBreakData

  val version = D.version

  datatype line_break_class =
      AI | AK | AL | AP | AS | B2 | BA | BB | BK | CB | CJ | CL
    | CM | CP | CR | EB | EM | EX | GL | H2 | H3 | HH | HL | HY
    | ID | IN | IS | JL | JT | JV | LF | NL | NS | NU | OP | PO
    | PR | QU | RI | SA | SG | SP | SY | VF | VI | WJ | XX | ZW | ZWJ

  datatype break_kind = BreakMandatory | BreakAllowed | BreakProhibited

  (* ---- Internal class codes (matching UnicodeLineBreakData) ---- *)
  val cAI : int = 0
  val cAK : int = 1
  val cAL : int = 2
  val cAP : int = 3
  val cAS : int = 4
  val cB2 : int = 5
  val cBA : int = 6
  val cBB : int = 7
  val cBK : int = 8
  val cCB : int = 9
  val cCJ : int = 10
  val cCL : int = 11
  val cCM : int = 12
  val cCP : int = 13
  val cCR : int = 14
  val cEB : int = 15
  val cEM : int = 16
  val cEX : int = 17
  val cGL : int = 18
  val cH2 : int = 19
  val cH3 : int = 20
  val cHH : int = 21
  val cHL : int = 22
  val cHY : int = 23
  val cID : int = 24
  val cIN : int = 25
  val cIS : int = 26
  val cJL : int = 27
  val cJT : int = 28
  val cJV : int = 29
  val cLF : int = 30
  val cNL : int = 31
  val cNS : int = 32
  val cNU : int = 33
  val cOP : int = 34
  val cPO : int = 35
  val cPR : int = 36
  val cQU : int = 37
  val cRI : int = 38
  val cSA : int = 39
  val cSG : int = 40
  val cSP : int = 41
  val cSY : int = 42
  val cVF : int = 43
  val cVI : int = 44
  val cWJ : int = 45
  val cXX : int = 46
  val cZW : int = 47
  val cZWJ : int = 48

  val classVec : line_break_class vector = Vector.fromList [
    AI, AK, AL, AP, AS, B2, BA, BB, BK, CB, CJ, CL,
    CM, CP, CR, EB, EM, EX, GL, H2, H3, HH, HL, HY,
    ID, IN, IS, JL, JT, JV, LF, NL, NS, NU, OP, PO,
    PR, QU, RI, SA, SG, SP, SY, VF, VI, WJ, XX, ZW, ZWJ
  ]

  fun lookupRange (v : int vector) (cp : int) (defaultVal : int) : int =
    let
      fun go (lo, hi) =
        if lo >= hi then defaultVal
        else
          let
            val m = (lo + hi) div 2
            val a = Vector.sub (v, 3 * m)
            val b = Vector.sub (v, 3 * m + 1)
          in
            if cp < a then go (lo, m)
            else if cp > b then go (m + 1, hi)
            else Vector.sub (v, 3 * m + 2)
          end
    in
      go (0, Vector.length v div 3)
    end

  fun lbCode (cp : int) : int =
    if cp < 0 orelse cp > 0x10FFFF then cXX
    else if cp < 0x100 then Vector.sub (D.latin1 (), cp)
    else lookupRange (D.lineBreak ()) cp cXX

  fun lineBreakClass cp = Vector.sub (classVec, lbCode cp)

  fun isExtPict cp =
    cp >= 0x80 andalso
    let
      val v = UnicodeGraphemeData.pictographic ()
      fun go (lo, hi) =
        if lo >= hi then false
        else
          let val m = (lo + hi) div 2
          in
            if cp < Vector.sub (v, 2 * m) then go (lo, m)
            else if cp > Vector.sub (v, 2 * m + 1) then go (m + 1, hi)
            else true
          end
    in
      go (0, Vector.length v div 2)
    end

  (* the $EastAsian of the Annex: East_Asian_Width F, W or H *)
  fun isEastAsian cp = lookupRange (D.eastAsian ()) cp 0 = 1

  fun isUnassignedExtPict cp =
    CodePoint.category cp = CodePoint.Unassigned andalso isExtPict cp

  fun opportunities (s : string) : (int * break_kind) vector =
    let
      val nBytes = String.size s
      fun decode (i, acc) =
        if i >= nBytes then Vector.fromList (List.rev acc)
        else
          let val (cp, len) = Utf8.next (s, i)
          in decode (i + len, (cp, i + len) :: acc) end
      val chars = decode (0, [])
      val n = Vector.length chars
    in
      if n = 0 then Vector.fromList []
      else
        let
          (* LB1: resolve AI, SG, XX, CJ, and SA (Mn/Mc -> CM, else AL). *)
          fun normLb cp =
            let val c = lbCode cp
            in
              if c = cAI orelse c = cSG orelse c = cXX then cAL
              else if c = cCJ then cNS
              else if c = cSA then
                (case CodePoint.category cp of
                   CodePoint.NonspacingMark => cCM
                 | CodePoint.SpacingMark => cCM
                 | _ => cAL)
              else c
            end

          val rawLb = Vector.tabulate (n, fn i => normLb (#1 (Vector.sub (chars, i))))
          val out = Array.array (n, (0, BreakAllowed))

          fun isNonBaseForCm c =
            c = cBK orelse c = cCR orelse c = cLF orelse c = cNL
            orelse c = cSP orelse c = cZW

          (* LB9 & LB10: build effective class and base-cluster links in O(n). *)
          val effLb = Array.array (n, cAL)
          val absorbed = Array.array (n, false)
          val baseIdx = Array.array (n, 0)
          val prevBaseIdx = Array.array (n, ~1)
          fun buildEff i =
            if i >= n then ()
            else
              let val c = Vector.sub (rawLb, i)
              in
                if (c = cCM orelse c = cZWJ)
                   andalso i > 0
                   andalso not (isNonBaseForCm (Array.sub (effLb, i - 1))) then
                  (Array.update (absorbed, i, true);
                   Array.update (effLb, i, Array.sub (effLb, i - 1));
                   Array.update (baseIdx, i, Array.sub (baseIdx, i - 1));
                   Array.update (prevBaseIdx, i, Array.sub (prevBaseIdx, i - 1)))
                else
                  (* LB10: any remaining CM or ZWJ is treated as AL. *)
                  (Array.update (effLb, i, if c = cCM orelse c = cZWJ then cAL else c);
                   Array.update (baseIdx, i, i);
                   Array.update (prevBaseIdx, i, if i > 0 then Array.sub (baseIdx, i - 1) else ~1));
                buildEff (i + 1)
              end
          val () = buildEff 0

          (* nextBaseIdx[i]: index of first non-absorbed character after i, or n. *)
          val nextBaseIdx = Array.array (n, n)
          fun buildNext (i, nxt) =
            if i < 0 then ()
            else
              (Array.update (nextBaseIdx, i, nxt);
               buildNext (i - 1, if Array.sub (absorbed, i) then nxt else i))
          val () = buildNext (n - 1, n)

          fun cpAt idx = #1 (Vector.sub (chars, idx))
          fun baseEffAt idx = if idx < 0 orelse idx >= n then ~1 else Array.sub (effLb, idx)
          fun isAlHl x = x = cAL orelse x = cHL
          fun isIdEbEm x = x = cID orelse x = cEB orelse x = cEM

          fun isAkDotted idx =
            idx >= 0 andalso idx < n
            andalso (Array.sub (effLb, idx) = cAK orelse cpAt (Array.sub (baseIdx, idx)) = 0x25CC)
          fun isAkAs idx =
            isAkDotted idx orelse (idx >= 0 andalso idx < n andalso Array.sub (effLb, idx) = cAS)

          fun isPiBase idx =
            idx >= 0
            andalso CodePoint.category (cpAt (Array.sub (baseIdx, idx))) = CodePoint.InitialPunctuation
          fun isPfBase idx =
            idx < n
            andalso CodePoint.category (cpAt (Array.sub (baseIdx, idx))) = CodePoint.FinalPunctuation

          (* no character there, or one that is not East Asian *)
          fun notEastAsianAt idx =
            idx < 0 orelse idx >= n orelse not (isEastAsian (cpAt (Array.sub (baseIdx, idx))))

          fun isLb15aBefore idx =
            if idx < 0 then true
            else
              let val c = Array.sub (effLb, idx)
              in
                c = cBK orelse c = cCR orelse c = cLF orelse c = cNL
                orelse c = cOP orelse c = cQU orelse c = cGL orelse c = cSP orelse c = cZW
              end

          fun isLb15bAfter idx =
            if idx >= n then true
            else
              let val c = Array.sub (effLb, idx)
              in
                c = cSP orelse c = cGL orelse c = cWJ orelse c = cCL orelse c = cQU
                orelse c = cCP orelse c = cEX orelse c = cIS orelse c = cSY
                orelse c = cBK orelse c = cCR orelse c = cLF orelse c = cNL orelse c = cZW
              end

          fun isLb20aBefore idx =
            if idx < 0 then true
            else
              let val c = Array.sub (effLb, idx)
              in
                c = cBK orelse c = cCR orelse c = cLF orelse c = cNL
                orelse c = cSP orelse c = cZW orelse c = cCB orelse c = cGL
              end

          fun afterOpHyIsNu opHyIdx =
            let val j1 = Array.sub (nextBaseIdx, opHyIdx)
            in
              if j1 >= n then false
              else
                let val e1 = Array.sub (effLb, j1)
                in
                  e1 = cNU
                  orelse (e1 = cIS andalso baseEffAt (Array.sub (nextBaseIdx, j1)) = cNU)
                end
            end

          fun decideBreak (i : int, prevIdx : int, prevCls : int, riOdd : bool, numState : int) : break_kind =
            if i = n - 1 then BreakMandatory (* LB3 *)
            else
              let
                val lRaw = Vector.sub (rawLb, i)
                val rRaw = Vector.sub (rawLb, i + 1)
                val l = Array.sub (effLb, i)
                val r = Array.sub (effLb, i + 1)
                val lBaseCp = cpAt (Array.sub (baseIdx, i))
              in
                (* LB4 *)
                if lRaw = cBK then BreakMandatory
                (* LB5 *)
                else if lRaw = cCR andalso rRaw = cLF then BreakProhibited
                else if lRaw = cCR orelse lRaw = cLF orelse lRaw = cNL then BreakMandatory
                (* LB6 *)
                else if rRaw = cBK orelse rRaw = cCR orelse rRaw = cLF orelse rRaw = cNL then
                  BreakProhibited
                (* LB7 *)
                else if rRaw = cSP orelse rRaw = cZW then BreakProhibited
                (* LB8: ZW SP* / *)
                else if prevCls = cZW then BreakAllowed
                (* LB8a: ZWJ x *)
                else if lRaw = cZWJ then BreakProhibited
                (* LB9: X x (CM | ZWJ) *)
                else if (rRaw = cCM orelse rRaw = cZWJ) andalso not (isNonBaseForCm lRaw) then
                  BreakProhibited
                (* LB11: x WJ, WJ x *)
                else if r = cWJ orelse l = cWJ then BreakProhibited
                (* LB12: GL x *)
                else if l = cGL then BreakProhibited
                (* LB12a: [^SP HY HH] x GL *)
                else if r = cGL andalso lRaw <> cSP andalso l <> cHH andalso l <> cHY then
                  BreakProhibited
                (* LB13: x CL, x CP, x EX, x SY *)
                else if r = cCL orelse r = cCP orelse r = cEX orelse r = cSY then
                  BreakProhibited
                (* LB14: OP SP* x *)
                else if prevCls = cOP then BreakProhibited
                (* LB15a: (sot | BK | CR | LF | NL | OP | QU | GL | SP | ZW) QU_Pi SP* x *)
                else if prevCls = cQU andalso isPiBase prevIdx
                        andalso isLb15aBefore (Array.sub (prevBaseIdx, prevIdx)) then
                  BreakProhibited
                (* LB15b: x QU_Pf (SP | GL | WJ | CL | QU | CP | EX | IS | SY | BK | CR | LF | NL | ZW | eot) *)
                else if r = cQU andalso isPfBase (i + 1)
                        andalso isLb15bAfter (Array.sub (nextBaseIdx, i + 1)) then
                  BreakProhibited
                (* LB15c: SP / IS NU *)
                else if lRaw = cSP andalso r = cIS
                        andalso baseEffAt (Array.sub (nextBaseIdx, i + 1)) = cNU then
                  BreakAllowed
                (* LB15d: x IS *)
                else if r = cIS then BreakProhibited
                (* LB16: (CL | CP) SP* x NS *)
                else if (prevCls = cCL orelse prevCls = cCP) andalso r = cNS then
                  BreakProhibited
                (* LB17: B2 SP* x B2 *)
                else if prevCls = cB2 andalso r = cB2 then BreakProhibited
                (* LB18: SP / *)
                else if lRaw = cSP then BreakAllowed
                (* LB19: x [QU - Pi], [QU - Pf] x *)
                else if (r = cQU andalso not (isPiBase (i + 1)))
                        orelse (l = cQU andalso not (isPfBase i)) then
                  BreakProhibited
                (* LB19a: [^EastAsian] x QU, x QU ([^EastAsian] | eot),
                   QU x [^EastAsian], (sot | [^EastAsian]) QU x *)
                else if (r = cQU
                         andalso (notEastAsianAt i orelse notEastAsianAt (Array.sub (nextBaseIdx, i + 1))))
                        orelse (l = cQU
                                andalso (notEastAsianAt (i + 1) orelse notEastAsianAt (Array.sub (prevBaseIdx, i)))) then
                  BreakProhibited
                (* LB20: / CB, CB / *)
                else if r = cCB orelse l = cCB then BreakAllowed
                (* LB20a: (sot | BK | CR | LF | NL | SP | ZW | CB | GL) (HY | HH) x (AL | HL) *)
                else if (l = cHY orelse l = cHH) andalso isAlHl r
                        andalso isLb20aBefore (Array.sub (prevBaseIdx, i)) then
                  BreakProhibited
                (* LB21: x BA, x HH, x HY, x NS, BB x *)
                else if r = cBA orelse r = cHH orelse r = cHY orelse r = cNS orelse l = cBB then
                  BreakProhibited
                (* LB21a: HL (HY | HH) x [^HL] *)
                else if (l = cHY orelse l = cHH) andalso r <> cHL
                        andalso baseEffAt (Array.sub (prevBaseIdx, i)) = cHL then
                  BreakProhibited
                (* LB21b: SY x HL *)
                else if l = cSY andalso r = cHL then BreakProhibited
                (* LB22: x IN *)
                else if r = cIN then BreakProhibited
                (* LB23: (AL|HL) x NU, NU x (AL|HL) *)
                else if (isAlHl l andalso r = cNU) orelse (l = cNU andalso isAlHl r) then
                  BreakProhibited
                (* LB23a: PR x (ID|EB|EM), (ID|EB|EM) x PO *)
                else if (l = cPR andalso isIdEbEm r) orelse (isIdEbEm l andalso r = cPO) then
                  BreakProhibited
                (* LB24: (PR|PO) x (AL|HL), (AL|HL) x (PR|PO) *)
                else if ((l = cPR orelse l = cPO) andalso isAlHl r)
                        orelse (isAlHl l andalso (r = cPR orelse r = cPO)) then
                  BreakProhibited
                (* LB25: Numeric sequences *)
                else if (numState = 1 orelse numState = 2) andalso (r = cPO orelse r = cPR) then
                  BreakProhibited
                else if (l = cPO orelse l = cPR)
                        andalso (r = cNU orelse ((r = cOP orelse r = cHY) andalso afterOpHyIsNu (i + 1))) then
                  BreakProhibited
                else if (l = cHY orelse l = cIS orelse numState = 1) andalso r = cNU then
                  BreakProhibited
                (* LB26 & LB27: Korean Hangul *)
                else if l = cJL andalso (r = cJL orelse r = cJV orelse r = cH2 orelse r = cH3) then
                  BreakProhibited
                else if (l = cJV orelse l = cH2) andalso (r = cJV orelse r = cJT) then
                  BreakProhibited
                else if (l = cJT orelse l = cH3) andalso r = cJT then
                  BreakProhibited
                else if (l = cJL orelse l = cJV orelse l = cJT orelse l = cH2 orelse l = cH3)
                        andalso r = cPO then
                  BreakProhibited
                else if l = cPR
                        andalso (r = cJL orelse r = cJV orelse r = cJT orelse r = cH2 orelse r = cH3) then
                  BreakProhibited
                (* LB28: (AL|HL) x (AL|HL) *)
                else if isAlHl l andalso isAlHl r then BreakProhibited
                (* LB28a: Orthographic syllables (Aksara) *)
                else if l = cAP andalso isAkAs (i + 1) then BreakProhibited
                else if isAkAs i andalso (r = cVF orelse r = cVI) then BreakProhibited
                else if l = cVI andalso isAkDotted (i + 1)
                        andalso isAkAs (Array.sub (prevBaseIdx, i)) then
                  BreakProhibited
                else if isAkAs i andalso isAkAs (i + 1)
                        andalso baseEffAt (Array.sub (nextBaseIdx, i + 1)) = cVF then
                  BreakProhibited
                (* LB29: IS x (AL|HL) *)
                else if l = cIS andalso isAlHl r then BreakProhibited
                (* LB30: (AL|HL|NU) x [OP - EastAsian], [CP - EastAsian] x (AL|HL|NU) *)
                else if ((isAlHl l orelse l = cNU) andalso r = cOP andalso notEastAsianAt (i + 1))
                        orelse (l = cCP andalso (isAlHl r orelse r = cNU) andalso notEastAsianAt i) then
                  BreakProhibited
                (* LB30a: Regional indicator pairs *)
                else if l = cRI andalso r = cRI then
                  if riOdd then BreakProhibited else BreakAllowed
                (* LB30b: EB x EM, [ExtPict & Cn] x EM *)
                else if (l = cEB orelse isUnassignedExtPict lBaseCp) andalso r = cEM then
                  BreakProhibited
                (* LB31: ALL / ALL *)
                else BreakAllowed
              end

          fun fill (i, lastNonSpIdx, lastNonSpCls, riOdd, numState) =
            if i >= n then ()
            else
              let
                val lRaw = Vector.sub (rawLb, i)
                val l = Array.sub (effLb, i)
                val (prevIdx, prevCls) =
                  if lRaw <> cSP then (i, l) else (lastNonSpIdx, lastNonSpCls)
                val absI = Array.sub (absorbed, i)
                val riOdd' =
                  if absI then riOdd
                  else if l = cRI then not riOdd
                  else false
                val numState' =
                  if absI then numState
                  else if l = cNU then 1
                  else if numState = 1 andalso (l = cSY orelse l = cIS) then 1
                  else if numState = 1 andalso (l = cCL orelse l = cCP) then 2
                  else 0
                val kind = decideBreak (i, prevIdx, prevCls, riOdd', numState')
              in
                Array.update (out, i, (#2 (Vector.sub (chars, i)), kind));
                fill (i + 1, prevIdx, prevCls, riOdd', numState')
              end
          val () = fill (0, ~1, ~1, false, 0)
        in
          Array.vector out
        end
    end
end
