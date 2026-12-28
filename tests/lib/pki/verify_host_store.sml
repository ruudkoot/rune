(* libraries: test/unit binary calendar asn1 crypto *)
(* Unit tests for PkiHost (RFC 9525 wildcards, IDN, IPv4/IPv6, NameConstraints),
   PkiTrustStore, X509Builder, PkiVerify (WebPKI & PKIX dual profiles,
   cross-signed DAG, pathLenConstraint, EKU, policy tree, SPKI pinning), and Pki
   (docs/plans/lib/pki.md, M8-M10, M12). *)
structure PkiVerifyHostStoreTests =
struct
  fun check msg b = Expect.that (msg, b)
  fun inst s = CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable} s

  fun testHostAndWildcardRules () =
    let
      val v4 = PkiHost.parseHostId "192.0.2.10"
      val v6 = PkiHost.parseHostId "[2001:db8::1]"
      val idn = PkiHost.parseHostId "b\195\188cher.example"
    in
      check "IPv4 parse" (case v4 of PkiHost.IpV4 b => Word8Vector.length b = 4 | _ => false);
      check "IPv6 parse" (case v6 of PkiHost.IpV6 b => Word8Vector.length b = 16 | _ => false);
      check "IDN UTS #46 A-label" (idn = PkiHost.DnsName "xn--bcher-kva.example");
      check "wildcard matches single left label" (PkiHost.matchDnsPattern {pattern = "*.example.com", host = "api.example.com"});
      check "wildcard rejects apex" (not (PkiHost.matchDnsPattern {pattern = "*.example.com", host = "example.com"}));
      check "wildcard rejects multi-label" (not (PkiHost.matchDnsPattern {pattern = "*.example.com", host = "a.b.example.com"}));
      check "wildcard rejects partial label" (not (PkiHost.matchDnsPattern {pattern = "f*.example.com", host = "foo.example.com"}));
      check "wildcard rejects TLD" (not (PkiHost.matchDnsPattern {pattern = "*.com", host = "example.com"}));
      check "wildcard rejects punycode label" (not (PkiHost.matchDnsPattern {pattern = "*.example.com", host = "xn--bcher-kva.example.com"}))
    end

  fun testWebPkiChainCrossSignNameConstraintsAndPkix () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "pki-verify-seed")
      val t0 = inst "2026-01-01T00:00:00Z"
      val tNow = inst "2026-06-15T12:00:00Z"
      val t1 = inst "2028-01-01T00:00:00Z"
      val tExp = inst "2029-01-01T00:00:00Z"

      fun mkEd () = let val k = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed k, pub = #publicKey k} end
      fun mkP256 () = let val k = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d k, pub = #pub k} end

      val rootKey = mkEd ()
      val rootCert = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=Rune Test Root CA,O=Rune",
        key = rootKey, sigAlg = PkiAlg.Ed25519, notBefore = t0, notAfter = t1,
        pathLenConstraint = SOME 1, extraExtensions = []
      }
      val store = PkiTrustStore.fromCerts [rootCert]

      (* Intermediate CA with NameConstraints: permit .example.com, exclude bad.example.com *)
      val interKey = mkP256 ()
      val nc : X509Ext.name_constraints = {
        permitted = [{base = PkiName.GnDnsName "example.com", minimum = 0, maximum = NONE}],
        excluded = [{base = PkiName.GnDnsName "bad.example.com", minimum = 0, maximum = NONE}]
      }
      val interCert = X509Builder.issueIntermediateCa rng {
        issuerCert = rootCert, issuerKey = rootKey,
        subject = PkiName.fromRfc4514 "CN=Rune Test Inter CA,O=Rune",
        subjectPublicKey = PkiKey.publicOf interKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, pathLenConstraint = SOME 0,
        nameConstraints = SOME nc, extraExtensions = []
      }

      (* Also create an UNTRUSTED cross-signed version of interCert to prove multi-path DAG backtracking! *)
      val bogusRootKey = mkEd ()
      val bogusRootCert = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=Untrusted Cross Root",
        key = bogusRootKey, sigAlg = PkiAlg.Ed25519, notBefore = t0, notAfter = t1,
        pathLenConstraint = NONE, extraExtensions = []
      }
      val crossInterCert = X509Builder.issueIntermediateCa rng {
        issuerCert = bogusRootCert, issuerKey = bogusRootKey,
        subject = PkiName.fromRfc4514 "CN=Rune Test Inter CA,O=Rune",
        subjectPublicKey = PkiKey.publicOf interKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, pathLenConstraint = SOME 0,
        nameConstraints = NONE, extraExtensions = []
      }

      val leafKey = mkP256 ()
      val leafCert = X509Builder.issueTlsServer rng {
        issuerCert = interCert, issuerKey = interKey,
        subject = PkiName.fromRfc4514 "CN=api.example.com",
        subjectPublicKey = PkiKey.publicOf leafKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256,
        notBefore = t0, notAfter = t1,
        dnsNames = ["api.example.com", "*.svc.example.com"],
        ipAddresses = [], extraExtensions = []
      }

      (* Valid WebPKI verification (even with cross-signed untrusted intermediate listed FIRST!) *)
      val rOk = Pki.verifyTlsServer {
        chain = [leafCert, crossInterCert, interCert],
        hostName = "api.example.com", trustStore = store, verifyTime = tNow,
        stapledOcsp = NONE, tlsSctList = NONE, ctLogs = [], requireCtScts = 0,
        spkiPinsSha256 = [X509.spkiSha256 interCert]
      }
      val rWild = Pki.verifyTlsServer {
        chain = [leafCert, interCert], hostName = "v1.svc.example.com",
        trustStore = store, verifyTime = tNow, stapledOcsp = NONE, tlsSctList = NONE,
        ctLogs = [], requireCtScts = 0, spkiPinsSha256 = []
      }
      val rBadHost = Pki.verifyTlsServer {
        chain = [leafCert, interCert], hostName = "wrong.example.com",
        trustStore = store, verifyTime = tNow, stapledOcsp = NONE, tlsSctList = NONE,
        ctLogs = [], requireCtScts = 0, spkiPinsSha256 = []
      }
      val rExpired = Pki.verifyTlsServer {
        chain = [leafCert, interCert], hostName = "api.example.com",
        trustStore = store, verifyTime = tExp, stapledOcsp = NONE, tlsSctList = NONE,
        ctLogs = [], requireCtScts = 0, spkiPinsSha256 = []
      }
      val rBadPin = Pki.verifyTlsServer {
        chain = [leafCert, interCert], hostName = "api.example.com",
        trustStore = store, verifyTime = tNow, stapledOcsp = NONE, tlsSctList = NONE,
        ctLogs = [], requireCtScts = 0, spkiPinsSha256 = [Word8Vector.tabulate (32, fn _ => 0wxAA)]
      }

      (* Excluded NameConstraint violation *)
      val badNcLeaf = X509Builder.issueTlsServer rng {
        issuerCert = interCert, issuerKey = interKey,
        subject = PkiName.fromRfc4514 "CN=bad.example.com",
        subjectPublicKey = PkiKey.publicOf leafKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256,
        notBefore = t0, notAfter = t1, dnsNames = ["bad.example.com"], ipAddresses = [], extraExtensions = []
      }
      val rBadNc = Pki.verifyTlsServer {
        chain = [badNcLeaf, interCert], hostName = "bad.example.com",
        trustStore = store, verifyTime = tNow, stapledOcsp = NONE, tlsSctList = NONE,
        ctLogs = [], requireCtScts = 0, spkiPinsSha256 = []
      }

      (* Critical unknown extension MUST be rejected *)
      val critUnkLeaf = X509Builder.issueTlsServer rng {
        issuerCert = interCert, issuerKey = interKey,
        subject = PkiName.fromRfc4514 "CN=unk.example.com",
        subjectPublicKey = PkiKey.publicOf leafKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256,
        notBefore = t0, notAfter = t1, dnsNames = ["unk.example.com"], ipAddresses = [],
        extraExtensions = [{oid = Asn1Oid.parse "1.2.3.4.5.6.7.8.9", critical = true,
                            rawValue = Word8Vector.fromList [0w5, 0w0], parsed = X509Ext.ExtUnknown (Word8Vector.fromList [0w5, 0w0])}]
      }
      val rCritUnk = Pki.verifyTlsServer {
        chain = [critUnkLeaf, interCert], hostName = "unk.example.com",
        trustStore = store, verifyTime = tNow, stapledOcsp = NONE, tlsSctList = NONE,
        ctLogs = [], requireCtScts = 0, spkiPinsSha256 = []
      }

      (* mTLS client cert verification *)
      val clientCert = X509Builder.issueTlsClient rng {
        issuerCert = interCert, issuerKey = interKey,
        subject = PkiName.fromRfc4514 "CN=client1.example.com",
        subjectPublicKey = PkiKey.publicOf leafKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256,
        notBefore = t0, notAfter = t1, sans = [PkiName.GnDnsName "client1.example.com"], extraExtensions = []
      }
      val rClient = Pki.verifyTlsClient {chain = [clientCert, interCert], trustStore = store, verifyTime = tNow}
      val rClientAsServer = Pki.verifyTlsServer {
        chain = [clientCert, interCert], hostName = "client1.example.com",
        trustStore = store, verifyTime = tNow, stapledOcsp = NONE, tlsSctList = NONE,
        ctLogs = [], requireCtScts = 0, spkiPinsSha256 = []
      }

      (* Bug #6: HardFail revocation with empty CRL/OCSP must fail closed *)
      val hardOpts0 = PkiVerify.defaultWebPkiOptions {trustStore = store, verifyTime = tNow}
      val hardOpts : PkiVerify.verify_options = {
        profile = #profile hardOpts0, verifyTime = #verifyTime hardOpts0,
        trustStore = #trustStore hardOpts0, intermediates = [interCert],
        requiredEku = #requiredEku hardOpts0, host = SOME (PkiHost.parseHostId "api.example.com"),
        allowCommonNameFallback = #allowCommonNameFallback hardOpts0,
        minRsaBits = #minRsaBits hardOpts0, allowSha1 = #allowSha1 hardOpts0,
        requireCtScts = #requireCtScts hardOpts0, ctLogs = [],
        stapledOcsp = NONE, tlsSctList = NONE, crls = [],
        revocationMode = PkiVerify.HardFail, fetchCrl = NONE, fetchOcsp = NONE,
        spkiPinsSha256 = [], initialPolicySet = [],
        requireExplicitPolicy = false, inhibitPolicyMapping = false, inhibitAnyPolicy = false,
        limits = #limits hardOpts0
      }
      val rHardNoRev = PkiVerify.verify hardOpts leafCert

      (* Bug #20: IPv6 URI SAN [2001:db8::1]:8080 under DNS permitted NameConstraints *)
      val ipv6UriLeaf = X509Builder.issueTlsClient rng {
        issuerCert = interCert, issuerKey = interKey,
        subject = PkiName.fromRfc4514 "CN=api.example.com",
        subjectPublicKey = PkiKey.publicOf leafKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256,
        notBefore = t0, notAfter = t1,
        sans = [PkiName.GnDnsName "api.example.com", PkiName.GnUri "https://[2001:db8::1]:8080/v1"],
        extraExtensions = []
      }
      val ncUriPerm : X509Ext.name_constraints = {
        permitted = [{base = PkiName.GnUri "2001:db8:0:0::1", minimum = 0, maximum = NONE}],
        excluded = []
      }
      val ncUriDeny : X509Ext.name_constraints = {
        permitted = [{base = PkiName.GnUri "example.com", minimum = 0, maximum = NONE}],
        excluded = []
      }
      val (ncUriOk, _) = PkiHost.checkNameConstraints {constraints = [ncUriPerm], cert = ipv6UriLeaf, maxChecks = 64}
      val (ncUriBlocked, _) = PkiHost.checkNameConstraints {constraints = [ncUriDeny], cert = ipv6UriLeaf, maxChecks = 64}
    in
      check "WebPKI cross-signed DAG & SPKI pin passes" (#valid rOk andalso length (#verifiedChain rOk) = 3);
      check "WebPKI wildcard passes" (#valid rWild);
      check "WebPKI wrong hostname rejected" (not (#valid rBadHost));
      check "WebPKI expired cert rejected" (not (#valid rExpired));
      check "WebPKI wrong SPKI pin rejected" (not (#valid rBadPin));
      check "NameConstraints excluded subtree rejected" (not (#valid rBadNc));
      check "Critical unknown extension rejected" (not (#valid rCritUnk));
      check "mTLS clientAuth passes, rejected as serverAuth" (#valid rClient andalso not (#valid rClientAsServer));
      check "HardFail revocation with no CRL/OCSP fails closed" (not (#valid rHardNoRev));
      check "IPv6 URI SAN under GnUri NameConstraints strips brackets & port" (ncUriOk andalso not ncUriBlocked)
    end

  fun testHostAndVerifySecurityRegressions () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "pki-verify-sec-2")
      val t0 = inst "2026-01-01T00:00:00Z"
      val tNow = inst "2026-06-15T12:00:00Z"
      val t1 = inst "2028-01-01T00:00:00Z"
      fun mkEd () = let val k = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed k, pub = #publicKey k} end

      val rootKey = mkEd ()
      val rootCert = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=Sec Root CA", key = rootKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, pathLenConstraint = SOME 0, extraExtensions = []
      }
      val store = PkiTrustStore.fromCerts [rootCert]

      (* 1. PkiHost NUL, whitespace, IP wildcard, empty label, trailing-dot cert pattern rejections *)
      val hostHardeningOk =
        not (PkiHost.matchDnsPattern {pattern = "api.example.com\000.evil.com", host = "api.example.com"})
        andalso not (PkiHost.matchDnsPattern {pattern = " *.example.com ", host = "api.example.com"})
        andalso not (PkiHost.matchDnsPattern {pattern = "*.1.1", host = "127.0.1.1"})
        andalso not (PkiHost.matchDnsPattern {pattern = "*..com", host = "a..com"})
        andalso not (PkiHost.matchDnsPattern {pattern = "api.example.com.", host = "api.example.com"})

      (* 2. IPv4-only NameConstraints MUST reject IPv6 SAN (no family bypass!) *)
      val v6Bytes = valOf (Hex.decode "20010db8000000000000000000000001")
      val v4PermCidr = valOf (Hex.decode "0a000000ff000000") (* 10.0.0.0/8 *)
      val leafKey = mkEd ()
      val v6Leaf = X509Builder.issueTlsServer rng {
        issuerCert = rootCert, issuerKey = rootKey, subject = PkiName.fromRfc4514 "CN=v6",
        subjectPublicKey = PkiKey.publicOf leafKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, dnsNames = [], ipAddresses = [v6Bytes], extraExtensions = []
      }
      val (v6NcOk, _) = PkiHost.checkNameConstraints {
        constraints = [{permitted = [{base = PkiName.GnIpAddress v4PermCidr, minimum = 0, maximum = NONE}], excluded = []}],
        cert = v6Leaf, maxChecks = 64
      }

      (* 3. Excluded DNS NameConstraint MUST reject overlapping wildcard SAN '*.example.com' *)
      val wildLeaf = X509Builder.issueTlsServer rng {
        issuerCert = rootCert, issuerKey = rootKey, subject = PkiName.fromRfc4514 "CN=wild",
        subjectPublicKey = PkiKey.publicOf leafKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, dnsNames = ["*.example.com"], ipAddresses = [], extraExtensions = []
      }
      val (wildExclOk, _) = PkiHost.checkNameConstraints {
        constraints = [{permitted = [], excluded = [{base = PkiName.GnDnsName "bad.example.com", minimum = 0, maximum = NONE}]}],
        cert = wildLeaf, maxChecks = 64
      }

      (* 4. RFC 5280 exact-host vs leading-dot for rfc822Name + Subject DN emailAddress check *)
      val emailSubLeaf = X509Builder.issueTlsClient rng {
        issuerCert = rootCert, issuerKey = rootKey, subject = PkiName.fromRfc4514 "CN=alice,emailAddress=alice@sub.example.com",
        subjectPublicKey = PkiKey.publicOf leafKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, sans = [], extraExtensions = []
      }
      val (emailExactOk, _) = PkiHost.checkNameConstraints {
        constraints = [{permitted = [{base = PkiName.GnRfc822Name "example.com", minimum = 0, maximum = NONE}], excluded = []}],
        cert = emailSubLeaf, maxChecks = 64
      }
      val (emailDotOk, _) = PkiHost.checkNameConstraints {
        constraints = [{permitted = [{base = PkiName.GnRfc822Name ".example.com", minimum = 0, maximum = NONE}], excluded = []}],
        cert = emailSubLeaf, maxChecks = 64
      }

      (* 5. Non-zero GeneralSubtree minimum fails closed *)
      val (minNonZeroOk, _) = PkiHost.checkNameConstraints {
        constraints = [{permitted = [{base = PkiName.GnDnsName "example.com", minimum = 1, maximum = NONE}], excluded = []}],
        cert = wildLeaf, maxChecks = 64
      }

      (* 6. Self-issued intermediate does NOT consume pathLen=0 *)
      val selfIssKey = mkEd ()
      val selfIssInter = X509Builder.issueIntermediateCa rng {
        issuerCert = rootCert, issuerKey = rootKey, subject = #subject rootCert,
        subjectPublicKey = PkiKey.publicOf selfIssKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, pathLenConstraint = NONE, nameConstraints = NONE, extraExtensions = []
      }
      val leafUnderSelfIss = X509Builder.issueTlsServer rng {
        issuerCert = selfIssInter, issuerKey = selfIssKey, subject = PkiName.fromRfc4514 "CN=ok.example.com",
        subjectPublicKey = PkiKey.publicOf leafKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, dnsNames = ["ok.example.com"], ipAddresses = [], extraExtensions = []
      }
      val rSelfIss = Pki.verifyTlsServer {
        chain = [leafUnderSelfIss, selfIssInter], hostName = "ok.example.com",
        trustStore = store, verifyTime = tNow, stapledOcsp = NONE, tlsSctList = NONE,
        ctLogs = [], requireCtScts = 0, spkiPinsSha256 = []
      }

      (* 7. Non-CA leaf trying to sign another leaf MUST fail *)
      val nonCaCert = X509Builder.issueTlsServer rng {
        issuerCert = rootCert, issuerKey = rootKey, subject = PkiName.fromRfc4514 "CN=Not A CA",
        subjectPublicKey = PkiKey.publicOf leafKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, dnsNames = ["notca.example.com"], ipAddresses = [], extraExtensions = []
      }
      val forgedLeaf = X509Builder.issueTlsServer rng {
        issuerCert = nonCaCert, issuerKey = leafKey, subject = PkiName.fromRfc4514 "CN=forged.example.com",
        subjectPublicKey = PkiKey.publicOf leafKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, dnsNames = ["forged.example.com"], ipAddresses = [], extraExtensions = []
      }
      val rNonCa = Pki.verifyTlsServer {
        chain = [forgedLeaf, nonCaCert], hostName = "forged.example.com",
        trustStore = store, verifyTime = tNow, stapledOcsp = NONE, tlsSctList = NONE,
        ctLogs = [], requireCtScts = 0, spkiPinsSha256 = []
      }

      (* 8. Non-critical CT precertificate poison MUST STILL be rejected *)
      val poisonLeaf = X509Builder.issueTlsServer rng {
        issuerCert = rootCert, issuerKey = rootKey, subject = PkiName.fromRfc4514 "CN=poison.example.com",
        subjectPublicKey = PkiKey.publicOf leafKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, dnsNames = ["poison.example.com"], ipAddresses = [],
        extraExtensions = [X509Ext.make {critical = false, value = X509Ext.ExtCtPrecertPoison}]
      }
      val rPoison = Pki.verifyTlsServer {
        chain = [poisonLeaf], hostName = "poison.example.com",
        trustStore = store, verifyTime = tNow, stapledOcsp = NONE, tlsSctList = NONE,
        ctLogs = [], requireCtScts = 0, spkiPinsSha256 = []
      }

      (* 9. RFC 5280 section 6.1.5(a): requireExplicitPolicy=1 on intermediate rejects leaf with no policy *)
      val polRoot = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=Pol Root", key = rootKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, pathLenConstraint = SOME 2, extraExtensions = []
      }
      val polInterKey = mkEd ()
      val polInter = X509Builder.issueIntermediateCa rng {
        issuerCert = polRoot, issuerKey = rootKey, subject = PkiName.fromRfc4514 "CN=Pol Inter",
        subjectPublicKey = PkiKey.publicOf polInterKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, pathLenConstraint = SOME 0, nameConstraints = NONE,
        extraExtensions = [
          X509Ext.make {critical = false, value = X509Ext.ExtCertificatePolicies [Asn1Oid.parse "1.2.3.4"]},
          X509Ext.make {critical = true, value = X509Ext.ExtPolicyConstraints {requireExplicitPolicy = SOME 1, inhibitPolicyMapping = NONE}}
        ]
      }
      val noPolLeaf = X509Builder.issueTlsServer rng {
        issuerCert = polInter, issuerKey = polInterKey, subject = PkiName.fromRfc4514 "CN=nopol.example.com",
        subjectPublicKey = PkiKey.publicOf leafKey, sigAlg = PkiAlg.Ed25519,
        notBefore = t0, notAfter = t1, dnsNames = ["nopol.example.com"], ipAddresses = [], extraExtensions = []
      }
      val pkixOpts0 = PkiVerify.defaultPkixOptions {trustStore = PkiTrustStore.fromCerts [polRoot], verifyTime = tNow}
      val rPolFail = PkiVerify.verify {
        profile = #profile pkixOpts0, verifyTime = tNow, trustStore = #trustStore pkixOpts0,
        intermediates = [polInter], requiredEku = NONE, host = NONE, allowCommonNameFallback = false,
        minRsaBits = 1024, allowSha1 = false, requireCtScts = 0, ctLogs = [],
        stapledOcsp = NONE, tlsSctList = NONE, crls = [], revocationMode = PkiVerify.NoRevocation,
        fetchCrl = NONE, fetchOcsp = NONE, spkiPinsSha256 = [], initialPolicySet = [PkiOid.anyPolicy],
        requireExplicitPolicy = false, inhibitPolicyMapping = false, inhibitAnyPolicy = false,
        limits = PkiConfig.defaultLimits
      } noPolLeaf

      (* 10. Invalid hostName in Pki.verifyTlsServer returns invalid result instead of raising *)
      val rBadHostInput = Pki.verifyTlsServer {
        chain = [wildLeaf], hostName = "bad\000host",
        trustStore = store, verifyTime = tNow, stapledOcsp = NONE, tlsSctList = NONE,
        ctLogs = [], requireCtScts = 0, spkiPinsSha256 = []
      }
    in
      check "PkiHost rejects NUL bytes, whitespace, IP wildcards, empty labels, trailing-dot patterns" hostHardeningOk;
      check "IPv4-only permitted NameConstraints rejects IPv6 SAN" (not v6NcOk);
      check "Excluded DNS NameConstraints rejects overlapping wildcard SAN" (not wildExclOk);
      check "RFC 5280 rfc822Name exact-host vs leading-dot on Subject DN emailAddress" (not emailExactOk andalso emailDotOk);
      check "NameConstraints rejects non-zero GeneralSubtree minimum" (not minNonZeroOk);
      check "Self-issued intermediate does not consume pathLen=0" (#valid rSelfIss);
      check "Non-CA certificate signing leaf is rejected" (not (#valid rNonCa));
      check "Non-critical CT precertificate poison is rejected" (not (#valid rPoison));
      check "RFC 5280 requireExplicitPolicy=1 on intermediate rejects policy-less leaf" (not (#valid rPolFail));
      check "Pki.verifyTlsServer handles invalid hostName without raising" (not (#valid rBadHostInput))
    end

  val tests =
    Test.describe "pki/verify-host-store"
      [Test.it "host-and-wildcard-rules" testHostAndWildcardRules,
       Test.it "webpki-chain-cross-sign-nc-and-mtls" testWebPkiChainCrossSignNameConstraintsAndPkix,
       Test.it "host-and-verify-security-regressions" testHostAndVerifySecurityRegressions]
end

structure PkiVerifyHostStoreMain = Main (struct val name = "pki/verify-host-store" val tests = PkiVerifyHostStoreTests.tests end)
val () = PkiVerifyHostStoreMain.main ()
