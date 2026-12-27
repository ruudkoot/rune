# Non-Core Libraries Audit — Gemini Neon (XHigh)

Systematic correctness, security, API, and performance audit of all **211** non-core Rune libraries (excluding `lib/compiler`, `lib/language/*`, `lib/ffi/*`, `lib/basis`, `src/`, and `runtime/`).

- **Scope**: 211 libraries (~1.71M LOC), including the 14 compiler-closure libraries (`aarch64`, `binary`, `binfmt`, `checksum`, `collections`, `digest`, `io`, `json`, `link`, `native`, `pretty`, `source`, `unicode`, `x64`) and 3 host test-harness libraries (`random`, `test/unit`, `test/property`) with strict MLton/Poly/ML portability preserved.
- **Methodology**: Dependency-aware bottom-up topological waves (Waves 1–14), 8–12 parallel `Gemini Neon (XHigh)` subagents per wave on disjoint clusters, differential oracle verification (Python `numpy`/`scipy`/`sympy`/`cryptography`/`PIL`/`sqlite3`/`zlib`/`lxml`/`yaml`/`tomllib`/`networkx`, `openssl`), serialized `bin/rune-test` + `make docs`/`make check-docs` + `make boot` + `make check-hosts HOSTS='mlton polyml'`.

---

## Section 1: Out-of-Scope Issues (`lib/compiler`, `lib/language`, `lib/ffi`, `lib/basis`, `src/`, `runtime/`)

Issues found in out-of-scope core directories requiring more than a few lines to fix, recorded here for other agents to address.

*(None recorded yet.)*

---

## Section 2: Per-Library Audit Ledger (211 Libraries)

