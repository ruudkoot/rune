(* IDN spoofing and homograph protection combining UTS #46 / IDNA2008 with
   UTS #39 Unicode Security Mechanisms (`UnicodeSecurity`, Unicode 18.0.0).

   Neither IDNA2008 nor UTS #46 prevents confusable lookalike domains such as
   Cyrillic "p<U+0430>ypal.com". `IdnaSecurity` implements the UTS #39 / UTR #36
   label-by-label display fallback policy (showing a label as Unicode only
   when it satisfies restriction-level, identifier-status, mixed-number, and
   IDNA2008 rules, otherwise falling back to its `"xn--"` A-label) together
   with domain-level confusable skeletons.

   Area: XML and Web *)
signature IDNA_SECURITY =
sig
  (* Policy controlling when `safeDisplay` renders a label in Unicode versus
     falling back to its Punycode A-label. *)
  type display_policy = {
    maxRestriction : UnicodeSecurity.restriction,
    rejectRestrictedChars : bool,
    rejectNv8Symbols : bool,
    rejectMixedNumbers : bool,
    requireIdna2008 : bool
  }

  (* Per-label security report produced by `assess`. *)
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

  (* Whole-domain security assessment produced by `assess`. *)
  type assessment = {
    isValid : bool,
    isBidiDomain : bool,
    worstRestriction : UnicodeSecurity.restriction,
    labels : label_assessment list
  }

  (* Default browser-style display policy: `ModeratelyRestrictive` with
     restricted chars, NV8 symbols, mixed numbers, and non-IDNA2008 rejected. *)
  val defaultPolicy : display_policy

  (* Stricter policy allowing only `HighlyRestrictive` (Latin + CJK/Kore/Hanb)
     or `SingleScript` / `ASCIIOnly` labels. *)
  val strictPolicy : display_policy

  (* `safeDisplay policy domain` renders each safe label in Unicode and falls
     back to Punycode A-labels for any label failing `policy` or validation.

     Example: `IdnaSecurity.safeDisplay IdnaSecurity.defaultPolicy "xn--bcher-kva.de" = "b\195\188cher.de"`

     Example: `IdnaSecurity.safeDisplay IdnaSecurity.defaultPolicy "p\208\176ypal.com" = "xn--pypal-4ve.com"` *)
  val safeDisplay : display_policy -> string -> string

  (* `safeDisplayDefault domain` is `safeDisplay defaultPolicy domain`. *)
  val safeDisplayDefault : string -> string

  (* `assess policy domain` evaluates every label of `domain` under `policy`
     and returns a structured security report. *)
  val assess : display_policy -> string -> assessment

  (* `domainSkeleton domain` computes the label-wise UTS #39 confusable
     skeleton of `domain` after UTS #46 `ToUnicode`.

     Example: `IdnaSecurity.domainSkeleton "p\208\176yp\208\176l.com" = IdnaSecurity.domainSkeleton "paypal.com"` *)
  val domainSkeleton : string -> string

  (* `isConfusableDomain (a, b)` is `true` iff `a` and `b` have the same
     label-wise UTS #39 confusable skeleton (catching both raw UTF-8 and
     Punycode A-label lookalikes).

     Example: `IdnaSecurity.isConfusableDomain ("paypal.com", "xn--pypal-4ve.com")` *)
  val isConfusableDomain : string * string -> bool
end
