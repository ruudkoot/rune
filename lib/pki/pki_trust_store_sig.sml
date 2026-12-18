(* Indexed X.509 trust anchor store supporting multi-PEM bundles, OpenSSL hashed
   CA directories (`<8-hex-hash>.0`), and cross-platform system CA discovery
   (`SSL_CERT_FILE`, `SSL_CERT_DIR`, `/etc/ssl/certs/ca-certificates.crt`).

   Area: Cryptography and digests *)
signature PKI_TRUST_STORE =
sig
  (* Persistent trust anchor store indexed by normalized Subject DN and SKID for O(1) lookup. *)
  type store

  (* Empty trust store containing no root anchors. *)
  val empty : store

  (* `count st` returns the number of trusted anchor certificates in `st`. *)
  val count : store -> int

  (* `roots st` returns all trusted anchor certificates in `st`. *)
  val roots : store -> X509.certificate list

  (* `addCert (st, cert)` inserts `cert` as a trust anchor into `st`. *)
  val addCert : store * X509.certificate -> store

  (* `fromCerts certs` constructs a `store` from `certs`. *)
  val fromCerts : X509.certificate list -> store

  (* `addPemBundle (st, pem)` parses all `"CERTIFICATE"` blocks from `pem` (under `WebPkiCompat`) and adds them to `st`. *)
  val addPemBundle : store * string -> store

  (* `addPemFile (st, path)` reads and adds all certificates from PEM file `path`. *)
  val addPemFile : store * string -> store

  (* `addDirectory (st, dir)` loads all `.pem`, `.crt`, and OpenSSL `<8-hex>.0` certificate files from `dir`. *)
  val addDirectory : store * string -> store

  (* `loadSystem ()` loads the host OS root CA trust store (`SSL_CERT_FILE`, `SSL_CERT_DIR`, and standard system CA bundle paths). *)
  val loadSystem : unit -> store

  (* `findIssuers (st, cert)` returns all candidate trust anchors whose Subject DN matches `#issuer cert` (prioritizing SKID/AKID matches). *)
  val findIssuers : store * X509.certificate -> X509.certificate list

  (* `contains (st, cert)` is `true` iff an anchor with the exact same SHA-256 fingerprint exists in `st`. *)
  val contains : store * X509.certificate -> bool
end