### Wave 1 — Depth 0 Foundations (12 libraries)
| Library | Tags | Status | Summary of Findings & Fixes |
|---|---|---|---|
| `lib/aarch64` | COMP14 | Done | Fixed far `Bcond(AL)` miscompiling to `B.NV`; far `Adr(x16)` PC clobber & `Adr(xzr)`/`load(xzr)` `SP` clobber; `Adrp` premature 4 KB resolution; `bitmask(W)` upper-32 acceptance & undefined `DecodeBitMasks` encodings; `away` ignoring non-`Plain` modifiers; `toString`/`fill`/relaxation overflow & exact bounds; `A64Buffer` empty `bytes`/mutable label aliasing; `O(n^2)` fixup insertion sort -> `O(n)` merge. |
| `lib/binary` | COMP14 | Done | Fixed 31/32-bit overflow in `BitReader` bounds & `Base64.decodeWith`; byte-chunked `BitReader`/`BitWriter` + `readSigned` fast path; fixed `O(N^2)` DoS in `Leb128`/`getVlqBE` via scan + divide-and-conquer + `log2` lengths; atomic `CapacityExceeded` reservation in `Leb128`/`pushVlqBE`; added bounded/canonical `Leb128` decoders (`decodeUnsignedBounded`/`decodeSignedBounded`/`unsignedLength`/`signedLength`); fixed PEM header CRLF/NUL injection, post-blank-line header smuggling, and RFC 7468 bare-CR. |
| `lib/checksum` | COMP14 | Done | Fixed 31/32-bit `Int` `Overflow` in `Adler32` (`nmax` 5552 -> 2652) & `chunkEnd` overflow; fixed `Crc16Ibm.updateByte` high-bits leakage; fixed `Crc32.combine` unbounded `IntInf` DoS via GF(2) period reduction mod `2^32-1` + precomputed matrices; slicing-by-4 for `Crc32*`/`Crc64Xz` (avoiding `Word64` boxing); zero-vector packed streaming & overflow guards in `Xxh32`/`Xxh64`; zero-copy streaming in `Murmur2`; 4x unrolling in `Crc8`/`Fnv1a*`. |
| `lib/collections` | COMP14 | Done | Fixed `BinarySearch.midpoint` `Overflow` on `(Int.minInt, 0)`; fixed `LruCacheFn.insertWeighted` cache-flush DoS on oversized entry; fixed `Glob` `O(n^2)` unclosed-`[` compile DoS + tail-recursive compiler; 31-bit overflow guards in `ArraySort`/`PriorityQueue`/`DynArray`/`InternTable`; fixed `InternTableFn.intern` exception-safety corruption; fixed `Hash.int` 63/64-bit `Word` determinism; tail-recursive `Queue.toList`; hole-sifting `PriorityQueue` & small-side/zipper fast paths in `OrdMap`/`OrdSet`. |
| `lib/digest` | COMP14 | Done | Fixed `ConstantTime.isZeroInt`/`isNonZeroInt` wraparound on arbitrary-precision `Int` (Poly/ML); hardened `ConstantTime.equal`/`equalBytes` against length-timing early exit & `select*` non-binary cond; added constant-time `HMAC.verify`/`BLAKE2.verify`; added RFC 8018 §5.2 `dkLen` limit in `Pbkdf2Fn`; fixed `Blake2` overflow guard; replaced `IntInf` counters with `Word64` carry pairs & hoisted scratch arrays / unboxed state across MD5/SHA-1/256/512/SHA-3/BLAKE2/HKDF. |
| `lib/entities` | | Done | Fixed unbounded scan + per-call allocation DoS in `EntitiesHtml.matchHtmlPrefix` (bounded 32-byte zero-alloc slice match); completed ISO 8879:1986 / ISO 9573-13:1991 & XHTML1 `//EN//XML` catalog resolution across all 19 ISO sets; lazily cached immutable `setEntries` vectors. |
| `lib/geom2d` | | Done | Replaced `O(n^2)` finite-super-triangle `delaunay` with exact `O(n log n)` sweep-hull + Lawson flips; fixed `clipPolygonHalfPlane` closing-edge double-processing bug; upgraded `segmentIntersections` Bentley-Ottmann sweep to exact rational `FloatPt\|CrossPt`; fixed `NaN` swallowing in `hypot`/`intersectBox`/`pointOnSeg`/`flattenCubicRec`/`clamp01`; fixed `offsetPolygon` 2-axis double-inversion & `polygonSignedArea` shifted cancellation; overflow/underflow-safe `normalize`/`arcToCenter`/`inverse`/`decompose`/`viewBoxMatrix`/`incircle`/spatial queries; `O(1+k)` epoch-stamped `queryHashBox` & `O(n log n)` parallel-axis `buildQNode`; iterative `simplifyDouglasPeucker`; scale-relative `vpscSolve`; earcut `cureLocalIntersections` fix. |
| `lib/net/addr` | | Done | Fixed unbounded `IntInf` decimal DoS on ports/zones/prefixes & unbounded `String.explode`/`fields` DoS in `IpAddr`/`MacAddr`; fixed `SockAddr.fromStringWith` invoking user `zone` callback on invalid/IPv4 inputs; fixed `IpAddr.hash` 100% bit-31 collision rate; fixed `HostPort.toString` emitting invalid `"[addr%]"` for `SOME ""`; linear-time `IpSet` `difference`/`intersection`/`union`; pre-sorted IANA registries, unrolled `clz`, and zero-alloc `IpTrie.longestMatch`. |
| `lib/random` | HARNESS | Done | Fixed Poly/ML arbitrary-precision `Int` wraparound in `Random.int`; fixed `fromString` uncaught `Overflow`, trailing garbage, and prefixes; hardened `fromEntropy` clock fallback against same-microsecond collisions & `OS.SysErr`; SWAR `bitCount`, power-of-two `below` fast path, and `invTwo53` multiply in `real`. |
| `lib/rational` | | Done | Replaced non-tail-recursive `simplestPos` (stack overflow + `O(depth)` GCDs) with tail-recursive zero-GCD continued-fraction convergent loop; replaced `O(n^2)` `fromString` with single-pass syntax validation + chunked pairwise merging; added `d = 1`/unit/exponent fast paths in `add`/`mul`/`pow`/rounding; fixed `RationalRepl.formatRational` violating `maxDigits` cap for `1..10`. |
| `lib/sdl` | | Done | Fixed Windows ABI `SDL_PixelFormat` bit-31 sign extension (`enumSigned`); fixed 6 foreign-pointer/buffer leaks (`getKeyboardState`, `getWindowSize`, `getMouseState`, `getClipboardText`, `decodeEvent`, `quit`/`unload`); fixed `unlockSurface` order & unmatched-unlock protection inside `withSurfacePixels`; validated `pushEvent` window kinds, 32-bit struct ranges, and session state; replaced list-based pixel copy with `Word8Array.copyVec` and cached SDL layout offsets/destructors. |
| `lib/unicode` | COMP14 | Done | Replaced unstable `UnicodeUtil.sortBy` with stable tail-recursive natural merge sort; fixed Zalgo `O(n^2)`/stack-overflow in `Normalize.reorder`/`compose` and early-exit `Chr` skip in `quickCheckList`; fixed `UnicodeSecurity.status ~1` returning `Allowed` security bypass; fixed `CaseFold` `Final_Sigma` `Cased`+`Case_Ignorable` overlap & `normalizeRanges` overflow; fixed UAX #9 P2/P3 unmatched `PDI`, `O(n^2)` `FSI`/`linkRuns` DoS, and `reorderByLevel` negative/sparse level bugs; fixed UAX #14 `O(n^2)` `prevNonSp`/`countRi` DoS and Unicode 18.0 rules (LB1/10/15a-d/20a/21a/25/28a/30a-b); fixed `Script.resolveScripts` unmatched bracket wipe & cap 63; fixed BCP 47 grandfathered casing; 2-pass `CharArray` `Utf8.implode` and removed double UTF-8 decoding in break iterators. |

