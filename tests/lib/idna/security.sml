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
