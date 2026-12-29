(* TlsConfig: Client and server TLS configurations, DoS limits, dynamic SNI/ALPN
   selectors, mTLS policies, and SSLKEYLOGFILE helper (docs/plans/lib/tls.md, M2).

   Implements: TLS_CONFIG *)
structure TlsConfig :> TLS_CONFIG =
struct
  type limits = {
    maxHandshakeBytes : int,
    maxCertChainBytes : int,
    maxCertChainLen : int,
    maxFragmentLen : int,
    maxEmptyRecords : int,
    maxSessionTickets : int,
    maxKeyUpdates : int,
    maxEarlyDataBytes : int,
    pkiLimits : PkiConfig.limits
  }

  val defaultLimits : limits = {
    maxHandshakeBytes = 65536,
    maxCertChainBytes = 65536,
    maxCertChainLen = 10,
    maxFragmentLen = 16384,
    maxEmptyRecords = 32,
    maxSessionTickets = 8,
    maxKeyUpdates = 32,
    maxEarlyDataBytes = 16384,
    pkiLimits = PkiConfig.defaultLimits
  }

  type verify_context = {
    chain : X509.certificate list,
    serverName : string option,
    verifyTime : DateTime.instant,
    ocspResponse : Word8Vector.vector option,
    sctList : Word8Vector.vector option,
    trustStore : PkiTrustStore.store
  }

  type client_cert_request = {
    certificateAuthorities : PkiName.name list,
    signatureSchemes : TlsTypes.sig_scheme list
  }

  type server_identity = {
    identity : Pki.tls_identity,
    ocspStaple : Word8Vector.vector option,
    sctList : Word8Vector.vector option
  }

  type client_hello_info = {
    serverName : string option,
    alpnProtocols : string list,
    supportedVersions : TlsTypes.version list,
    cipherSuites : Word16.word list,
    namedGroups : Word16.word list,
    signatureSchemes : Word16.word list
  }

  datatype client_auth_mode =
      NoClientAuth
    | RequestClientCert
    | RequireAnyClientCert
    | VerifyClientCertIfGiven
    | RequireAndVerifyClientCert

  type client_view = {
    minVersion : TlsTypes.version,
    maxVersion : TlsTypes.version,
    cipherSuites : TlsTypes.cipher_suite list,
    namedGroups : TlsTypes.named_group list,
    signatureSchemes : TlsTypes.sig_scheme list,
    alpnProtocols : string list,
    serverName : string option,
    trustStore : PkiTrustStore.store,
    selectClientIdentity : client_cert_request -> Pki.tls_identity option,
    sessionCache : TlsSession.client_cache option,
    enableEarlyData : bool,
    requestOcspStaple : bool,
    requestSct : bool,
    ctLogs : PkiCt.ct_log list,
    requireCtScts : int,
    spkiPinsSha256 : Word8Vector.vector list,
    revocationMode : PkiVerify.revocation_mode,
    crls : X509Crl.crl list,
    allowCommonNameFallback : bool,
    minRsaBits : int,
    requireExtendedMasterSecret : bool,
    requireCloseNotify : bool,
    verifyCertificate : (verify_context -> PkiVerify.verify_result) option,
    insecureSkipVerify : bool,
    recordSizeLimit : int option,
    middleboxCompat : bool,
    rng : CryptoRandom.source,
    clock : unit -> DateTime.instant,
    keyLog : (string -> unit) option,
    limits : limits
  }

  type server_view = {
    minVersion : TlsTypes.version,
    maxVersion : TlsTypes.version,
    cipherSuites : TlsTypes.cipher_suite list,
    namedGroups : TlsTypes.named_group list,
    signatureSchemes : TlsTypes.sig_scheme list,
    selectIdentity : client_hello_info -> server_identity option,
    alpnProtocols : string list,
    selectAlpn : ({serverName : string option, offered : string list} -> string option) option,
    requireAlpn : bool,
    clientAuth : client_auth_mode,
    clientTrustStore : PkiTrustStore.store,
    clientCaNames : PkiName.name list option,
    verifyClientCertificate : (verify_context -> PkiVerify.verify_result) option,
    ticketKeyRing : TlsSession.ticket_key_ring option,
    sessionTicketsPerConn : int,
    sessionCache : TlsSession.server_session_cache option,
    maxEarlyDataBytes : int,
    antiReplay : TlsSession.anti_replay option,
    preferServerCipherOrder : bool,
    requireExtendedMasterSecret : bool,
    requireCloseNotify : bool,
    recordSizeLimit : int option,
    middleboxCompat : bool,
    rng : CryptoRandom.source,
    clock : unit -> DateTime.instant,
    keyLog : (string -> unit) option,
    limits : limits
  }

  type client_config = client_view
  type server_config = server_view

  fun client {trustStore} : client_config = {
    minVersion = TlsTypes.Tls12,
    maxVersion = TlsTypes.Tls13,
    cipherSuites = TlsTypes.defaultSuites,
    namedGroups = TlsTypes.defaultGroups,
    signatureSchemes = TlsTypes.defaultSigSchemes,
    alpnProtocols = [],
    serverName = NONE,
    trustStore = trustStore,
    selectClientIdentity = fn _ => NONE,
    sessionCache = NONE,
    enableEarlyData = false,
    requestOcspStaple = true,
    requestSct = true,
    ctLogs = [],
    requireCtScts = 0,
    spkiPinsSha256 = [],
    revocationMode = PkiVerify.StapledOcspOnly,
    crls = [],
    allowCommonNameFallback = false,
    minRsaBits = 2048,
    requireExtendedMasterSecret = true,
    requireCloseNotify = false,
    verifyCertificate = NONE,
    insecureSkipVerify = false,
    recordSizeLimit = NONE,
    middleboxCompat = true,
    rng = CryptoRandom.OsRandom,
    clock = PkiConfig.nowInstant,
    keyLog = NONE,
    limits = defaultLimits
  }

  fun clientSystem () = client {trustStore = PkiTrustStore.loadSystem ()}

  fun updClient (c : client_config) f : client_config = f c

  fun withClientVersions (mn, mx) c = updClient c (fn r => {
    minVersion = mn, maxVersion = mx, cipherSuites = #cipherSuites r, namedGroups = #namedGroups r,
    signatureSchemes = #signatureSchemes r, alpnProtocols = #alpnProtocols r, serverName = #serverName r,
    trustStore = #trustStore r, selectClientIdentity = #selectClientIdentity r, sessionCache = #sessionCache r,
    enableEarlyData = #enableEarlyData r, requestOcspStaple = #requestOcspStaple r, requestSct = #requestSct r,
    ctLogs = #ctLogs r, requireCtScts = #requireCtScts r, spkiPinsSha256 = #spkiPinsSha256 r,
    revocationMode = #revocationMode r, crls = #crls r, allowCommonNameFallback = #allowCommonNameFallback r,
    minRsaBits = #minRsaBits r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, verifyCertificate = #verifyCertificate r,
    insecureSkipVerify = #insecureSkipVerify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withClientTls13Only c = withClientVersions (TlsTypes.Tls13, TlsTypes.Tls13) c

  fun withClientSuites xs c = updClient c (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = xs, namedGroups = #namedGroups r,
    signatureSchemes = #signatureSchemes r, alpnProtocols = #alpnProtocols r, serverName = #serverName r,
    trustStore = #trustStore r, selectClientIdentity = #selectClientIdentity r, sessionCache = #sessionCache r,
    enableEarlyData = #enableEarlyData r, requestOcspStaple = #requestOcspStaple r, requestSct = #requestSct r,
    ctLogs = #ctLogs r, requireCtScts = #requireCtScts r, spkiPinsSha256 = #spkiPinsSha256 r,
    revocationMode = #revocationMode r, crls = #crls r, allowCommonNameFallback = #allowCommonNameFallback r,
    minRsaBits = #minRsaBits r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, verifyCertificate = #verifyCertificate r,
    insecureSkipVerify = #insecureSkipVerify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withClientGroups xs c = updClient c (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r, namedGroups = xs,
    signatureSchemes = #signatureSchemes r, alpnProtocols = #alpnProtocols r, serverName = #serverName r,
    trustStore = #trustStore r, selectClientIdentity = #selectClientIdentity r, sessionCache = #sessionCache r,
    enableEarlyData = #enableEarlyData r, requestOcspStaple = #requestOcspStaple r, requestSct = #requestSct r,
    ctLogs = #ctLogs r, requireCtScts = #requireCtScts r, spkiPinsSha256 = #spkiPinsSha256 r,
    revocationMode = #revocationMode r, crls = #crls r, allowCommonNameFallback = #allowCommonNameFallback r,
    minRsaBits = #minRsaBits r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, verifyCertificate = #verifyCertificate r,
    insecureSkipVerify = #insecureSkipVerify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withClientSigSchemes xs c = updClient c (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r, namedGroups = #namedGroups r,
    signatureSchemes = xs, alpnProtocols = #alpnProtocols r, serverName = #serverName r,
    trustStore = #trustStore r, selectClientIdentity = #selectClientIdentity r, sessionCache = #sessionCache r,
    enableEarlyData = #enableEarlyData r, requestOcspStaple = #requestOcspStaple r, requestSct = #requestSct r,
    ctLogs = #ctLogs r, requireCtScts = #requireCtScts r, spkiPinsSha256 = #spkiPinsSha256 r,
    revocationMode = #revocationMode r, crls = #crls r, allowCommonNameFallback = #allowCommonNameFallback r,
    minRsaBits = #minRsaBits r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, verifyCertificate = #verifyCertificate r,
    insecureSkipVerify = #insecureSkipVerify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withClientAlpn ps c = updClient c (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r, namedGroups = #namedGroups r,
    signatureSchemes = #signatureSchemes r, alpnProtocols = ps, serverName = #serverName r,
    trustStore = #trustStore r, selectClientIdentity = #selectClientIdentity r, sessionCache = #sessionCache r,
    enableEarlyData = #enableEarlyData r, requestOcspStaple = #requestOcspStaple r, requestSct = #requestSct r,
    ctLogs = #ctLogs r, requireCtScts = #requireCtScts r, spkiPinsSha256 = #spkiPinsSha256 r,
    revocationMode = #revocationMode r, crls = #crls r, allowCommonNameFallback = #allowCommonNameFallback r,
    minRsaBits = #minRsaBits r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, verifyCertificate = #verifyCertificate r,
    insecureSkipVerify = #insecureSkipVerify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withClientServerName sni c = updClient c (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r, namedGroups = #namedGroups r,
    signatureSchemes = #signatureSchemes r, alpnProtocols = #alpnProtocols r, serverName = sni,
    trustStore = #trustStore r, selectClientIdentity = #selectClientIdentity r, sessionCache = #sessionCache r,
    enableEarlyData = #enableEarlyData r, requestOcspStaple = #requestOcspStaple r, requestSct = #requestSct r,
    ctLogs = #ctLogs r, requireCtScts = #requireCtScts r, spkiPinsSha256 = #spkiPinsSha256 r,
    revocationMode = #revocationMode r, crls = #crls r, allowCommonNameFallback = #allowCommonNameFallback r,
    minRsaBits = #minRsaBits r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, verifyCertificate = #verifyCertificate r,
    insecureSkipVerify = #insecureSkipVerify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withClientIdentitySelector f c = updClient c (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r, namedGroups = #namedGroups r,
    signatureSchemes = #signatureSchemes r, alpnProtocols = #alpnProtocols r, serverName = #serverName r,
    trustStore = #trustStore r, selectClientIdentity = f, sessionCache = #sessionCache r,
    enableEarlyData = #enableEarlyData r, requestOcspStaple = #requestOcspStaple r, requestSct = #requestSct r,
    ctLogs = #ctLogs r, requireCtScts = #requireCtScts r, spkiPinsSha256 = #spkiPinsSha256 r,
    revocationMode = #revocationMode r, crls = #crls r, allowCommonNameFallback = #allowCommonNameFallback r,
    minRsaBits = #minRsaBits r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, verifyCertificate = #verifyCertificate r,
    insecureSkipVerify = #insecureSkipVerify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withClientIdentity id c = withClientIdentitySelector (fn _ => SOME id) c

  fun withClientSessionCache cacheOpt c = updClient c (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r, namedGroups = #namedGroups r,
    signatureSchemes = #signatureSchemes r, alpnProtocols = #alpnProtocols r, serverName = #serverName r,
    trustStore = #trustStore r, selectClientIdentity = #selectClientIdentity r, sessionCache = cacheOpt,
    enableEarlyData = #enableEarlyData r, requestOcspStaple = #requestOcspStaple r, requestSct = #requestSct r,
    ctLogs = #ctLogs r, requireCtScts = #requireCtScts r, spkiPinsSha256 = #spkiPinsSha256 r,
    revocationMode = #revocationMode r, crls = #crls r, allowCommonNameFallback = #allowCommonNameFallback r,
    minRsaBits = #minRsaBits r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, verifyCertificate = #verifyCertificate r,
    insecureSkipVerify = #insecureSkipVerify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withClientEarlyData b c = updClient c (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r, namedGroups = #namedGroups r,
    signatureSchemes = #signatureSchemes r, alpnProtocols = #alpnProtocols r, serverName = #serverName r,
    trustStore = #trustStore r, selectClientIdentity = #selectClientIdentity r, sessionCache = #sessionCache r,
    enableEarlyData = b, requestOcspStaple = #requestOcspStaple r, requestSct = #requestSct r,
    ctLogs = #ctLogs r, requireCtScts = #requireCtScts r, spkiPinsSha256 = #spkiPinsSha256 r,
    revocationMode = #revocationMode r, crls = #crls r, allowCommonNameFallback = #allowCommonNameFallback r,
    minRsaBits = #minRsaBits r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, verifyCertificate = #verifyCertificate r,
    insecureSkipVerify = #insecureSkipVerify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withClientOcspStapling b c = updClient c (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r, namedGroups = #namedGroups r,
    signatureSchemes = #signatureSchemes r, alpnProtocols = #alpnProtocols r, serverName = #serverName r,
    trustStore = #trustStore r, selectClientIdentity = #selectClientIdentity r, sessionCache = #sessionCache r,
    enableEarlyData = #enableEarlyData r, requestOcspStaple = b, requestSct = #requestSct r,
    ctLogs = #ctLogs r, requireCtScts = #requireCtScts r, spkiPinsSha256 = #spkiPinsSha256 r,
    revocationMode = #revocationMode r, crls = #crls r, allowCommonNameFallback = #allowCommonNameFallback r,
    minRsaBits = #minRsaBits r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, verifyCertificate = #verifyCertificate r,
    insecureSkipVerify = #insecureSkipVerify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withClientCt {logs, requireScts} c = updClient c (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r, namedGroups = #namedGroups r,
    signatureSchemes = #signatureSchemes r, alpnProtocols = #alpnProtocols r, serverName = #serverName r,
    trustStore = #trustStore r, selectClientIdentity = #selectClientIdentity r, sessionCache = #sessionCache r,
    enableEarlyData = #enableEarlyData r, requestOcspStaple = #requestOcspStaple r, requestSct = true,
    ctLogs = logs, requireCtScts = requireScts, spkiPinsSha256 = #spkiPinsSha256 r,
    revocationMode = #revocationMode r, crls = #crls r, allowCommonNameFallback = #allowCommonNameFallback r,
    minRsaBits = #minRsaBits r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, verifyCertificate = #verifyCertificate r,
    insecureSkipVerify = #insecureSkipVerify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withClientSpkiPins pins c = updClient c (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r, namedGroups = #namedGroups r,
    signatureSchemes = #signatureSchemes r, alpnProtocols = #alpnProtocols r, serverName = #serverName r,
    trustStore = #trustStore r, selectClientIdentity = #selectClientIdentity r, sessionCache = #sessionCache r,
    enableEarlyData = #enableEarlyData r, requestOcspStaple = #requestOcspStaple r, requestSct = #requestSct r,
    ctLogs = #ctLogs r, requireCtScts = #requireCtScts r, spkiPinsSha256 = pins,
    revocationMode = #revocationMode r, crls = #crls r, allowCommonNameFallback = #allowCommonNameFallback r,
    minRsaBits = #minRsaBits r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, verifyCertificate = #verifyCertificate r,
    insecureSkipVerify = #insecureSkipVerify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withClientRevocation {mode, crls} c = updClient c (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r, namedGroups = #namedGroups r,
    signatureSchemes = #signatureSchemes r, alpnProtocols = #alpnProtocols r, serverName = #serverName r,
    trustStore = #trustStore r, selectClientIdentity = #selectClientIdentity r, sessionCache = #sessionCache r,
    enableEarlyData = #enableEarlyData r, requestOcspStaple = #requestOcspStaple r, requestSct = #requestSct r,
    ctLogs = #ctLogs r, requireCtScts = #requireCtScts r, spkiPinsSha256 = #spkiPinsSha256 r,
    revocationMode = mode, crls = crls, allowCommonNameFallback = #allowCommonNameFallback r,
    minRsaBits = #minRsaBits r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, verifyCertificate = #verifyCertificate r,
    insecureSkipVerify = #insecureSkipVerify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withClientRequireEms b c = updClient c (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r, namedGroups = #namedGroups r,
    signatureSchemes = #signatureSchemes r, alpnProtocols = #alpnProtocols r, serverName = #serverName r,
    trustStore = #trustStore r, selectClientIdentity = #selectClientIdentity r, sessionCache = #sessionCache r,
    enableEarlyData = #enableEarlyData r, requestOcspStaple = #requestOcspStaple r, requestSct = #requestSct r,
    ctLogs = #ctLogs r, requireCtScts = #requireCtScts r, spkiPinsSha256 = #spkiPinsSha256 r,
    revocationMode = #revocationMode r, crls = #crls r, allowCommonNameFallback = #allowCommonNameFallback r,
    minRsaBits = #minRsaBits r, requireExtendedMasterSecret = b,
    requireCloseNotify = #requireCloseNotify r, verifyCertificate = #verifyCertificate r,
    insecureSkipVerify = #insecureSkipVerify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withClientRequireCloseNotify b c = updClient c (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r, namedGroups = #namedGroups r,
    signatureSchemes = #signatureSchemes r, alpnProtocols = #alpnProtocols r, serverName = #serverName r,
    trustStore = #trustStore r, selectClientIdentity = #selectClientIdentity r, sessionCache = #sessionCache r,
    enableEarlyData = #enableEarlyData r, requestOcspStaple = #requestOcspStaple r, requestSct = #requestSct r,
    ctLogs = #ctLogs r, requireCtScts = #requireCtScts r, spkiPinsSha256 = #spkiPinsSha256 r,
    revocationMode = #revocationMode r, crls = #crls r, allowCommonNameFallback = #allowCommonNameFallback r,
    minRsaBits = #minRsaBits r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = b, verifyCertificate = #verifyCertificate r,
    insecureSkipVerify = #insecureSkipVerify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withClientVerifier fOpt c = updClient c (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r, namedGroups = #namedGroups r,
    signatureSchemes = #signatureSchemes r, alpnProtocols = #alpnProtocols r, serverName = #serverName r,
    trustStore = #trustStore r, selectClientIdentity = #selectClientIdentity r, sessionCache = #sessionCache r,
    enableEarlyData = #enableEarlyData r, requestOcspStaple = #requestOcspStaple r, requestSct = #requestSct r,
    ctLogs = #ctLogs r, requireCtScts = #requireCtScts r, spkiPinsSha256 = #spkiPinsSha256 r,
    revocationMode = #revocationMode r, crls = #crls r, allowCommonNameFallback = #allowCommonNameFallback r,
    minRsaBits = #minRsaBits r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, verifyCertificate = fOpt,
    insecureSkipVerify = #insecureSkipVerify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withClientInsecureSkipVerify b c = updClient c (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r, namedGroups = #namedGroups r,
    signatureSchemes = #signatureSchemes r, alpnProtocols = #alpnProtocols r, serverName = #serverName r,
    trustStore = #trustStore r, selectClientIdentity = #selectClientIdentity r, sessionCache = #sessionCache r,
    enableEarlyData = #enableEarlyData r, requestOcspStaple = #requestOcspStaple r, requestSct = #requestSct r,
    ctLogs = #ctLogs r, requireCtScts = #requireCtScts r, spkiPinsSha256 = #spkiPinsSha256 r,
    revocationMode = #revocationMode r, crls = #crls r, allowCommonNameFallback = #allowCommonNameFallback r,
    minRsaBits = #minRsaBits r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, verifyCertificate = #verifyCertificate r,
    insecureSkipVerify = b, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withClientRecordSizeLimit limOpt c = updClient c (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r, namedGroups = #namedGroups r,
    signatureSchemes = #signatureSchemes r, alpnProtocols = #alpnProtocols r, serverName = #serverName r,
    trustStore = #trustStore r, selectClientIdentity = #selectClientIdentity r, sessionCache = #sessionCache r,
    enableEarlyData = #enableEarlyData r, requestOcspStaple = #requestOcspStaple r, requestSct = #requestSct r,
    ctLogs = #ctLogs r, requireCtScts = #requireCtScts r, spkiPinsSha256 = #spkiPinsSha256 r,
    revocationMode = #revocationMode r, crls = #crls r, allowCommonNameFallback = #allowCommonNameFallback r,
    minRsaBits = #minRsaBits r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, verifyCertificate = #verifyCertificate r,
    insecureSkipVerify = #insecureSkipVerify r, recordSizeLimit = limOpt,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withClientMiddleboxCompat b c = updClient c (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r, namedGroups = #namedGroups r,
    signatureSchemes = #signatureSchemes r, alpnProtocols = #alpnProtocols r, serverName = #serverName r,
    trustStore = #trustStore r, selectClientIdentity = #selectClientIdentity r, sessionCache = #sessionCache r,
    enableEarlyData = #enableEarlyData r, requestOcspStaple = #requestOcspStaple r, requestSct = #requestSct r,
    ctLogs = #ctLogs r, requireCtScts = #requireCtScts r, spkiPinsSha256 = #spkiPinsSha256 r,
    revocationMode = #revocationMode r, crls = #crls r, allowCommonNameFallback = #allowCommonNameFallback r,
    minRsaBits = #minRsaBits r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, verifyCertificate = #verifyCertificate r,
    insecureSkipVerify = #insecureSkipVerify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = b, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withClientRng rng c = updClient c (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r, namedGroups = #namedGroups r,
    signatureSchemes = #signatureSchemes r, alpnProtocols = #alpnProtocols r, serverName = #serverName r,
    trustStore = #trustStore r, selectClientIdentity = #selectClientIdentity r, sessionCache = #sessionCache r,
    enableEarlyData = #enableEarlyData r, requestOcspStaple = #requestOcspStaple r, requestSct = #requestSct r,
    ctLogs = #ctLogs r, requireCtScts = #requireCtScts r, spkiPinsSha256 = #spkiPinsSha256 r,
    revocationMode = #revocationMode r, crls = #crls r, allowCommonNameFallback = #allowCommonNameFallback r,
    minRsaBits = #minRsaBits r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, verifyCertificate = #verifyCertificate r,
    insecureSkipVerify = #insecureSkipVerify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = rng, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withClientClock clk c = updClient c (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r, namedGroups = #namedGroups r,
    signatureSchemes = #signatureSchemes r, alpnProtocols = #alpnProtocols r, serverName = #serverName r,
    trustStore = #trustStore r, selectClientIdentity = #selectClientIdentity r, sessionCache = #sessionCache r,
    enableEarlyData = #enableEarlyData r, requestOcspStaple = #requestOcspStaple r, requestSct = #requestSct r,
    ctLogs = #ctLogs r, requireCtScts = #requireCtScts r, spkiPinsSha256 = #spkiPinsSha256 r,
    revocationMode = #revocationMode r, crls = #crls r, allowCommonNameFallback = #allowCommonNameFallback r,
    minRsaBits = #minRsaBits r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, verifyCertificate = #verifyCertificate r,
    insecureSkipVerify = #insecureSkipVerify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = clk, keyLog = #keyLog r, limits = #limits r
  })

  fun withClientKeyLog kl c = updClient c (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r, namedGroups = #namedGroups r,
    signatureSchemes = #signatureSchemes r, alpnProtocols = #alpnProtocols r, serverName = #serverName r,
    trustStore = #trustStore r, selectClientIdentity = #selectClientIdentity r, sessionCache = #sessionCache r,
    enableEarlyData = #enableEarlyData r, requestOcspStaple = #requestOcspStaple r, requestSct = #requestSct r,
    ctLogs = #ctLogs r, requireCtScts = #requireCtScts r, spkiPinsSha256 = #spkiPinsSha256 r,
    revocationMode = #revocationMode r, crls = #crls r, allowCommonNameFallback = #allowCommonNameFallback r,
    minRsaBits = #minRsaBits r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, verifyCertificate = #verifyCertificate r,
    insecureSkipVerify = #insecureSkipVerify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = kl, limits = #limits r
  })

  fun withClientLimits lim c = updClient c (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r, namedGroups = #namedGroups r,
    signatureSchemes = #signatureSchemes r, alpnProtocols = #alpnProtocols r, serverName = #serverName r,
    trustStore = #trustStore r, selectClientIdentity = #selectClientIdentity r, sessionCache = #sessionCache r,
    enableEarlyData = #enableEarlyData r, requestOcspStaple = #requestOcspStaple r, requestSct = #requestSct r,
    ctLogs = #ctLogs r, requireCtScts = #requireCtScts r, spkiPinsSha256 = #spkiPinsSha256 r,
    revocationMode = #revocationMode r, crls = #crls r, allowCommonNameFallback = #allowCommonNameFallback r,
    minRsaBits = #minRsaBits r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, verifyCertificate = #verifyCertificate r,
    insecureSkipVerify = #insecureSkipVerify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = lim
  })

  fun inspectClient c = c

  fun checkCommon (minV, maxV, suites, groups, schemes, recLimOpt, lim : limits) =
    let
      fun bad msg = TlsError.raiseError (TlsError.InvalidConfig msg, "TLS-CFG", msg)
      val () = if TlsTypes.versionOrder (minV, maxV) = GREATER then bad "minVersion exceeds maxVersion" else ()
      val () = if null suites then bad "cipherSuites must not be empty" else ()
      val () = if null groups then bad "namedGroups must not be empty" else ()
      val () = if null schemes then bad "signatureSchemes must not be empty" else ()
      val () =
        case recLimOpt of
          NONE => ()
        | SOME k => if k < 64 orelse k > 16384 then bad "recordSizeLimit must be in 64..16384" else ()
      val () =
        if #maxFragmentLen lim < 64 orelse #maxFragmentLen lim > 16384 then bad "maxFragmentLen must be in 64..16384"
        else if #maxHandshakeBytes lim < 1024 orelse #maxCertChainBytes lim < 1024 then bad "handshake/cert limits too small"
        else ()
    in () end

  fun validateClient (c : client_config) =
    checkCommon (#minVersion c, #maxVersion c, #cipherSuites c, #namedGroups c, #signatureSchemes c, #recordSizeLimit c, #limits c)

  (* ---- Server Builders ---- *)

  fun staticIdentity (id : Pki.tls_identity) : server_identity = {
    identity = id, ocspStaple = NONE, sctList = NONE
  }

  fun normalizeHost s =
    (case PkiHost.parseHostId s of
       PkiHost.DnsName d => d
     | _ => Ascii.toLower (Ascii.trim s))
    handle PkiConfig.PkiError _ => Ascii.toLower (Ascii.trim s)

  fun sniMap {default : server_identity option, hosts : (string * server_identity) list} (chi : client_hello_info) : server_identity option =
    case #serverName chi of
      NONE => default
    | SOME raw =>
        let
          val target = normalizeHost raw
          val exact = List.find (fn (pat, _) => normalizeHost pat = target) hosts
        in
          case exact of
            SOME (_, id) => SOME id
          | NONE =>
              (case List.find (fn (pat, _) => PkiHost.matchDnsPattern {pattern = pat, host = target}) hosts of
                 SOME (_, id) => SOME id
               | NONE => default)
        end

  fun serverDynamic {selectIdentity} : server_config = {
    minVersion = TlsTypes.Tls12,
    maxVersion = TlsTypes.Tls13,
    cipherSuites = TlsTypes.defaultSuites,
    namedGroups = TlsTypes.defaultGroups,
    signatureSchemes = TlsTypes.defaultSigSchemes,
    selectIdentity = selectIdentity,
    alpnProtocols = [],
    selectAlpn = NONE,
    requireAlpn = false,
    clientAuth = NoClientAuth,
    clientTrustStore = PkiTrustStore.empty,
    clientCaNames = NONE,
    verifyClientCertificate = NONE,
    ticketKeyRing = NONE,
    sessionTicketsPerConn = 2,
    sessionCache = NONE,
    maxEarlyDataBytes = 0,
    antiReplay = NONE,
    preferServerCipherOrder = true,
    requireExtendedMasterSecret = true,
    requireCloseNotify = false,
    recordSizeLimit = NONE,
    middleboxCompat = true,
    rng = CryptoRandom.OsRandom,
    clock = PkiConfig.nowInstant,
    keyLog = NONE,
    limits = defaultLimits
  }

  fun server {identity} =
    let val si = staticIdentity identity
    in serverDynamic {selectIdentity = fn _ => SOME si} end

  fun updServer (s : server_config) f : server_config = f s

  fun withServerIdentity si s = updServer s (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r,
    namedGroups = #namedGroups r, signatureSchemes = #signatureSchemes r,
    selectIdentity = fn _ => SOME si, alpnProtocols = #alpnProtocols r, selectAlpn = #selectAlpn r,
    requireAlpn = #requireAlpn r, clientAuth = #clientAuth r, clientTrustStore = #clientTrustStore r,
    clientCaNames = #clientCaNames r, verifyClientCertificate = #verifyClientCertificate r,
    ticketKeyRing = #ticketKeyRing r, sessionTicketsPerConn = #sessionTicketsPerConn r,
    sessionCache = #sessionCache r, maxEarlyDataBytes = #maxEarlyDataBytes r, antiReplay = #antiReplay r,
    preferServerCipherOrder = #preferServerCipherOrder r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withServerVersions (mn, mx) s = updServer s (fn r => {
    minVersion = mn, maxVersion = mx, cipherSuites = #cipherSuites r,
    namedGroups = #namedGroups r, signatureSchemes = #signatureSchemes r,
    selectIdentity = #selectIdentity r, alpnProtocols = #alpnProtocols r, selectAlpn = #selectAlpn r,
    requireAlpn = #requireAlpn r, clientAuth = #clientAuth r, clientTrustStore = #clientTrustStore r,
    clientCaNames = #clientCaNames r, verifyClientCertificate = #verifyClientCertificate r,
    ticketKeyRing = #ticketKeyRing r, sessionTicketsPerConn = #sessionTicketsPerConn r,
    sessionCache = #sessionCache r, maxEarlyDataBytes = #maxEarlyDataBytes r, antiReplay = #antiReplay r,
    preferServerCipherOrder = #preferServerCipherOrder r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withServerTls13Only s = withServerVersions (TlsTypes.Tls13, TlsTypes.Tls13) s

  fun withServerSuites xs s = updServer s (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = xs,
    namedGroups = #namedGroups r, signatureSchemes = #signatureSchemes r,
    selectIdentity = #selectIdentity r, alpnProtocols = #alpnProtocols r, selectAlpn = #selectAlpn r,
    requireAlpn = #requireAlpn r, clientAuth = #clientAuth r, clientTrustStore = #clientTrustStore r,
    clientCaNames = #clientCaNames r, verifyClientCertificate = #verifyClientCertificate r,
    ticketKeyRing = #ticketKeyRing r, sessionTicketsPerConn = #sessionTicketsPerConn r,
    sessionCache = #sessionCache r, maxEarlyDataBytes = #maxEarlyDataBytes r, antiReplay = #antiReplay r,
    preferServerCipherOrder = #preferServerCipherOrder r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withServerGroups xs s = updServer s (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r,
    namedGroups = xs, signatureSchemes = #signatureSchemes r,
    selectIdentity = #selectIdentity r, alpnProtocols = #alpnProtocols r, selectAlpn = #selectAlpn r,
    requireAlpn = #requireAlpn r, clientAuth = #clientAuth r, clientTrustStore = #clientTrustStore r,
    clientCaNames = #clientCaNames r, verifyClientCertificate = #verifyClientCertificate r,
    ticketKeyRing = #ticketKeyRing r, sessionTicketsPerConn = #sessionTicketsPerConn r,
    sessionCache = #sessionCache r, maxEarlyDataBytes = #maxEarlyDataBytes r, antiReplay = #antiReplay r,
    preferServerCipherOrder = #preferServerCipherOrder r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withServerSigSchemes xs s = updServer s (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r,
    namedGroups = #namedGroups r, signatureSchemes = xs,
    selectIdentity = #selectIdentity r, alpnProtocols = #alpnProtocols r, selectAlpn = #selectAlpn r,
    requireAlpn = #requireAlpn r, clientAuth = #clientAuth r, clientTrustStore = #clientTrustStore r,
    clientCaNames = #clientCaNames r, verifyClientCertificate = #verifyClientCertificate r,
    ticketKeyRing = #ticketKeyRing r, sessionTicketsPerConn = #sessionTicketsPerConn r,
    sessionCache = #sessionCache r, maxEarlyDataBytes = #maxEarlyDataBytes r, antiReplay = #antiReplay r,
    preferServerCipherOrder = #preferServerCipherOrder r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withServerAlpn ps s = updServer s (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r,
    namedGroups = #namedGroups r, signatureSchemes = #signatureSchemes r,
    selectIdentity = #selectIdentity r, alpnProtocols = ps, selectAlpn = #selectAlpn r,
    requireAlpn = #requireAlpn r, clientAuth = #clientAuth r, clientTrustStore = #clientTrustStore r,
    clientCaNames = #clientCaNames r, verifyClientCertificate = #verifyClientCertificate r,
    ticketKeyRing = #ticketKeyRing r, sessionTicketsPerConn = #sessionTicketsPerConn r,
    sessionCache = #sessionCache r, maxEarlyDataBytes = #maxEarlyDataBytes r, antiReplay = #antiReplay r,
    preferServerCipherOrder = #preferServerCipherOrder r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withServerAlpnSelector fOpt s = updServer s (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r,
    namedGroups = #namedGroups r, signatureSchemes = #signatureSchemes r,
    selectIdentity = #selectIdentity r, alpnProtocols = #alpnProtocols r, selectAlpn = fOpt,
    requireAlpn = #requireAlpn r, clientAuth = #clientAuth r, clientTrustStore = #clientTrustStore r,
    clientCaNames = #clientCaNames r, verifyClientCertificate = #verifyClientCertificate r,
    ticketKeyRing = #ticketKeyRing r, sessionTicketsPerConn = #sessionTicketsPerConn r,
    sessionCache = #sessionCache r, maxEarlyDataBytes = #maxEarlyDataBytes r, antiReplay = #antiReplay r,
    preferServerCipherOrder = #preferServerCipherOrder r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withServerRequireAlpn b s = updServer s (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r,
    namedGroups = #namedGroups r, signatureSchemes = #signatureSchemes r,
    selectIdentity = #selectIdentity r, alpnProtocols = #alpnProtocols r, selectAlpn = #selectAlpn r,
    requireAlpn = b, clientAuth = #clientAuth r, clientTrustStore = #clientTrustStore r,
    clientCaNames = #clientCaNames r, verifyClientCertificate = #verifyClientCertificate r,
    ticketKeyRing = #ticketKeyRing r, sessionTicketsPerConn = #sessionTicketsPerConn r,
    sessionCache = #sessionCache r, maxEarlyDataBytes = #maxEarlyDataBytes r, antiReplay = #antiReplay r,
    preferServerCipherOrder = #preferServerCipherOrder r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withServerClientAuth {mode, trustStore, caNames} s = updServer s (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r,
    namedGroups = #namedGroups r, signatureSchemes = #signatureSchemes r,
    selectIdentity = #selectIdentity r, alpnProtocols = #alpnProtocols r, selectAlpn = #selectAlpn r,
    requireAlpn = #requireAlpn r, clientAuth = mode, clientTrustStore = trustStore,
    clientCaNames = caNames, verifyClientCertificate = #verifyClientCertificate r,
    ticketKeyRing = #ticketKeyRing r, sessionTicketsPerConn = #sessionTicketsPerConn r,
    sessionCache = #sessionCache r, maxEarlyDataBytes = #maxEarlyDataBytes r, antiReplay = #antiReplay r,
    preferServerCipherOrder = #preferServerCipherOrder r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withServerClientVerifier fOpt s = updServer s (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r,
    namedGroups = #namedGroups r, signatureSchemes = #signatureSchemes r,
    selectIdentity = #selectIdentity r, alpnProtocols = #alpnProtocols r, selectAlpn = #selectAlpn r,
    requireAlpn = #requireAlpn r, clientAuth = #clientAuth r, clientTrustStore = #clientTrustStore r,
    clientCaNames = #clientCaNames r, verifyClientCertificate = fOpt,
    ticketKeyRing = #ticketKeyRing r, sessionTicketsPerConn = #sessionTicketsPerConn r,
    sessionCache = #sessionCache r, maxEarlyDataBytes = #maxEarlyDataBytes r, antiReplay = #antiReplay r,
    preferServerCipherOrder = #preferServerCipherOrder r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withServerTicketKeyRing ringOpt s = updServer s (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r,
    namedGroups = #namedGroups r, signatureSchemes = #signatureSchemes r,
    selectIdentity = #selectIdentity r, alpnProtocols = #alpnProtocols r, selectAlpn = #selectAlpn r,
    requireAlpn = #requireAlpn r, clientAuth = #clientAuth r, clientTrustStore = #clientTrustStore r,
    clientCaNames = #clientCaNames r, verifyClientCertificate = #verifyClientCertificate r,
    ticketKeyRing = ringOpt, sessionTicketsPerConn = #sessionTicketsPerConn r,
    sessionCache = #sessionCache r, maxEarlyDataBytes = #maxEarlyDataBytes r, antiReplay = #antiReplay r,
    preferServerCipherOrder = #preferServerCipherOrder r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withServerSessionTickets n s = updServer s (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r,
    namedGroups = #namedGroups r, signatureSchemes = #signatureSchemes r,
    selectIdentity = #selectIdentity r, alpnProtocols = #alpnProtocols r, selectAlpn = #selectAlpn r,
    requireAlpn = #requireAlpn r, clientAuth = #clientAuth r, clientTrustStore = #clientTrustStore r,
    clientCaNames = #clientCaNames r, verifyClientCertificate = #verifyClientCertificate r,
    ticketKeyRing = #ticketKeyRing r, sessionTicketsPerConn = Int.max (0, Int.min (8, n)),
    sessionCache = #sessionCache r, maxEarlyDataBytes = #maxEarlyDataBytes r, antiReplay = #antiReplay r,
    preferServerCipherOrder = #preferServerCipherOrder r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withServerSessionCache cacheOpt s = updServer s (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r,
    namedGroups = #namedGroups r, signatureSchemes = #signatureSchemes r,
    selectIdentity = #selectIdentity r, alpnProtocols = #alpnProtocols r, selectAlpn = #selectAlpn r,
    requireAlpn = #requireAlpn r, clientAuth = #clientAuth r, clientTrustStore = #clientTrustStore r,
    clientCaNames = #clientCaNames r, verifyClientCertificate = #verifyClientCertificate r,
    ticketKeyRing = #ticketKeyRing r, sessionTicketsPerConn = #sessionTicketsPerConn r,
    sessionCache = cacheOpt, maxEarlyDataBytes = #maxEarlyDataBytes r, antiReplay = #antiReplay r,
    preferServerCipherOrder = #preferServerCipherOrder r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withServerEarlyData {maxBytes, antiReplay} s = updServer s (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r,
    namedGroups = #namedGroups r, signatureSchemes = #signatureSchemes r,
    selectIdentity = #selectIdentity r, alpnProtocols = #alpnProtocols r, selectAlpn = #selectAlpn r,
    requireAlpn = #requireAlpn r, clientAuth = #clientAuth r, clientTrustStore = #clientTrustStore r,
    clientCaNames = #clientCaNames r, verifyClientCertificate = #verifyClientCertificate r,
    ticketKeyRing = #ticketKeyRing r, sessionTicketsPerConn = #sessionTicketsPerConn r,
    sessionCache = #sessionCache r, maxEarlyDataBytes = Int.max (0, maxBytes), antiReplay = antiReplay,
    preferServerCipherOrder = #preferServerCipherOrder r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withServerPreferCipherOrder b s = updServer s (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r,
    namedGroups = #namedGroups r, signatureSchemes = #signatureSchemes r,
    selectIdentity = #selectIdentity r, alpnProtocols = #alpnProtocols r, selectAlpn = #selectAlpn r,
    requireAlpn = #requireAlpn r, clientAuth = #clientAuth r, clientTrustStore = #clientTrustStore r,
    clientCaNames = #clientCaNames r, verifyClientCertificate = #verifyClientCertificate r,
    ticketKeyRing = #ticketKeyRing r, sessionTicketsPerConn = #sessionTicketsPerConn r,
    sessionCache = #sessionCache r, maxEarlyDataBytes = #maxEarlyDataBytes r, antiReplay = #antiReplay r,
    preferServerCipherOrder = b, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withServerRequireEms b s = updServer s (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r,
    namedGroups = #namedGroups r, signatureSchemes = #signatureSchemes r,
    selectIdentity = #selectIdentity r, alpnProtocols = #alpnProtocols r, selectAlpn = #selectAlpn r,
    requireAlpn = #requireAlpn r, clientAuth = #clientAuth r, clientTrustStore = #clientTrustStore r,
    clientCaNames = #clientCaNames r, verifyClientCertificate = #verifyClientCertificate r,
    ticketKeyRing = #ticketKeyRing r, sessionTicketsPerConn = #sessionTicketsPerConn r,
    sessionCache = #sessionCache r, maxEarlyDataBytes = #maxEarlyDataBytes r, antiReplay = #antiReplay r,
    preferServerCipherOrder = #preferServerCipherOrder r, requireExtendedMasterSecret = b,
    requireCloseNotify = #requireCloseNotify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withServerRequireCloseNotify b s = updServer s (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r,
    namedGroups = #namedGroups r, signatureSchemes = #signatureSchemes r,
    selectIdentity = #selectIdentity r, alpnProtocols = #alpnProtocols r, selectAlpn = #selectAlpn r,
    requireAlpn = #requireAlpn r, clientAuth = #clientAuth r, clientTrustStore = #clientTrustStore r,
    clientCaNames = #clientCaNames r, verifyClientCertificate = #verifyClientCertificate r,
    ticketKeyRing = #ticketKeyRing r, sessionTicketsPerConn = #sessionTicketsPerConn r,
    sessionCache = #sessionCache r, maxEarlyDataBytes = #maxEarlyDataBytes r, antiReplay = #antiReplay r,
    preferServerCipherOrder = #preferServerCipherOrder r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = b, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withServerRecordSizeLimit limOpt s = updServer s (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r,
    namedGroups = #namedGroups r, signatureSchemes = #signatureSchemes r,
    selectIdentity = #selectIdentity r, alpnProtocols = #alpnProtocols r, selectAlpn = #selectAlpn r,
    requireAlpn = #requireAlpn r, clientAuth = #clientAuth r, clientTrustStore = #clientTrustStore r,
    clientCaNames = #clientCaNames r, verifyClientCertificate = #verifyClientCertificate r,
    ticketKeyRing = #ticketKeyRing r, sessionTicketsPerConn = #sessionTicketsPerConn r,
    sessionCache = #sessionCache r, maxEarlyDataBytes = #maxEarlyDataBytes r, antiReplay = #antiReplay r,
    preferServerCipherOrder = #preferServerCipherOrder r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, recordSizeLimit = limOpt,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withServerMiddleboxCompat b s = updServer s (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r,
    namedGroups = #namedGroups r, signatureSchemes = #signatureSchemes r,
    selectIdentity = #selectIdentity r, alpnProtocols = #alpnProtocols r, selectAlpn = #selectAlpn r,
    requireAlpn = #requireAlpn r, clientAuth = #clientAuth r, clientTrustStore = #clientTrustStore r,
    clientCaNames = #clientCaNames r, verifyClientCertificate = #verifyClientCertificate r,
    ticketKeyRing = #ticketKeyRing r, sessionTicketsPerConn = #sessionTicketsPerConn r,
    sessionCache = #sessionCache r, maxEarlyDataBytes = #maxEarlyDataBytes r, antiReplay = #antiReplay r,
    preferServerCipherOrder = #preferServerCipherOrder r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = b, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withServerRng rng s = updServer s (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r,
    namedGroups = #namedGroups r, signatureSchemes = #signatureSchemes r,
    selectIdentity = #selectIdentity r, alpnProtocols = #alpnProtocols r, selectAlpn = #selectAlpn r,
    requireAlpn = #requireAlpn r, clientAuth = #clientAuth r, clientTrustStore = #clientTrustStore r,
    clientCaNames = #clientCaNames r, verifyClientCertificate = #verifyClientCertificate r,
    ticketKeyRing = #ticketKeyRing r, sessionTicketsPerConn = #sessionTicketsPerConn r,
    sessionCache = #sessionCache r, maxEarlyDataBytes = #maxEarlyDataBytes r, antiReplay = #antiReplay r,
    preferServerCipherOrder = #preferServerCipherOrder r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = rng, clock = #clock r, keyLog = #keyLog r, limits = #limits r
  })

  fun withServerClock clk s = updServer s (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r,
    namedGroups = #namedGroups r, signatureSchemes = #signatureSchemes r,
    selectIdentity = #selectIdentity r, alpnProtocols = #alpnProtocols r, selectAlpn = #selectAlpn r,
    requireAlpn = #requireAlpn r, clientAuth = #clientAuth r, clientTrustStore = #clientTrustStore r,
    clientCaNames = #clientCaNames r, verifyClientCertificate = #verifyClientCertificate r,
    ticketKeyRing = #ticketKeyRing r, sessionTicketsPerConn = #sessionTicketsPerConn r,
    sessionCache = #sessionCache r, maxEarlyDataBytes = #maxEarlyDataBytes r, antiReplay = #antiReplay r,
    preferServerCipherOrder = #preferServerCipherOrder r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = clk, keyLog = #keyLog r, limits = #limits r
  })

  fun withServerKeyLog kl s = updServer s (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r,
    namedGroups = #namedGroups r, signatureSchemes = #signatureSchemes r,
    selectIdentity = #selectIdentity r, alpnProtocols = #alpnProtocols r, selectAlpn = #selectAlpn r,
    requireAlpn = #requireAlpn r, clientAuth = #clientAuth r, clientTrustStore = #clientTrustStore r,
    clientCaNames = #clientCaNames r, verifyClientCertificate = #verifyClientCertificate r,
    ticketKeyRing = #ticketKeyRing r, sessionTicketsPerConn = #sessionTicketsPerConn r,
    sessionCache = #sessionCache r, maxEarlyDataBytes = #maxEarlyDataBytes r, antiReplay = #antiReplay r,
    preferServerCipherOrder = #preferServerCipherOrder r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = kl, limits = #limits r
  })

  fun withServerLimits lim s = updServer s (fn r => {
    minVersion = #minVersion r, maxVersion = #maxVersion r, cipherSuites = #cipherSuites r,
    namedGroups = #namedGroups r, signatureSchemes = #signatureSchemes r,
    selectIdentity = #selectIdentity r, alpnProtocols = #alpnProtocols r, selectAlpn = #selectAlpn r,
    requireAlpn = #requireAlpn r, clientAuth = #clientAuth r, clientTrustStore = #clientTrustStore r,
    clientCaNames = #clientCaNames r, verifyClientCertificate = #verifyClientCertificate r,
    ticketKeyRing = #ticketKeyRing r, sessionTicketsPerConn = #sessionTicketsPerConn r,
    sessionCache = #sessionCache r, maxEarlyDataBytes = #maxEarlyDataBytes r, antiReplay = #antiReplay r,
    preferServerCipherOrder = #preferServerCipherOrder r, requireExtendedMasterSecret = #requireExtendedMasterSecret r,
    requireCloseNotify = #requireCloseNotify r, recordSizeLimit = #recordSizeLimit r,
    middleboxCompat = #middleboxCompat r, rng = #rng r, clock = #clock r, keyLog = #keyLog r, limits = lim
  })

  fun inspectServer s = s

  fun validateServer (s : server_config) =
    checkCommon (#minVersion s, #maxVersion s, #cipherSuites s, #namedGroups s, #signatureSchemes s, #recordSizeLimit s, #limits s)

  fun keyLogToFile path =
    fn line =>
      let val os = TextIO.openAppend path
      in
        (TextIO.output (os, line ^ "\n"); TextIO.closeOut os)
        handle ex => (TextIO.closeOut os handle _ => (); raise ex)
      end
end