### Wave 2 — Depth 1 Core, Security & Utilities (20 libraries)
| Library | Tags | Status | Summary of Findings & Fixes |
|---|---|---|---|
| `lib/bdd` | | Done | Fixed `reorderSift`/`swapLevels` mid-swap `NodeLimit` manager corruption & `decAllRef` dangling `varTable` entries; fixed `var` registration leak on `NodeLimit`; snapshotted `foldModels` subgraph against re-entrant `reorderSift`; added 4-way round-robin eviction to `iteCacheStore`. |
| `lib/binfmt` | COMP14 | Done | Hardened ELF/PE/Mach-O/AR/DWARF against untrusted-input OOM bombs (`SECBOMB`/`FATBOMB`/thunk aliasing), 31-bit integer overflows (`mulAddFits`/bounded `IntInf`), and truncated headers; fixed `applyRelocation` bounds/alignment/ADRP range & added `Ppc64Rel24`; added ELF `PN_XNUM`/`SHN_XINDEX`/BE `setBuildId`/extended section numbering; fixed corrupt long COFF section names in `encodeCoff` & `IMAGE_SCN_LNK_NRELOC_OVFL`; fixed Apple CodeDirectory v2.4 header (44B -> 88B) & `N_STAB`/`N_ABS`; fixed DWARF v5 zero-byte forms (`DW_FORM_implicit_const`) at `uEnd`, `lookupAddress` `endSequence`, BE `DW_CFA_advance_loc`, and `CfaRestore`; replaced `O(N^2)` string-table/reloc/AR scans with FNV-1a maps & binary search. |
| `lib/color` | | Done | Fixed catastrophic cancellation in `Color.toHsl` near `L=0`/`L=1`; fixed `+inf` clamping to lower bound & `~0.0` leak; added scale-invariant `mat3Invert` and missing CSS Color 4 `color()` RGB spaces (`a98-rgb`, `prophoto-rgb`, `rec2020`); fixed `ColorPalette.ramp` `NaN`-stop comparator bug & huge-span overflow and optimized `sample` to `O(k log k + n)`. |
| `lib/crypto` | | Done | **Critical**: fixed corrupt composite RFC 7919 FFDHE-3072/4096 moduli; fixed Ed25519/Ed448 small-order public-key & `R` signature forgery; fixed RSA `verify`/`encrypt` accepting `e=1`/even `n` and added Bellcore CRT fault check; fixed Blowfish post-whitening P-array swap (`bfEncryptWords`/`bfDecryptWords`) breaking OpenSSL/ODF interop; enforced 12-byte TLS 1.3 nonces in `CryptoAead`; fixed ChaCha20 32-bit counter wraparound; replaced variable-time secret EC scalar mults, `IntInf` Poly1305, AES-KWP unwrap, and PKCS#7 8-byte unpad with constant-time implementations; upgraded GHASH to 8-bit Shoup table, Shamir double-scalar EC verify, and hoisted `scrypt` scratch arrays. |
| `lib/encoding` | | Done | Added 11 missing WHATWG labels; populated missing C1 identity mappings (`0x80..0x9F`) in 9 Windows single-byte tables; fixed non-deterministic reverse-table tie-breaking; fixed GB18030 4-byte gap acceptance (149,580 bogus scalars), `U+E7C7` corruption, and swapped `U+20AC`; fixed Shift_JIS EUDC/NEC range & added 388 IBM extensions; fixed Big5 HKSCS leakage & EUC-JP JIS0212 re-decode; **Security**: blocked ISO-2022-JP `SO`/`SI`/`ESC` escape-injection XSS and implemented full WHATWG 7-state decoder / 3-state encoder; replaced `encodeStringWith` list-cons GC bomb with growable `Word8Array` & `O(1)` `STATE_REPLACE`. |
| `lib/exif` | | Done | Blocked 4096x overlapping-offset amplification bomb DoS via cumulative decoded-byte budget; blocked empty-IFD chain DoS (`maxTotalIfds = 1024`) & validated multi-hop sub-IFD `nextIfdOffset` cycles; hardened public `decodeField`/`encodeField` validation & 32-bit overflow checks; fixed `setDpi` precision for tiny values & `parseApp1` slice copy. |
| `lib/fd` | | Done | Fixed `propagate` dropping queued propagator on `BudgetExceeded`; fixed `reify` direct branches skipping `propagate`/`failStore`; fixed `element` self-aliasing & `O(n^2)` union; validated variable IDs before failed-store short-circuit and added `boolXor`/`Imp`/`Equiv` aliasing & `reifyLinear` GCD/hole checks; fixed `FdDomain.add` 31-bit overflow & `O(k)` `scale`; `O(1)` `filterHallIntervals` & `epoch` trail reuse in `branchVar`. |
| `lib/geom3d` | | Done | Fixed `orient3d`/`insphere` fast-filter unsoundness under subnormal underflow; replaced `svd3x3` normal equations with One-Sided Jacobi SVD & fixed `svd2x2` sign/cancellation; fixed `NaN` swallowing across vector/quat/box/clip helpers & per-axis `sameCoordApprox` vertex collapse on extreme polygons; hardened `invert4`/`projMatrix`/`lookAt`/`kabschAlign`/`rayBox3`/`rayTriangle3`/`closestPointTriangle3`; upgraded KD-tree build from `O(n log^2 n)` to `O(n log n)` introselect & hardened octree/periodic pairs. |
| `lib/idna` | | Done | Fixed CVE-2024-3651 class `O(n^2)` Punycode CPU DoS via AVL order-statistic tree & Fenwick tree (`O(n log n)`); made UTS #46 V4 (`AcePrefixDisallowed`) unconditional; closed `domainToAscii {beStrict = false}` `maxInputBytes` bypass; enforced 63-octet cap on `NonLdhAscii`; fixed 4 `IdnaSecurity` anti-spoofing bugs (`InputTooLong` leak, CONTEXTO dot-spoofing `·`/`・`, Bidi omission, hardcoded ASCII assessment). |
| `lib/io` | COMP14 | Done | Fixed silent data-corruption splice on premature EOF in `ByteSource.concatSources`; enforced `IO.ClosedStream` uniformly & closed FDs on `getReader`/`getWriter` failure; fixed `ByteSink.toFile` `patchAt` bounds & cursor restoration; hardened `FileIo.withAtomicFile` with `O_EXCL` + PID + buffered sink; fixed `FileIo.removeTree` trailing-slash symlink dereference & directory-FD exhaustion; rewrote `PullBuf` to sliding contiguous `Word8Array` (`O(1)` `peekByte`, 31-bit overflow-safe, persistent `StreamLimitExceeded`). |
| `lib/math/algebra` | | Done | Fixed critical `FiniteField.sqrtOpt` hang on even extensions (`F_{p^2k}` searched only `F_p^*`); fixed `polyQuotientRing` always naming itself `"K[x]/(0)"`; normalized unreduced inputs in `MathPrimeFieldFn`; fixed `sqrtnInt` OOM on huge `n`, `shift` `Int.minInt` overflow, and broken `isPower`/`nextPrime` returning odd composites; fixed `AbelianGroup` unnormalized `cyc`, `charKer` swell, and `hnfModId` `O(m^2)`; reused factorizations in `FiniteField.dlog`, fixed `pollardRho` wasted evaluations, direct `Zn.mul`, and product-tree `Perm.factInf`. |
| `lib/net` | | Done | Fixed poller FD double-close in `Tcp.connectHost'`/`newPoller` & FD leaks on `onClose`/errors; enforced expired-deadline checks & RFC 8305 Happy Eyeballs immediate retry; chunked >64 UDP batches & >1024 gather slices; fixed `NetLoop` timer starvation, `stop` bypass, `watch` FD-reuse leak, `acceptOn` timer leak, and `write` spin; eliminated `NetStream` `Reader.exactly`/`peek` OOM bombs, preserved unsent bytes on `Writer.flush` failure, and added KMP delimiter search; hardened `Deadline`/`SockOpt`/`Buffer`/`Codec`/`Resolver`/`Compat`/`Icmp`. |
| `lib/ogg` | | Done | Fixed RFC 3533 multi-packet `granulePos` (`~1` for earlier packets) & orphaned/gapped `continued` pages; added `syncPages`/`syncPackets` capture-pattern resync; fixed `O(P^2)` multi-serial lookup DoS (hash table), `O(S^2)` `encodePackets` chunking, and double-copy `encodePage`; enforced RFC 9639 Vorbis Comment field-name & UTF-8 validation. |
| `lib/pretty` | COMP14 | Done | Eliminated `O(n^2)` lookahead DoS in `fits` via cached `(flat_req, broken_req)` summaries (`O(1)` `groupFits`, strictly `O(N)` iterative/tail-recursive layout); fixed negative indentation corrupting `Newline`/`col`/`align`/`group` and 31-bit integer overflows. |
| `lib/regex` | | Done | Fixed bounded repetition CPU bombs & quantifier overflow; enforced parser nesting depth (256), balanced binary `Alt` trees, and iterative Thompson/Pike/backtracking VMs; fixed exponential ReDoS memoization bypass after `IJmp`; shared `maxSteps` budget across `findAll`; fixed spurious `FORX0002` in `compile`; rejected duplicate named capture groups; epoch-stamped `seen` array & zero-alloc Pike scanning. |
| `lib/simplex` | | Done | Fixed `FloatSimplex` pivoting on `|aij| >= 1e9` silently dropping variables (replaced `scaleRow (1/d)` with direct `divRow`/`divLin`); made `pivot`/`updateNonBasic` atomic against non-finite overflow; added relative tolerance to `FloatSimplex.F.compare`; fixed `projectWithBudget` budget/opposite-pair/`extraEqs2`/31-bit overflow bugs; `O(n log n)` `normalizeTerms` & support-grouped `simplifyIneqs`. |
| `lib/source` | COMP14 | Done | Fixed off-by-one UTF-8 column on mid-scalar byte offsets & 31-bit midpoint overflow in `LineTable`; escaped C1 controls (`U+0080..U+009F`) with zero-alloc fast path in `escapeFileName`; fixed Unicode display-width caret alignment & huge-column OOM guard in `formatDiagnosticWithSource`; fixed 31-bit overflows in `formatHexDump`. |
| `lib/suffix` | | Done | Reused per-level bucket arrays & exact-size LMS arrays in SA-IS; added `O(n)` constant-vector fast path in `buildInt`, direct `buildString`/`kasaiString`, and `p=1` `bwt` fast path; completed `Raises:` doc comments in `SUFFIX_ARRAY`. |
| `lib/test/property` | HARNESS | Done | Fixed real shrinker order mismatch wasting ~1074 steps on negative non-integers; fixed `Gen.largeRange`/`intInfRange` hang on huge-offset ranges, `Gen.listOf` OOM bypassing `spend`, and 31-bit overflows across `Gen`/`Arb`/`Check`; upgraded `PropertySource.readIn`/`nodes` from `O(N^2)` to `O(N)` hash tables, cached `pass s` in `Check.sweep`, and fixed `Check.joins` quadratic closures (preserving frozen fingerprints). |
| `lib/x64` | COMP14 | Done | Split `emitRM` into `emitGPRM`/`emitXmmRM` (rejecting cross-bank GP/XMM & invalid `MovD(X,X)`); validated register numbers (`0..15`), operand sizes, and immediate/disp/shift ranges atomically; fixed ELF GOT relaxation kinds (`GOTPCRELX` vs `GOTPCREL`) & modifier checks; fixed AT&T `toString` `$`/quoting/negative formatting; fixed stale `cum[i]` during jump relaxation, 31-bit literal `1073741824`, missing `fitsS32`, mutable `labelOffset` aliasing, `Short` `isBranch`, and tail-recursive `merge`. |

