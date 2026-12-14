(* UTS #39 anti-spoofing display policy and domain confusable analysis over
   Idna + UnicodeSecurity (docs/plans/lib/idna.md, M6). *)

(* Implements: IDNA_SECURITY *)
structure IdnaSecurity :> IDNA_SECURITY =
struct
  type display_policy = {
    maxRestriction : UnicodeSecurity.restriction,
    rejectRestrictedChars : bool,
    rejectNv8Symbols : bool,
    rejectMixedNumbers : bool,
    requireIdna2008 : bool
  }

  type label_assessment = {
    labelIndex : int,
    ascii : string,
    unicode : string,
    restriction : UnicodeSecurity.restriction,
    resolvedScripts : string list option,
    hasRestrictedChars : bool,
    hasNv8Chars : bool,
    hasMixedNumbers : bool,
    idna2008Valid : bool,
    safeForUnicodeDisplay : bool
  }

  type assessment = {
    isValid : bool,
    isBidiDomain : bool,
    worstRestriction : UnicodeSecurity.restriction,
    labels : label_assessment list
  }

  val defaultPolicy : display_policy = {
    maxRestriction = UnicodeSecurity.ModeratelyRestrictive,
    rejectRestrictedChars = true,
    rejectNv8Symbols = true,
    rejectMixedNumbers = true,
    requireIdna2008 = true
  }

  val strictPolicy : display_policy = {
    maxRestriction = UnicodeSecurity.HighlyRestrictive,
    rejectRestrictedChars = true,
    rejectNv8Symbols = true,
    rejectMixedNumbers = true,
    requireIdna2008 = true
  }

  fun restrictionRank r =
    case r of
      UnicodeSecurity.ASCIIOnly => 0
    | UnicodeSecurity.SingleScript => 1
    | UnicodeSecurity.HighlyRestrictive => 2
    | UnicodeSecurity.ModeratelyRestrictive => 3
    | UnicodeSecurity.MinimallyRestrictive => 4
    | UnicodeSecurity.Unrestricted => 5

  fun worseRestriction (a, b) =
    if restrictionRank a >= restrictionRank b then a else b

  fun isAllAscii s = CharVector.all (fn c => Char.ord c < 0x80) s

  (* UTS #39 section 5.3: label contains decimal digits from two or more
     distinct General_Category=Nd numbering systems. *)
  fun labelHasMixedNumbers (s : string) : bool =
    let
      val n = String.size s
      fun loop (i, seenBase : int option) =
        if i >= n then false
        else
          let val (cp, len) = Utf8.next (s, i)
          in
            case IdnaTable.decimalZeroBase cp of
              NONE => loop (i + len, seenBase)
            | SOME base =>
                (case seenBase of
                   NONE => loop (i + len, SOME base)
                 | SOME b => if b = base then loop (i + len, seenBase) else true)
          end
    in
      loop (0, NONE)
    end

  (* Note: ASCII hyphen '-' (U+002D) is valid in DNS labels even though
     UTS #39 Identifier_Status marks '-' as Restricted (NotXID). We check
     UTS #39 status and restriction on non-hyphen characters of the label. *)
  fun stripHyphens (s : string) : string =
    String.translate (fn #"-" => "" | c => String.str c) s

  fun labelHasRestrictedChars (s : string) : bool =
    Utf8.foldl
      (fn (cp, bad) =>
        bad orelse (cp <> 0x2D andalso UnicodeSecurity.status cp = UnicodeSecurity.Restricted))
      false s

  fun labelHasNv8 (s : string) : bool =
    Utf8.foldl (fn (cp, bad) => bad orelse IdnaTable.isNv8 cp orelse IdnaTable.isXv8 cp) false s

  fun assess (policy : display_policy) (domain : string) : assessment =
    let
      val aRes = Idna.toAsciiResult Idna.default domain
      val uRes = Idna.toUnicodeResult Idna.default domain
      val domainValid = null (#errors aRes) andalso null (#errors uRes)
      val aLabels = String.fields (fn c => c = #".") (#ascii aRes)
      val uLabels = String.fields (fn c => c = #".") (#unicode uRes)
      val isBidi =
        Utf8.foldl (fn (cp, b) => b orelse IdnaTable.isBidiDomainChar cp) false (#unicode uRes)

      fun evalLabel (idx, aLbl, uLbl) : label_assessment =
        if isAllAscii uLbl then
          {labelIndex = idx,
           ascii = aLbl,
           unicode = uLbl,
           restriction = UnicodeSecurity.ASCIIOnly,
           resolvedScripts = UnicodeSecurity.resolvedScripts (stripHyphens uLbl),
           hasRestrictedChars = false,
           hasNv8Chars = false,
           hasMixedNumbers = false,
           idna2008Valid = domainValid andalso Idna.isValidWith Idna.idna2008Lookup aLbl,
           safeForUnicodeDisplay = true}
        else
          let
            val stripped = stripHyphens uLbl
            val restr = UnicodeSecurity.restriction stripped
            val resScripts = UnicodeSecurity.resolvedScripts stripped
            val hasRestr = labelHasRestrictedChars uLbl
            val hasNv8 = labelHasNv8 uLbl
            val hasMixedNum = labelHasMixedNumbers uLbl
            val ok2008 = Idna.isValidWith Idna.idna2008Lookup uLbl
            val okRestr = restrictionRank restr <= restrictionRank (#maxRestriction policy)
            val safe =
              domainValid
              andalso okRestr
              andalso (not (#rejectRestrictedChars policy) orelse not hasRestr)
              andalso (not (#rejectNv8Symbols policy) orelse not hasNv8)
              andalso (not (#rejectMixedNumbers policy) orelse not hasMixedNum)
              andalso (not (#requireIdna2008 policy) orelse ok2008)
          in
            {labelIndex = idx,
             ascii = aLbl,
             unicode = uLbl,
             restriction = restr,
             resolvedScripts = resScripts,
             hasRestrictedChars = hasRestr,
             hasNv8Chars = hasNv8,
             hasMixedNumbers = hasMixedNum,
             idna2008Valid = ok2008,
             safeForUnicodeDisplay = safe}
          end

      fun zipEval ([], [], _, acc) = List.rev acc
        | zipEval (a :: ar, u :: ur, idx, acc) =
            zipEval (ar, ur, idx + 1, evalLabel (idx, a, u) :: acc)
        | zipEval (a :: ar, [], idx, acc) =
            zipEval (ar, [], idx + 1, evalLabel (idx, a, a) :: acc)
        | zipEval ([], u :: ur, idx, acc) =
            zipEval ([], ur, idx + 1, evalLabel (idx, u, u) :: acc)

      val assessed = zipEval (aLabels, uLabels, 0, [])
      val worst =
        List.foldl (fn (l : label_assessment, w) => worseRestriction (#restriction l, w))
          UnicodeSecurity.ASCIIOnly assessed
    in
      {isValid = domainValid,
       isBidiDomain = isBidi,
       worstRestriction = worst,
       labels = assessed}
    end

  fun safeDisplay (policy : display_policy) (domain : string) : string =
    let
      val report = assess policy domain
      fun pick (l : label_assessment) =
        if #safeForUnicodeDisplay l then #unicode l else #ascii l
    in
      String.concatWith "." (List.map pick (#labels report))
    end

  fun safeDisplayDefault domain = safeDisplay defaultPolicy domain

  fun domainSkeleton (domain : string) : string =
    let
      val u = Idna.toUnicodeLossy domain
      val labels = String.fields (fn c => c = #".") u
    in
      String.concatWith "." (List.map UnicodeSecurity.skeleton labels)
    end

  fun isConfusableDomain (a, b) =
    domainSkeleton a = domainSkeleton b
end
