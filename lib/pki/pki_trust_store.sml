(* PkiTrustStore: DN- and SKID-indexed X.509 trust anchor store with system CA
   bundle auto-discovery and OpenSSL hashed directory support
   (docs/plans/lib/pki.md, M8).

   Implements: PKI_TRUST_STORE *)
structure PkiTrustStore :> PKI_TRUST_STORE =
struct
  type store = {
    byDn : X509.certificate list StringMap.map,
    byFp : X509.certificate StringMap.map,
    all : X509.certificate list
  }

  val empty : store = {byDn = StringMap.empty, byFp = StringMap.empty, all = []}
  fun count ({all, ...} : store) = length all
  fun roots ({all, ...} : store) = all

  fun fpHex (c : X509.certificate) : string =
    Hex.encode (X509.fingerprintSha256 c)

  fun addCert (st as {byDn, byFp, all} : store, cert : X509.certificate) : store =
    let val fp = fpHex cert
    in
      if isSome (StringMap.find (byFp, fp)) then st
      else
        let
          val dnKey = PkiName.canonicalKey (#subject cert)
          val prev = Option.getOpt (StringMap.find (byDn, dnKey), [])
        in
          {byDn = StringMap.insert (byDn, dnKey, cert :: prev),
           byFp = StringMap.insert (byFp, fp, cert),
           all = cert :: all}
        end
    end

  fun fromCerts cs = List.foldl (fn (c, st) => addCert (st, c)) empty cs

  val lenientPemCfg = Asn1Config.withPemMode Asn1Config.PemLenient Asn1Config.ber

  fun addPemBundle (st : store, pem : string) : store =
    let
      val blks = Asn1.parsePemAll lenientPemCfg pem
        handle Asn1Pos.Asn1Error _ => []
      fun addOne (b : Asn1.pem_block, acc : store) =
        if #label b = "CERTIFICATE" orelse #label b = "X509 CERTIFICATE" orelse #label b = "TRUSTED CERTIFICATE" then
          (addCert (acc, X509.parseDerWith (PkiConfig.WebPkiCompat, PkiConfig.defaultLimits) (#bytes b))
           handle PkiConfig.PkiError _ => acc)
        else acc
    in List.foldl addOne st blks end

  val maxStoreFileBytes : IntInf.int = IntInf.fromInt (32 * 1024 * 1024)

  fun readFileText (path : string) : string option =
    SOME (FileIo.readTextBounded (maxStoreFileBytes, path))
    handle IO.Io _ => NONE
         | FileIo.FileTooLarge _ => NONE

  fun addPemFile (st : store, path : string) : store =
    let
      val txt = FileIo.readTextBounded (maxStoreFileBytes, path)
        handle FileIo.FileTooLarge _ =>
                 raise PkiConfig.PkiError {kind = PkiConfig.SecurityLimitExceeded, code = "PKI-STORE-LIMIT", message = "CA bundle file exceeds 32 MiB limit: " ^ path}
             | IO.Io _ =>
                 raise PkiConfig.PkiError {kind = PkiConfig.IoError, code = "PKI-STORE-IO", message = "cannot read CA bundle file: " ^ path}
    in
      addPemBundle (st, txt)
    end

  fun isHashedCertName (f : string) : bool =
    let
      val n = String.size f
      fun isHex c = Char.isDigit c orelse (c >= #"a" andalso c <= #"f") orelse (c >= #"A" andalso c <= #"F")
    in
      n >= 10 andalso String.sub (f, 8) = #"."
      andalso List.all isHex (String.explode (String.substring (f, 0, 8)))
      andalso List.all Char.isDigit (String.explode (String.extract (f, 9, NONE)))
    end

  fun addDirectory (st : store, dir : string) : store =
    let
      val ds = OS.FileSys.openDir dir
      fun readAll acc =
        case OS.FileSys.readDir ds of
          NONE => (OS.FileSys.closeDir ds; ListSort.sort String.compare acc)
        | SOME entry => readAll (entry :: acc)
      val entries =
        readAll []
        handle ex => ((OS.FileSys.closeDir ds handle _ => ()); raise ex)
      fun loadOne (entry, acc) =
        if entry = "." orelse entry = ".." then acc
        else if String.isSuffix ".pem" entry orelse String.isSuffix ".crt" entry orelse isHashedCertName entry then
          let val full = OS.Path.joinDirFile {dir = dir, file = entry}
          in
            case readFileText full of
              SOME txt => addPemBundle (acc, txt)
            | NONE => acc
          end
        else acc
    in List.foldl loadOne st entries end
    handle OS.SysErr _ => st

  fun loadSystem () : store =
    let
      val st0 =
        case OS.Process.getEnv "SSL_CERT_FILE" of
          SOME p => if p <> "" then (addPemFile (empty, p) handle PkiConfig.PkiError _ => empty) else empty
        | NONE => empty
      val st1 =
        case OS.Process.getEnv "SSL_CERT_DIR" of
          SOME d => if d <> "" then addDirectory (st0, d) else st0
        | NONE => st0
    in
      if count st1 > 0 then st1
      else
        let
          val candidates = [
            "/etc/ssl/certs/ca-certificates.crt",
            "/etc/pki/tls/certs/ca-bundle.crt",
            "/etc/ssl/ca-bundle.pem",
            "/etc/ssl/cert.pem",
            "/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem"
          ]
          fun tryFiles [] =
                let val d = addDirectory (empty, "/etc/ssl/certs")
                in d end
            | tryFiles (p :: rest) =
                case readFileText p of
                  SOME txt => addPemBundle (empty, txt)
                | NONE => tryFiles rest
        in tryFiles candidates end
    end

  fun findIssuers ({byDn, ...} : store, cert : X509.certificate) : X509.certificate list =
    let
      val key = PkiName.canonicalKey (#issuer cert)
      val cands = Option.getOpt (StringMap.find (byDn, key), [])
    in
      case Option.mapPartial #keyIdentifier (X509.authorityKeyId cert) of
        NONE => cands
      | SOME akid =>
          let
            val (matches, others) = List.partition (fn r => X509.subjectKeyId r = SOME akid) cands
          in matches @ others end
    end

  fun contains ({byFp, ...} : store, cert : X509.certificate) : bool =
    isSome (StringMap.find (byFp, fpHex cert))
end