### Wave 3 — Final Compiler-Closure, Harness & Depth 1–2 Formats (21 libraries)
| Library | Tags | Status | Summary of Findings & Fixes |
|---|---|---|---|
| `lib/calendar` | | Pending | |
| `lib/compress` | | Pending | |
| `lib/css` | | Pending | |
| `lib/csv` | | Pending | |
| `lib/dot` | | Pending | |
| `lib/graph` | | Pending | |
| `lib/icc` | | Pending | |
| `lib/json` | COMP14 | Pending | |
| `lib/link` | COMP14 | Pending | |
| `lib/markdown` | | Pending | |
| `lib/math/float` | | Pending | |
| `lib/native` | COMP14 | Pending | |
| `lib/opentype` | | Pending | |
| `lib/pretty/repl` | | Pending | |
| `lib/protobuf` | | Pending | |
| `lib/riff` | | Pending | |
| `lib/sexpr` | | Pending | |
| `lib/terminal` | | Pending | |
| `lib/test/property/basis` | | Pending | |
| `lib/test/unit` | HARNESS | Pending | |
| `lib/uri` | | Pending | |

### Wave 4 — Remaining Depth 2 & Depth 3 Formats/Tooling (21 libraries)
| Library | Tags | Status | Summary of Findings & Fixes |
|---|---|---|---|
| `lib/archive` | | Pending | |
| `lib/asn1` | | Pending | |
| `lib/audio` | | Pending | |
| `lib/binfmt/obj` | | Pending | |
| `lib/dot/graph` | | Pending | |
| `lib/graph/exact` | | Pending | |
| `lib/image` | | Pending | |
| `lib/ini` | | Pending | |
| `lib/json/path` | | Pending | |
| `lib/jsonrpc` | | Pending | |
| `lib/math/data` | | Pending | |
| `lib/mesh` | | Pending | |
| `lib/net/sim` | | Pending | |
| `lib/nlp` | | Pending | |
| `lib/stats/core` | | Pending | |
| `lib/test/runner` | | Pending | |
| `lib/toml` | | Pending | |
| `lib/units` | | Pending | |
| `lib/xml` | | Pending | |
| `lib/yaml` | | Pending | |
| `lib/zmtp` | | Pending | |

