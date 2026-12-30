(* libraries: test/unit unicode *)
(* IdnaSecurity: UTS #39 display fallback policy, mixed-script / mixed-number /
   NV8 / restricted-char detection, and domain confusable skeletons. *)
structure IdnaSecuritySuite =
struct
  val check = Expect.that

  fun displayPolicyChecks () =
    let
      (* Pure Latin IDN with hyphen: safe to display in Unicode *)
      val german = "xn--sparkasse-gieen-2ib.de"
      (* Cyrillic/Latin homograph of paypal.com: Cyrillic 'a' U+0430 *)
      val spoofUtf8 = "p\208\176ypal.com"
      val spoofAscii = Idna.toAscii spoofUtf8
      (* Japanese + Latin HighlyRestrictive label: safe under both default & strict *)
      val jpLatin = "abc\230\151\165\230\156\172\232\170\158.jp"
      (* NV8 symbol domain U+2615 coffee: falls back to Punycode under defaultPolicy *)
      val coffee = "\226\152\149.us"
      (* Mixed numbering systems: Latin '1' + Devanagari '2' U+0968 *)
      val mixedDigits = "a1\224\165\168.example"
      val aSpoof = IdnaSecurity.assess IdnaSecurity.defaultPolicy spoofAscii
      val aMixed = IdnaSecurity.assess IdnaSecurity.defaultPolicy mixedDigits
      (* CONTEXTO dot-spoofing / invalid-context labels vs legitimate CONTEXTO labels *)
      val midDotSpoof = "paypal\194\183com.evil.com"
      val kataDotSpoof = "paypal\227\131\187com.evil.com"
      val gereshSpoof = "\215\179\215\144.il"
      val hebrewGereshValid = "\215\144\215\179.il"
      val catalanValid = "l\194\183l.cat"
      val japaneseDotValid = "\227\130\162\227\131\187\227\130\164.jp"
      (* Invalid non-LDH ASCII, invalid Bidi, and oversized InputTooLong domains *)
      val aDollar = IdnaSecurity.assess IdnaSecurity.defaultPolicy "foo$bar.com"
      val aDmarc = IdnaSecurity.assess IdnaSecurity.defaultPolicy "_dmarc.example.com"
      val aBadBidi = IdnaSecurity.assess IdnaSecurity.defaultPolicy "0\195\160.\215\144"
      val hugeDomain = CharVector.tabulate (4200, fn _ => #"a") ^ ".p\208\176ypal.com"
      val aHuge = IdnaSecurity.assess IdnaSecurity.defaultPolicy hugeDomain
    in
      check ("German IDN with hyphen displays as Unicode",
             IdnaSecurity.safeDisplayDefault german = "sparkasse-gie\195\159en.de");
      check ("Cyrillic/Latin homograph falls back to Punycode",
             IdnaSecurity.safeDisplayDefault spoofUtf8 = spoofAscii
             andalso IdnaSecurity.safeDisplayDefault spoofAscii = spoofAscii);
      check ("Japanese+Latin HighlyRestrictive displays as Unicode under strictPolicy",
             IdnaSecurity.safeDisplay IdnaSecurity.strictPolicy (Idna.toAscii jpLatin) = jpLatin);
      check ("NV8 emoji coffee falls back to Punycode under defaultPolicy",
             IdnaSecurity.safeDisplayDefault coffee = "xn--53h.us");
      check ("mixed numbering systems detected and fall back to Punycode",
             IdnaSecurity.safeDisplayDefault mixedDigits = Idna.toAscii mixedDigits
             andalso List.exists #hasMixedNumbers (#labels aMixed));
      check ("CONTEXTO dot-spoofing and invalid Geresh fall back to Punycode while valid Catalan/Japanese/Hebrew display as Unicode",
             IdnaSecurity.safeDisplayDefault midDotSpoof = "xn--paypalcom-5pa.evil.com"
             andalso IdnaSecurity.safeDisplayDefault kataDotSpoof = "xn--paypalcom-gl5h.evil.com"
             andalso IdnaSecurity.safeDisplayDefault gereshSpoof = "xn--4db3e.il"
             andalso IdnaSecurity.safeDisplayDefault hebrewGereshValid = hebrewGereshValid
             andalso IdnaSecurity.safeDisplayDefault catalanValid = catalanValid
             andalso IdnaSecurity.safeDisplayDefault japaneseDotValid = japaneseDotValid);
      check ("non-LDH ASCII labels accurately report restricted/NV8/IDNA2008/safe flags",
             not (#isValid aDollar)
             andalso #hasRestrictedChars (hd (#labels aDollar))
             andalso #hasNv8Chars (hd (#labels aDollar))
             andalso #restriction (hd (#labels aDollar)) = UnicodeSecurity.Unrestricted
             andalso not (#idna2008Valid (hd (#labels aDollar)))
             andalso not (#safeForUnicodeDisplay (hd (#labels aDollar)))
             andalso not (#isValid aDmarc)
             andalso #hasNv8Chars (hd (#labels aDmarc))
             andalso not (#idna2008Valid (hd (#labels aDmarc)))
             andalso not (#safeForUnicodeDisplay (hd (#labels aDmarc))));
      check ("invalid Bidi domain marks offending LTR label idna2008Valid=false",
             not (#isValid aBadBidi)
             andalso #isBidiDomain aBadBidi
             andalso not (#idna2008Valid (hd (#labels aBadBidi)))
             andalso not (#safeForUnicodeDisplay (hd (#labels aBadBidi))));
      check ("oversized >4096 domain does not leak raw Unicode in safeDisplay",
             not (#isValid aHuge)
             andalso null (#labels aHuge)
             andalso #worstRestriction aHuge = UnicodeSecurity.Unrestricted
             andalso IdnaSecurity.safeDisplayDefault hugeDomain = "");
      check ("assess reports MinimallyRestrictive on Latin+Cyrillic spoof",
             #isValid aSpoof
             andalso #worstRestriction aSpoof = UnicodeSecurity.MinimallyRestrictive
             andalso not (#safeForUnicodeDisplay (hd (#labels aSpoof))));
      check ("Bidi domain flag reported by assess",
             #isBidiDomain (IdnaSecurity.assess IdnaSecurity.defaultPolicy "xn--4db.example"))
    end

  fun confusableChecks () =
    let
      val spoof1 = "p\208\176yp\208\176l.com"
      val spoof1Ascii = Idna.toAscii spoof1
      val greekSpoof = "p\206\177yp\206\177l.com" (* Greek alpha U+03B1 *)
    in
      check ("UTF-8 Cyrillic homograph matches paypal.com skeleton",
             IdnaSecurity.isConfusableDomain ("paypal.com", spoof1));
      check ("Punycode A-label homograph matches paypal.com skeleton",
             IdnaSecurity.isConfusableDomain ("paypal.com", spoof1Ascii));
      check ("Greek homograph detected against ASCII paypal.com",
             IdnaSecurity.isConfusableDomain ("paypal.com", greekSpoof));
      check ("distinct legitimate domains not confusable",
             not (IdnaSecurity.isConfusableDomain ("example.com", "example.org"))
             andalso not (IdnaSecurity.isConfusableDomain ("b\195\188cher.de", "example.de")));
      check ("domainSkeleton preserves label dots and matches ASCII skeleton",
             IdnaSecurity.domainSkeleton spoof1Ascii = IdnaSecurity.domainSkeleton "paypal.com"
             andalso CharVector.exists (fn c => c = #".") (IdnaSecurity.domainSkeleton spoof1Ascii))
    end

  val tests =
    Test.describe "idna/security"
      [Test.it "safe-display-and-assess" displayPolicyChecks,
       Test.it "confusable-domains" confusableChecks]
end

structure IdnaSecurityMain = Main (struct val name = "idna/security" val tests = IdnaSecuritySuite.tests end)
val () = IdnaSecurityMain.main ()
