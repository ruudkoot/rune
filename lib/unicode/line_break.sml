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
          fun normLb cp =
            let val c = lbCode cp
            in
              if c = cAI orelse c = cSG orelse c = cXX orelse c = cSA then cAL
              else if c = cCJ then cNS
              else c
            end

          val rawLb = Vector.tabulate (n, fn i => normLb (#1 (Vector.sub (chars, i))))
          val out = Array.array (n, (0, BreakAllowed))

          fun isNonBaseForCm c =
            c = cBK orelse c = cCR orelse c = cLF orelse c = cNL
            orelse c = cSP orelse c = cZW

          val effLb = Array.array (n, cAL)
          fun buildEff i =
            if i >= n then ()
            else
              let val c = Vector.sub (rawLb, i)
              in
                if c = cCM orelse c = cZWJ then
                  if i > 0 andalso not (isNonBaseForCm (Array.sub (effLb, i - 1))) then
                    Array.update (effLb, i, Array.sub (effLb, i - 1))
                  else
                    Array.update (effLb, i, if c = cCM then cAL else cZWJ)
                else
                  Array.update (effLb, i, c);
                buildEff (i + 1)
              end
          val () = buildEff 0

          fun prevNonSp idx =
            if idx < 0 then (~1, ~1)
            else
              let val c = Vector.sub (rawLb, idx)
              in
                if c = cSP then prevNonSp (idx - 1)
                else (idx, Array.sub (effLb, idx))
              end

          fun decideBreak (i : int) : break_kind =
            if i = n - 1 then BreakMandatory (* LB3 *)
            else
              let
                val lRaw = Vector.sub (rawLb, i)
                val rRaw = Vector.sub (rawLb, i + 1)
                val l = Array.sub (effLb, i)
                val r = Array.sub (effLb, i + 1)
                val (prevIdx, prevCls) = prevNonSp i
                val hadSp = prevIdx < i
                fun isAlHl x = x = cAL orelse x = cHL
                fun isIdEbEm x = x = cID orelse x = cEB orelse x = cEM
                fun isNumTerm x = x = cNU orelse x = cSY orelse x = cIS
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
                (* LB12a: [^SP BA HH HY] x GL *)
                else if r = cGL andalso lRaw <> cSP andalso l <> cBA andalso l <> cHH andalso l <> cHY then
                  BreakProhibited
                (* LB13: x CL, x CP, x EX, x SY, x IS *)
                else if r = cCL orelse r = cCP orelse r = cEX
                        orelse r = cSY orelse r = cIS then
                  BreakProhibited
                (* LB14: OP SP* x *)
                else if prevCls = cOP then BreakProhibited
                (* LB15: QU SP* x OP *)
                else if prevCls = cQU andalso r = cOP then BreakProhibited
                (* LB16: (CL | CP) SP* x NS *)
                else if (prevCls = cCL orelse prevCls = cCP) andalso r = cNS then
                  BreakProhibited
                (* LB17: B2 SP* x B2 *)
                else if prevCls = cB2 andalso r = cB2 then BreakProhibited
                (* LB18: SP / *)
                else if lRaw = cSP orelse hadSp then BreakAllowed
                (* LB19: x QU, QU x *)
                else if r = cQU orelse l = cQU then BreakProhibited
                (* LB20: / CB, CB / *)
                else if r = cCB orelse l = cCB then BreakAllowed
                (* LB21: x BA, x HH, x HY, x NS, BB x *)
                else if r = cBA orelse r = cHH orelse r = cHY orelse r = cNS orelse l = cBB then
                  BreakProhibited
                (* LB21a: HL (HY | BA | HH) x [^HL] *)
                else if (l = cHY orelse l = cBA orelse l = cHH) andalso r <> cHL
                        andalso i > 0 andalso Array.sub (effLb, i - 1) = cHL then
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
                else if (l = cCL orelse l = cCP) andalso (r = cPO orelse r = cPR) then
                  BreakProhibited
                else if (l = cPO orelse l = cPR) andalso (r = cOP orelse r = cHY orelse r = cNU) then
                  BreakProhibited
                else if (l = cHY orelse l = cIS orelse l = cSY orelse l = cNU)
                        andalso r = cNU then
                  BreakProhibited
                else if l = cNU andalso (r = cPO orelse r = cPR orelse r = cSY orelse r = cIS) then
                  BreakProhibited
                else if isNumTerm l andalso (r = cPO orelse r = cPR) then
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
                (* LB29: IS x (AL|HL) *)
                else if l = cIS andalso isAlHl r then BreakProhibited
                (* LB30: (AL|HL|NU) x OP, CP x (AL|HL|NU) *)
                else if ((isAlHl l orelse l = cNU) andalso r = cOP)
                        orelse (l = cCP andalso (isAlHl r orelse r = cNU)) then
                  BreakProhibited
                (* LB30a: Regional indicator pairs *)
                else if l = cRI andalso r = cRI then
                  let
                    fun countRi (k, cnt) =
                      if k >= 0 andalso Array.sub (effLb, k) = cRI then countRi (k - 1, cnt + 1)
                      else cnt
                  in
                    if countRi (i, 0) mod 2 = 1 then BreakProhibited else BreakAllowed
                  end
                (* LB30b: EB x EM *)
                else if l = cEB andalso r = cEM then BreakProhibited
                (* LB31: ALL / ALL *)
                else BreakAllowed
              end

          fun fill i =
            if i >= n then ()
            else
              (Array.update (out, i, (#2 (Vector.sub (chars, i)), decideBreak i));
               fill (i + 1))
          val () = fill 0
        in
          Array.vector out
        end
    end
end