### Wave 5 — Giant Depth 3 Engines & Jupyter (7 libraries)
| Library | Tags | Status | Summary of Findings & Fixes |
|---|---|---|---|
| `lib/gis` | | Pending | |
| `lib/jupyter` | | Pending | |
| `lib/logic` | | Pending | |
| `lib/math/realinf` | | Pending | |
| `lib/mesh/csg` | | Pending | |
| `lib/sqlite` | | Pending | |
| `lib/tensor` | | Pending | |

### Wave 6 — Depth 4 Archives, Media, Formats & Protocols (31 libraries)
| Library | Tags | Status | Summary of Findings & Fixes |
|---|---|---|---|
| `lib/7z` | | Pending | |
| `lib/arj` | | Pending | |
| `lib/asn1/jer` | | Pending | |
| `lib/asn1/xer` | | Pending | |
| `lib/dap` | | Pending | |
| `lib/flac` | | Pending | |
| `lib/font` | | Pending | |
| `lib/formula` | | Pending | |
| `lib/gis/geoip` | | Pending | |
| `lib/gis/network` | | Pending | |
| `lib/gis/sqlite` | | Pending | |
| `lib/graphio` | | Pending | |
| `lib/html` | | Pending | |
| `lib/jpeg` | | Pending | |
| `lib/lha` | | Pending | |
| `lib/lsp` | | Pending | |
| `lib/markdown/frontmatter` | | Pending | |
| `lib/midi` | | Pending | |
| `lib/pki` | | Pending | |
| `lib/png` | | Pending | |
| `lib/sgml` | | Pending | |
| `lib/tar` | | Pending | |
| `lib/tensor/audio` | | Pending | |
| `lib/tensor/image` | | Pending | |
| `lib/tensor/realinf` | | Pending | |
| `lib/units/realinf` | | Pending | |
| `lib/wav` | | Pending | |
| `lib/xdm` | | Pending | |
| `lib/xinclude` | | Pending | |
| `lib/xlink` | | Pending | |
| `lib/zip` | | Pending | |

### Wave 7 — Depth 4 Heavy Scientific, Numerical, Data & NLP (10 libraries)
| Library | Tags | Status | Summary of Findings & Fixes |
|---|---|---|---|
| `lib/astro` | | Pending | |
| `lib/autograd` | | Pending | |
| `lib/bio` | | Pending | |
| `lib/fft` | | Pending | |
| `lib/finance` | | Pending | |
| `lib/math/nt` | | Pending | |
| `lib/nlp/morph` | | Pending | |
| `lib/nlp/tokenizers` | | Pending | |
| `lib/relation` | | Pending | |
| `lib/sparse` | | Pending | |

### Wave 8 — Depth 5 I/O, Graphics, TLS, XML/SVG & Poly (20 libraries)
| Library | Tags | Status | Summary of Findings & Fixes |
|---|---|---|---|
| `lib/astro/ephem` | | Pending | |
| `lib/astro/io` | | Pending | |
| `lib/bio/io` | | Pending | |
| `lib/draw` | | Pending | |
| `lib/fft/autograd` | | Pending | |
| `lib/gis/io` | | Pending | |
| `lib/graph/sparse` | | Pending | |
| `lib/math/poly` | | Pending | |
| `lib/mesh/geom` | | Pending | |
| `lib/midi/net` | | Pending | |
| `lib/nlp/speech` | | Pending | |
| `lib/svg` | | Pending | |
| `lib/tensor/io` | | Pending | |
| `lib/tensor/relation` | | Pending | |
| `lib/tiff` | | Pending | |
| `lib/tls` | | Pending | |
| `lib/units/relation` | | Pending | |
| `lib/units/tensor` | | Pending | |
| `lib/xmldsig` | | Pending | |
| `lib/xpath` | | Pending | |

### Wave 9 — Giant Depth 5 Analytics Engines (3 libraries)
| Library | Tags | Status | Summary of Findings & Fixes |
|---|---|---|---|
| `lib/cube` | | Pending | |
| `lib/ml` | | Pending | |
| `lib/stats` | | Pending | |

### Wave 10 — Depth 6 Neural Nets, PDF, QUIC, Raster, XSD (22 libraries)
| Library | Tags | Status | Summary of Findings & Fixes |
|---|---|---|---|
| `lib/astro/healpix` | | Pending | |
| `lib/astro/relation` | | Pending | |
| `lib/bio/graph` | | Pending | |
| `lib/bio/relation` | | Pending | |
| `lib/gis/network/io` | | Pending | |
| `lib/gis/raster` | | Pending | |
| `lib/math/linalg` | | Pending | |
| `lib/math/padic` | | Pending | |
| `lib/mesh/io` | | Pending | |
| `lib/ml/io` | | Pending | |
| `lib/ml/relation` | | Pending | |
| `lib/nlp/relation` | | Pending | |
| `lib/nn` | | Pending | |
| `lib/opc` | | Pending | |
| `lib/pdf` | | Pending | |
| `lib/quic` | | Pending | |
| `lib/sparse/io` | | Pending | |
| `lib/stats/io` | | Pending | |
| `lib/stats/relation` | | Pending | |
| `lib/svg/draw` | | Pending | |
| `lib/viz` | | Pending | |
| `lib/xsd` | | Pending | |

### Wave 11 — Depth 7 Chem, Graphviz, HTTP, Number Fields, XML Stack (15 libraries)
| Library | Tags | Status | Summary of Findings & Fixes |
|---|---|---|---|
| `lib/chem` | | Pending | |
| `lib/gis/viz` | | Pending | |
| `lib/graphviz` | | Pending | |
| `lib/http` | | Pending | |
| `lib/math/nf` | | Pending | |
| `lib/mesh/draw` | | Pending | |
| `lib/nlp/draw` | | Pending | |
| `lib/nn/llm` | | Pending | |
| `lib/nn/onnx` | | Pending | |
| `lib/pdf/draw` | | Pending | |
| `lib/plot` | | Pending | |
| `lib/rdf` | | Pending | |
| `lib/relaxng` | | Pending | |
| `lib/xquery` | | Pending | |
| `lib/xslt` | | Pending | |

### Wave 12 — Depth 8 Curves, CSA, Chem I/O, Plots, Whisper, XProc (20 libraries)
| Library | Tags | Status | Summary of Findings & Fixes |
|---|---|---|---|
| `lib/astro/plot` | | Pending | |
| `lib/bio/plot` | | Pending | |
| `lib/calendar/plot` | | Pending | |
| `lib/chem/io` | | Pending | |
| `lib/dot/viz` | | Pending | |
| `lib/fft/plot` | | Pending | |
| `lib/graphio/viz` | | Pending | |
| `lib/math/csa` | | Pending | |
| `lib/math/curve` | | Pending | |
| `lib/mathml` | | Pending | |
| `lib/ml/plot` | | Pending | |
| `lib/nn/whisper` | | Pending | |
| `lib/odf/package` | | Pending | |
| `lib/pdf/xmp` | | Pending | |
| `lib/rdf/http` | | Pending | |
| `lib/rdf/sqlite` | | Pending | |
| `lib/sparse/plot` | | Pending | |
| `lib/stats/plot` | | Pending | |
| `lib/units/plot` | | Pending | |
| `lib/xproc` | | Pending | |

### Wave 13 — Depth 9 Modular Forms, MathML, ODF, OOXML, Chem Draw (6 libraries)
| Library | Tags | Status | Summary of Findings & Fixes |
|---|---|---|---|
| `lib/chem/draw` | | Pending | |
| `lib/math/modform` | | Pending | |
| `lib/mathml/draw` | | Pending | |
| `lib/mathml/eval` | | Pending | |
| `lib/odf` | | Pending | |
| `lib/ooxml` | | Pending | |

### Wave 14 — Depths 10–12 L-Functions & PARI Compatibility (3 libraries, sequential)
| Library | Tags | Status | Summary of Findings & Fixes |
|---|---|---|---|
| `lib/math/lfun` | | Pending | |
| `lib/compat/pari` | | Pending | |
| `lib/compat/pari/plot` | | Pending | |
