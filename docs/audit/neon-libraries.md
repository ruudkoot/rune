# Non-Core Libraries Audit — Gemini Neon (XHigh)

Systematic correctness, security, API, and performance audit of all **211** non-core Rune libraries (excluding `lib/compiler`, `lib/language/*`, `lib/ffi/*`, `lib/basis`, `src/`, and `runtime/`).

- **Scope**: 211 libraries (~1.71M LOC), including the 14 compiler-closure libraries (`aarch64`, `binary`, `binfmt`, `checksum`, `collections`, `digest`, `io`, `json`, `link`, `native`, `pretty`, `source`, `unicode`, `x64`) and 3 host test-harness libraries (`random`, `test/unit`, `test/property`) with strict MLton/Poly/ML portability preserved.
- **Methodology**: Dependency-aware bottom-up topological waves (Waves 1–14), 8–12 parallel `Gemini Neon (XHigh)` subagents per wave on disjoint clusters, differential oracle verification (Python `numpy`/`scipy`/`sympy`/`cryptography`/`PIL`/`sqlite3`/`zlib`/`lxml`/`yaml`/`tomllib`/`networkx`, `openssl`), serialized `bin/rune-test` + `runedoc` lint/check + `make boot` (Waves 1–3; local MLton/Poly/ML host suites skipped per user directive, left to nightly CI).

---

## Section 1: Out-of-Scope Issues (`lib/compiler`, `lib/language`, `lib/ffi`, `lib/basis`, `src/`, `runtime/`)

Issues found in out-of-scope core directories requiring more than a few lines to fix, recorded here for other agents to address.

1. **`runtime/register/jit/aot.c:327-340` (`nat_load`) — Untrusted 32-bit length/count pointer-wrap UB & overflow on `.nat` files**
   - **Found during**: Wave 3 (`lib/native` audit).
   - **Diagnosis**: During helper and function table pre-scanning of `.nat` files, untrusted 32-bit lengths/counts read via `rd32` (`rd32(p + 4)` helper name length, `16 * nlands`, `12 * rd32(p)` sparse set entries, `4 * nlands + 8 * nsyncs`) are added directly to pointer `p` before bounds-checking against `end` (`p + ... > end` or `p > end`). Forming an out-of-bounds pointer (`p + huge_u32`) is C undefined behavior (and can wrap pointers on 32-bit or overflow `size_t` multiplication `16 * nlands` / `12 * rd32(p)`), and when `words == 0` with huge `nlands`, `p` can advance past `end` before the next loop guard.
   - **Minimal reproducer**: A crafted 52-byte `.nat` file with valid `"RNAT"` header (`version = 3, nhelp = 1`) and helper entry `(off = 0, name_len = 0xFFFFFFFF)` causes `p += 8 + rd32(p + 4)` to wrap `p` back into valid memory; similarly a function entry with `nlands = 0x20000000` overflows `16 * nlands` on 32-bit or forms an out-of-bounds pointer past `end`.
   - **Suggested fix**: Check remaining bytes (`(size_t)(end - p)`) using subtraction/division before advancing `p`, and enforce the same `frame <= 1048576` / cumulative frame-set caps now enforced in `lib/native/native_image.sml`.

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
| `lib/calendar` | | Done | Capped leap-second list/token sizes & `O(log n)` `elapsedSiNanos`; rewrote POSIX DST overlapping/selective-overlap evaluator & 2-stage transition search + RFC 8536 `isstd`/`isut` validation; fixed `CalAstro.modPos` `~1e-20 -> 360.0` underflow; fixed boundary round-trips across IndianCivil/Hijri/Persian/Fiscal & added `O(1)` closed-form `stepBucket` across 13 calendars (incl. Metonic Hebrew) + `O(1)` weekly `BusinessCalendar`; enforced RFC 5545 `COUNT`/`UNTIL` mutual exclusion & `O(1)` RRULE fast-forward; bounded backtracking in `CalendarFormat` & RFC 9110 `0000..9999` `toHttpDate` bounds; fixed DST fall-back fold tick loss in `CalendarSeries`. |
| `lib/compress` | | Done | **Part A**: Fixed critical Brotli 12-byte 16.8 MiB `maxOutput` bypass & single-symbol encoder corruption + removed 16 MiB ring pre-alloc; eliminated Zstd 128 MiB & LZ4 4 MiB header pre-alloc bombs (`lazy_win`/lazy `ByteBuf`); replaced `O(N^2)` buffer-all streaming Bzip2 & Zstd with true `O(N)` incremental decoders + 9-bit Bzip2 Huffman fast table; fixed DEFLATE `HDIST > 30`, incomplete 1-sym tree, Store-mode window reset, and `IntInf`-free hot loops; sealed `Zlib :> ZLIB` & added streaming error latching across Zlib/Gzip/Bzip2/LZ4/Zstd/Brotli/PackBits/LZW; fixed CCITT `maxOutput = 0` & PNG `Word64` SAD overflow. **Part B**: Replaced `O(N^2)` LZMA1 streaming with `O(N)` incremental decoder + lazy dict allocation; fixed `uncompOpt = SOME 0` header skip & `decodeProps5` clamping; enforced LZMA2 `lc + lp <= 4` & `0x01` dict-reset `needProps`; enforced XZ upfront/mid-block sizes; fixed BCJ2 last-byte `E8`/`E9`/`Jcc` conformance; fixed PPMd7 pre-alloc OOM bomb, truncated zero-padding bypass, range-coder loops, `glueFreeBlocks` `0xFFFF` stamp, and constant-memory streaming deflater; fixed silent stale-ring corruption in LZH `-lh1-`/`-lzs-`/`-lz5-`, `-lk7-` `Subscript` crash, `makeHuffTable` overflow, `-pm2-` rebuild timing, and replaced `O(N*W)` scans with hash chains. |
| `lib/css` | | Done | Fixed exponential `var()` fallback bomb DoS (`maxVarSteps` + abort unwinding); replaced `O(2^d)` selector backtracking with polynomial DP; implemented CSS Cascade Level 5 `@layer` ordering, `revert` chaining, and invalid shorthand `var()` `unset` reset; fixed Media Queries Level 4 Kleene `TUnknown` logic; added `CssSelect.CaseDefault` to preserve explicit `[attr="v" s]` & fixed `:nth-child` `Int.minInt` overflow; iterative `CssSyntax` with excess-depth stack & `div *` fix; fixed `CssDoc.setDeclaration` missing `";"` corruption & `--*` case preservation; cached parsed custom properties & pre-sorted selectors. |
| `lib/csv` | | Done | Fixed `inferSchema` ragged-row nullability (`hasHeader = true`) & trailing-dot/overflowing float classification; preserved custom whitespace quote chars under `trimWhitespace = true`; fixed `CsvStream` 0-based error span, chunk over-reading past `maxInputBytes`, and fatal error latching. |
| `lib/dot` | | Done | Fixed `<!-- ... -->` XML comment bracket misbalancing in HTML labels; eliminated `O(n^2)` `+`-string concat & `subgraphDepth`; fixed `formatQuotedBody` backslash-before-quote round-trip & compass-colliding port quoting (`a:n`); rewrote `DotPrint`/`DotDoc` traversals/rewrites iteratively; fixed `DotHtml`/`DotAttr`/`DotXdot` strict overflow-safe numeric parsing, pre-alloc OOM DoS, weighted color lists, negative hyperlink coords, `O(n+m)` `mergeRaw`, and subgraph/undirected/comma/comment edits in `DotDoc`. |
| `lib/graph` | | Done | **Part A**: Fixed critical SPQR Gutwenger-Mutzel Algorithm 6 multi-R-node defects (0/4,000 failures); fixed Gomory-Hu tree Gusfield updates (385/500 -> 0/500 failures vs NetworkX); fixed Edmonds Blossom `contractSide` breaking all `>= 5`-blossoms (0/3,000 failures); fixed `lexBfs` `Subscript` crash on dense graphs; upgraded `bellmanFord`/`spfa` to Knuth `TwoSum` double-double relaxation + `scanParentCycle`; fixed `networkSimplex` strong-feasibility & tiny-capacity `eps` across all flow/MCF/LAPJV routines; fixed `fromCsr` consistency, `window`/`temporalShortestPath` simultaneity/gaps, `rgg` torus duplicates, `hyperbolic` overflow, and `drawGeoSkip` underflow. **Part B**: Fixed Boyer-Myrvold `walkup` `O(V^2)` unidirectional bug -> true `O(V)` bidirectional ping-pong; fixed `betweennessKadabra` `(n-2)/n` bias & `Real.ceil` overflow; fixed weighted Brandes small-weight DAG corruption; blocked `modularityAux` huge-label OOM bomb; fixed small-weight scale invariance in Louvain/Leiden/LPA, `assortativity` cancellation, `SimRank` asymmetry, `GraphEmbed.fromDarts` pinched vertices, `GraphIso.wl1Hash` non-invariance, and `GraphHierarchy.coarseningLevels` stack safety. |
| `lib/icc` | | Done | Fixed `Real.posInf` clamping to black (`0.0`) instead of `1.0`; fixed `IccCurve.invert` `Subscript` crash on non-monotonic tables & compile-once monotonicity; enforced 16-channel ICC max stopping $2^{255}$ CLUT DoS & skipped `grid=1` `b1` branches; hardened `mAB`/`mBA` header overlap & `offClut=0` checks; added `O(log n)` `StringMap` `tagMap`. |
| `lib/json` | COMP14 | Done | Fixed unbounded bignum DoS in `decimalToBinary64` via exact 768-digit + sticky truncation; rejected leading-zero numbers, fixed non-transitive `compareNumber`, preserved `-0.0` sign bit, and fixed 31-bit stream offset overflow; fixed NDJSON `"true1"` split & JSON5 `\u`-keyword/`maxStringBytes` bugs; replaced `O(N^2)` object key DoS across `Json`/`JsonBuild`/`JsonCst`/`JsonPatch` with pure AVL `StrMap`; fixed negative `indent` infinite loop/`Size` crash & `JsonStream` writer/reader bugs; fixed `JsonDoc`/`JsonCursor` `setInlineComment` commenting out siblings/`}` + lossless CST comment preservation. |
| `lib/link` | COMP14 | Done | Fixed PE linker 16-byte-aligned `.ctors`/`.dtors` NULL-terminator bug skipping all constructors/destructors, `REL32` signed range checks, chained associative COMDAT dropping, `SECTION`/`SECREL` at section end, and 31-bit `.pdata` sort; fixed ELF `hash` 31-bit `Word` portability, `.note.gnu.property` `"GNU\0"` & 8B alignment, over-page `PT_LOAD` alignment, TLS `.tdata`/`.tbss` alignment, `.eh_frame_hdr` overflow, `appDebugRelas` `Subscript` crash, and `StringTable` `O(1)` section lookups. |
| `lib/markdown` | | Done | Rewrote inline node/delimiter stack to doubly-linked list + 18-slot `openers_bottom` (`O(n)` fixing `O(n^2)` emphasis/bracket/link/autolink/math DoS); replaced `O(n^2)` lazy-continuation re-parsing with `O(1)` `para_state`; **Security**: added safe-mode URL sanitization blocking `javascript:`/`vbscript:`/`data:text/html`/`data:image/svg+xml` XSS; fixed explicit `{#id}` slug deduplication, iterative `MdStream` + HTML/MD streaming writers, `MdEmit` block-trigger escaping, `MdAst.extractTasks` document order, and `MdDoc` fenced-code-aware edits. |
| `lib/math/float` | | Done | Implemented Hull-Fairgrieve-Tang complex `asin`/`acos`/`asinh`/`acosh` & C99 Annex G zero/inf identities; fixed `Complex.zeta` 0.874 spurious-pole error & log-domain reflection/functional equation; added Temme (1979) uniform asymptotic `regGammaP`/`Q` & log-domain `gamma`/`regBetaI`/`besselI0`/`besselK`; fixed `Integrate.wynnEpsilon` uninitialized `0.0` slot bug & infinite-domain `0/0` `NaN`; fixed dead CG step-size prediction (`prevSlopeAlpha`), scale-invariant LM (`diagFloor`/`relImp`), PCHIP slope underflow, and ODE ultra-short interval / ULP stagnation handling. |
| `lib/native` | COMP14 | Done | Fixed `NativeAsmA64` `xzr`/`sp` aliasing in `source`/`jcc` and `addMI` missing flags (`ADDS`/`SUBS`); fixed `NativeImage.decode` multi-GB OOM bomb & 31-bit overflows; fixed `NativeBackend` `alloc.sml` GC-root corruption carrying rewrite temps across handlers/external merges, `native.sml` multi-unit `resultGroups` ABI, `select.sml` `-O0` `int_add` constants & 31-bit `switchCode` overflow, Windows `keepReals > 4` `xmm` clobber, `divide.sml` negative unsigned guard, and `O(N^2)` scans in `emit.sml`/`verify.sml`. *(Logged out-of-scope `runtime/register/jit/aot.c` pointer-wrap bug in Section 1.)* |
| `lib/opentype` | | Done | Blocked 5 untrusted-font security bombs: TTC duplicate-face & overlapping-table OOM bombs, $2^{20}$ composite glyph DAG bomb, $2^{25}$ CFF subr DAG bomb + mutual `seac` cycle, CVE-2023-25193-class $4^{16}$ GSUB Multiple Substitution bomb, and Format 14 shared-offset OOM bomb; converted CFF to zero-copy execution; added Format 13 support & Format 4 >64 KB fallback to Format 12; switched `OpenTypeSubset` retention to BFS; replaced `O(N^2)` sorts/lookups with `ListSort`/`StringMap`. |
| `lib/pretty/repl` | | Done | Clamped negative `width` to `0`, elided empty `Pretty.Text ""` and empty role blocks (`Pretty.End`/`finishStack`) preventing stray ANSI reset pairs, and tightened doc summaries. |
| `lib/protobuf` | | Done | Enforced exact `EndGroup` field-number matching in `skipField`/`streamSkipField`, added `skipGroup`/`streamSkipGroup`, fixed off-by-one depth on non-group fields, rejected negative `zigzagDecode`, checked `Word8Vector.maxLen` in `streamReadBytes`, and added 1-byte + unboxed `Word64` varint fast paths. |
| `lib/riff` | | Done | Enforced previously-ignored `#maxDepth lim` and shared `#maxChunks lim` via iterative zero-copy `validateContainers`; enforced strict odd-byte pad & `declaredSize >= 4` checks, overflow-safe `ds64`/bounds validation, and `O(k)` `parseInfo`. |
| `lib/sexpr` | | Done | Rewrote `stripSpans`, `toString`, and `toPretty` iteratively (fixing stack overflow on 20k+ depth); checked `blockComment` before `lineComment` for shared-prefix delimiters & tracked newlines in delimiters; failed fast on trailing tokens in `parseWith` without double-parsing. |
| `lib/terminal` | | Done | **Security**: sanitized C0/DEL/C1 control bytes in `TerminalSession.mark` blocking OSC command injection & hardened `History.defaultFileFor` against path traversal; rewrote `Emulator` with strict saturating ECMA-48 CSI/ESC/OSC/DCS/SOS/C1 state machine (fixing UTF-8 `0x9C` false OSC terminator), wide/combining cell preservation, `DECSTBM` scroll regions, and Alternate Screen Buffer; added ITU T.416 colon SGR forms & color clamping in `Style`; fixed `Key` CSI intermediate-byte bug, `O(n^2)` paste, and pending buffer cap; fixed `LineEdit` Vi repeat-count DoS, grapheme-safe Vi motions, and `O(n)` `atColumn`. |
| `lib/test/property/basis` | | Done | Fixed `RealArbFn` negative/huge `size` & `sigBits >= 64` shift bugs, `IntegerArbFn` >64-bit fallback, `PropertyDimensions.isqrt` overflow, `MonoArray2ArbFn` `O((rc)^2)` -> `O(rc)`, direct zero-alloc array/vector equality, and scratch file/fd cleanup on exception (frozen probe hash preserved). |
| `lib/test/unit` | HARNESS | Done | Made `Expect.run` re-entrant, `Expect.equal`/`eq` lazy in `show`, and `Expect.raises` distinguish unexpected vs missing exceptions; replaced `Glob.matches` with linear literal-bracket `*`/`?` matcher fixing `[stack]` filters; made `Test.map`/`ways` tail-recursive; fixed negative JSON number `~` -> `-`, `O(N log N)` duplicate/run filters, and stream/`Golden.accept` cleanup on exception. |
| `lib/uri` | | Done | Fixed RFC 3986 Errata 4547 authority-injection on `"//"` authority-less paths & `resolveSchemeless` scheme-hijack; **Security**: blocked UTS #46 fullwidth delimiter injection (`／`/`＠`/`：`) in `uriToDisplayIri`; rewrote `removeDotSegments` from `O(n^2)` to `O(n)` (verified on 299,592 cases); fixed `relativize` edge cases; fixed `MediaType` RFC 9110 OWS/unquoted `qvalue`/`accept-ext`, lexicographic specificity, and `O(n log n)` stable merge sort. |

### Wave 4 — Remaining Depth 2 & Depth 3 Formats/Tooling (21 libraries)
| Library | Tags | Status | Summary of Findings & Fixes |
|---|---|---|---|
| `lib/archive` | | Done | **Security**: blocked Windows drive-prefix (`C:foo`) & trailing-dot/space path bypasses (`ArchivePath.TrailingDotOrSpace` + `collisionKey`), symlink-chaining escape in `isContained` (including empty-root bypass), and non-atomic/unsafe paths in `mkdirsSafe`/`extractFileSafe`/`createHardlinkSafe`; fixed `walkDirSorted` ancestor `(dev, ino)` cycle checking across both symlinked and regular subdirectories. |
| `lib/asn1` | | Done | Fixed X.690/X.680/X.691/X.696 conformance & security: iterative `parseTlvWith` (no stack-overflow DoS), CER `0x04` inner segments for constructed character strings, `O(n log n)` divide-and-conquer BigInt decoding, pre-alloc PEM/OER/PER DoS guards, `asn1_real` NR3 `12345.E-2` Basis `Real.fromString` fix & binary-real overflow/normalization, `GeneralizedTime` BER fractional hours/minutes + strict ISO 8601 duration, X.680 `----` empty comment & `ObjectAssign` EOF hang, cross-module `CLASS` resolution & full subtype constraint validation, COER/APER/UPER canonicality & 16K–64K fragmentation, lossless binary/PEM & `.asn` schema CST/cursor fixes. |
| `lib/audio` | | Done | Blocked extreme-ratio filter-bank OOM bomb & non-finite/underflowing ratio handling in `AudioResample`; fixed `S32` clipping wraparound, `NaN` propagation across `AudioPack`/`Audio`/`AudioConvert`, and ITU-R BS.775 LFE exclusion during downmixing. |
| `lib/binfmt/obj` | | Done | Implemented missing WASM Section 2 import parsing (`parseImports`) & strict section/custom-name/symbol bounds; hardened `BinfmtElfCompressed` `ch_size` pre-checks & `Strict` verification; fixed `BinfmtPretty` 64-bit `IntInf` overflow & DWARF summary; fixed `BinfmtObj` bounded chunked `parseFile`, 32-bit non-x86 COFF & Mach-O `alignLog2`/`isFunction`/`__eh_frame`, `symbolAtAddress` shadowing, and `linkElf64` per-object local/`STT_SECTION`/`SHN_ABS` isolation, `(arIdx, memIdx)` archive dedup, and relocation bounds checks. |
| `lib/dot/graph` | | Done | Converted `toGraphWithLimits` & `fromGraph` from recursive walks to iterative explicit stacks (stack-safe on 1200+ depth); validated edge operators (`--`/`->`) & chain limits; fixed anonymous subgraph clobbering parent cluster attributes, named-cluster reopening & ancestor node promotion, subgraph endpoint deduplication, undirected `strict` port swapping & `:port` precedence, and `O(log K)` `StringMap` attribute merging. |
| `lib/graph/exact` | | Done | Eliminated dense `k*k` OOM in `exactTsp` (sparse `IntMap` + `O(k+m)` strong-connectivity pre-check); fixed Held-Karp huge-weight overflow and Simplex ILP `[0,1000]` affine rescaling with `eps = 0.0` + 2-cycle cuts + exact cost recomputation; fixed `exactMinFas` undirected empty-graph bypass, global budget sharing, and cut deduplication; decomposed `exactColoring` by connected components with FD budget guards & optimized `maxClique`. |
| `lib/image` | | Done | Fixed `ImagePack` `+inf -> black` clamping; fixed `Image` CMYK `K`-channel corruption; fixed `ImageQuant` non-zero transparent palette slot; fixed `ImageConvert` `Opaque` alpha fast-paths & `psnr`/`maxChannelDiff`; fixed `ImageProbe` 31-bit PNG `ihdrLen` overflow; fixed `ImageResample` non-sRGB & premultiplied + linear-light corruption. |
| `lib/ini` | | Done | **Security**: blocked empty-string interpolation DAG CPU bombs (`maxExpansions`), key/section/value/comment newline injection across emitter/stream/build/CST/doc/cursor, `getInt` giant-digit bignum DoS, and unbounded `pendingBlanksRev`; fixed Python indented sibling keys, `[DEFAULT]` leak into nonexistent sections, and multi-colon `${x:y:z}`; fixed Git quoted backslash continuation across `#`/`;`, inline-comment delimiter splitting, `IniStream` inline comment EOL, `IniPath` round-trips, 9 lossless CST/cursor bugs; eliminated `O(S*N + M^2)` parsing/diff/merge & `O(L^2)` line buffering. |
| `lib/json/path` | | Done | **Security**: added `limits` (`maxDepth = 256`, `maxEvalNodes = 100000`) & `parseWith`/`queryWith`/`queryNodesWith` blocking `$..*..*` and union cartesian DoS, flattened `||`/`&&` ASTs, made `collectDescendants` iterative, and capped index digits to 16 before `IntInf`; precompiled literal I-Regexp patterns, skipped path formatting when unused, and fixed `NaN` filter ordering & multi-line error positions. |
| `lib/jsonrpc` | | Done | **Security**: blocked RFC 7230 `Content-Length : N` header-name smuggling & obs-fold, failed fast on non-CRLF headers, and rejected duplicate JSON-RPC envelope/error/cancel keys; added quote-aware `Content-Type` parameter parsing, enforced required response `id` & non-null result `id`, and eliminated whole-chunk substring copying. |
| `lib/math/data` | | Done | **Security**: added strict `validateRelPath` blocking path traversal/NUL/backslashes/directories, transparent bounded `.gz` reading, `parseSignedInt` parenthesis-depth cap, `IntInf` degree-overflow & constant-power `maxBits` OOM guards, and `O(d log d)` divide-and-conquer `scanInt`; replaced linear elliptic-curve conductor lookup with `O(log n)` binary search. |
| `lib/mesh` | | Done | Replaced stubbed `MeshSpatial` octree (`nodeCount=1`) with native adaptive 3D Octree honoring `maxDepth`, `leafCapacity`, and exact ray `(tMin, tMax)`; fixed MC33 `trilinearTunnelAxis` false-positive tunnels (711/711 vs oracle); fixed scale-blind overflow/underflow across `Mesh`, `PolyMesh`, `MeshBvh` (van Oosterom–Strackee solid angle + Barnes–Hut), `MeshHull` (GJK/EPA/SAT/circumradius), `MeshRepair` (oriented `isClosedMesh`, scaled Eberly `massProperties`, `fixWinding`), `MeshOpt`, and `MeshImplicit` (`marchingCubesAffine`, centered-box `voxelize`); fixed inverted top bevels in `extrude2d`, `PolyMesh.toMesh` `Subscript` crash, `HalfEdge` polygonal collapse & iterative `walkFan`, and iterative `MeshScene` walks + `Real.rem` animation wrap. |
| `lib/net/sim` | | Done | Fixed R4/D6 expired-deadline enforcement upfront in `waitFor`/ops; fixed `Rst` leaving `Connecting` stuck, false `Stuck` on chained 0ms timers, and 0ms loopback follow-ups in `advance`; prevented `Time.Time`/`departure`/`tcpInfo` overflows & zero-buffer deadlock; fixed `O(N^2)` `gather`, rewrote `newPoller` with `O(1)` swap-remove + fair rotation + `Closed` check, and `O(1)` `Queue.length`/`nodes`. *(Also fixed follow-up bugs in `lib/net/loop.sml` `write` preserving `transferred` on cancel/timeout/close, `lib/test/unit/filter.sml` iterative `parse`/`matches`, and `lib/math/float/special.sml` mixed-scale `Special.lbeta` cancellation.)* |
| `lib/nlp` | | Done | Replaced exponential $O(2^k)$ CKY epsilon expansion with polynomial Lange-Leiss CNF + added Earley state cap; fixed `SuffixArray.frequentSubstrings` retaining lowest instead of highest frequency, `DaTrie.build` stuck `minFree` $O(N^2)$, `NlpDoc.withTokens` OOB ranges, `punktTokenize` $O(n^2)$ dot concat, `buildBm25`/`collocationScore`/`jaroWinklerWith`/`ngramCosine` validation, `nysiis`/`metaphone`/`doubleMetaphone` rules, full Unicode `CaseFold` gazetteer matching, `conlluToDoc` $O(n^2)$ + trailing space, WordNet polysemy drop, `nlp_eval` collision-free keys/caps, sparse `pageRankSparse`, VADER emoticon casing & `"never so/this"`, and $O(\log n)$ `nerMatchWith`. |
| `lib/stats/core` | | Done | Fixed extreme-tail cancellation/overflow across `StudentT`/`FisherF`/`Weibull`/`Gumbel`/`InverseGaussian` (`logBetaI2`, `lbetaSafe`, `erfcx` cancellation, log-space Weibull); fixed quantile convergence/precision (`Gamma`/`Beta`/`StudentT`/`FisherF`/`HalfNormal`/`InvGauss`), negative `Weibull.variance`, and Stirling `logPmf`; fixed PTRS Poisson overshoot (`1.00345`), `drawBinomialSmall` `Overflow`, `Categorical` zero-weight sampling, and `drawLogStdGamma`; replaced `welfordMeanVar` with scale-invariant Chan-Golub-LeVeque `computeScaledStats`, fixed `histogram`/`sheatherJonesBw` constant-data crashes, sliding-window `kde1d`, and `loess` tied-distance/weight bugs. |
| `lib/test/runner` | | Done | Rewrote `Scheduler.plan` iteratively (Kahn's + `IntSet`/`StringSet`, fixing negative/`NaN` sentinel bugs & 0-CPU starvation); fixed `Supervisor` FD leaks, overflow-safe `size`, and single `SIGKILL`; fixed `Run.makeFirst` always returning `true` (eliminating double inventory reload), bounded ring-buffer `tail`, and shell-quoting/path-traversal; replaced exponential glob backtracking in `Components` with linear matcher; fixed `Expectations` calendar date validation, `Requirements` cache poisoning, `History` missing trailing `\n`, `Report` RFC 8259 JSONL & XML escaping, `Costs`/`Levels` iterative traversals & `Int.minInt` seed, `Shards` `PriorityQueue`, and single-pass `Cli` option parser. |
| `lib/toml` | | Done | **Security**: enforced global `maxDepth` across combined headers + dotted keys + inline tables, `O(1)`-memory comment validation + `maxStringBytes` on comments/4-5-quote endings, and strict emitter/doc/cursor comment & `FloatVal` validation; fixed `toDoc`/`prettyWith` V1.0 single-line inline tables, strict `fromTaggedJson`/`fromJson` numbers, `TomlDatetime` offset bounds, `TomlStream` inline comment newlines, `TomlPath` crashes/escapes, `O(n log n)` `TomlPatch` diff/merge, and 10+ lossless `TomlCst`/`TomlDoc`/`TomlCursor` bugs. |
| `lib/units` | | Done | Fixed catastrophic `1.5e+3` -> `1.5` bug in `UnitFormat.scanLeadingReal` and `(` crash in `parseUncertain`; fixed `UnitConvert.toReducedUnit` double-exponentiation (`km * m` -> `L^4`), `decomposeReal` `12 in` rounding drift, and `Atomic` system solving; fixed `Dimension.mul` asymmetric ISO 80000 kind propagation; fixed 7 UCUM metrological table errors (`pc`, `[cml_i]`, `Gb`, `[fdr_us]`, `[wood'U]`, `[MET]`, `[min_br]`) & UDUNITS `dobson` 10x error + `"days @ 1970-01-01"` prefix scan; blocked `prefix p = 0` infinite loop & log-unit arithmetic; fixed `UncertainQuantity.fromCorrelated` scale-blind tolerance & `ConvNonLinear` step size; `O(1)` `prefixLookupMap`. |
| `lib/xml` | | Done | **Security**: counted DTD defaulted attributes & predefined entities toward `maxAttributes`/`maxExpandedBytes`, bounded DTD `parseChildrenGroup`/`INCLUDE` recursion depth, enforced `maxTokenBytes`/`maxInputBytes` on external DTDs/entities, and hardened serializer against `encoding`/`DOCTYPE`/XML 1.1 `RestrictedChar` injection; fixed W3C C14N 1.1 / Exc-C14N XML 1.1 prefix undeclaration & `canonicalNodes JamesClarkXmlTest`, DTD keyword prefixes (`SYSTEMFOO`) & PE frame bounds, empty `<![CDATA[]]>` in `EMPTY` elements, `xml:id` 1.0 enforcement, `XmlInput` BOM/Force1_1/chunk-position tracking, adjacent `]]`+`>` serialization, 6 `XmlDoc` CST bugs, `XmlCursor.baseUri`, and `O(N^2)` hotspots. |
| `lib/yaml` | | Done | **Security**: replaced raw AST alias cache with `IntInf`-budgeted `AnchorReady` memoization blocking Billion Laughs/merge/alias-chain bombs while fixing stream-order anchor redefinition & false cycles; enforced `maxInputBytes` on string entry points, overflow-safe `%YAML`/index parsing, and bounded `countNodesUpTo`; eliminated `O(n^2)` mapping/diff/scanner-queue hotspots; fixed `1.e5 -> 1.0` float parsing, explicit `!!float 10`, exact shortest IEEE-754 `formatFloat`, 8 YAML 1.2.2/1.1 scanner bugs, `withReportComments true` parser crashes, UTF-16/32 BOM handling, 8 emitter bugs, and lossless `YamlDoc`/`YamlCursor` block-scalar/indent/empty-scalar/compact-seq surgical edits. |
| `lib/zmtp` | | Done | Rewrote `Zmtp` transport over direct `NetDriver` `#tryAccept`/`#trySend`/`#tryRecv` + scoped pollers, fixing partial-write stream corruption, premature `flush`, lost writes on cancel, leaked epoll FDs, and wrong driver clock; hardened `ZmtpWire` & `Zmtp` against reserved flags, `COMMAND+MORE`, empty names, `NULL` `as-server=true`, invalid `Socket-Type` pairings, 16 MiB `PING` amplification, unbounded multipart/topic DoS, and `REP` envelope clobbering. |

### Wave 5 — Giant Depth 3 Engines & Jupyter (7 libraries)
| Library | Tags | Status | Summary of Findings & Fixes |
|---|---|---|---|
| `lib/gis` | | Done | **Slice A**: Fixed quarter-Earth (`1.275e14 m^2`) pole-crossing `Geodesy` `S12` area error, ECEF `(0,0,0)` 21.4 km error, and small-`dphi` rhumb cancellation; fixed `Proj` `VanDerGrinten` 142,000 km cancellation, `Robinson` spline `3.0->1.5` discontinuity, polar `Stereographic` 17.8 deg error, `WebMercator` WKT1 20 km `.prj` corruption, `fromProjString` `-45d30'`, `ObliqueMercator` Variant A/B `noUoff`, `Geostationary` horizon, `Polyconic`, `Tissot` antimeridian, and NTv2 `2^k` duplicate-subgrid tree DoS; fixed `Wkt` `parseReal` `"1.e5"` & curve `maxCoords`, `Wkb` EWKB child types, `Polyline` 65-bit varint, and `Crs.isSame`/WKT2 unit extraction. **Slice B**: Fixed `GeoOverlay.intersectionWith` dropping every polygon's closing edge, `GeoTopo.relate`/`GeoPrepared` slanted decimal edges & `noHoleExposed`, `GeoBuffer` slanted-triangle 0.5-ULP hairpin wedges via exact bit-identical opposite-edge tiling, `GeoValid` bipartite touch-point cycle graph, `GeoIndex` degenerate bboxes & analytical `querySphereRect`, `GeoSphere` `wrapLonRad` +1-ULP rounding, wide-rect `rectGetCapBound`, antipodal lune area, and wide-loop `rectBound`; fixed `H3` 31-bit `pow7Real` overflow & antimeridian/fine-res `cellsToMultiPolygon`, `TileGrid` 1-ULP drift & OLC padding, and `S2Cell` `allNeighbors` OOM bomb. |
| `lib/jupyter` | | Done | **Security**: blocked non-string `"key"` (`123`/`null`) silently disabling HMAC auth in `readConnection`, added 1 MiB connection cap, port/transport checks, pre-`Hex.decode` signature length check (keeping `ConstantTime.equalBytes`), and wire message frame/byte caps (`1024`/`32 MiB`); fixed partial `bind`/`close` socket leaks, `stdin` 100% CPU busy-spin in `serve`, missing `"idle"` status on `respond` error, and `O(1)` `schemeInfo`. |
| `lib/logic` | | Done | **Slice A**: Fixed variable capture on extra RHS variables in `LogicUtil.renamePairApart`/AC helpers, shared-DAG DoS in `termWithinLimit`, multiset-deduplicated AC extended overlaps, `O(2^n)` twin-DAG blowup in syntactic/C `Unify` via union-find, Miller $L_\lambda$ double-pruning soundness bug & prune-then-defer infinite loop, many-sorted `isPureSingleTheory` confusion, Boolean Ring linear-constant restriction completeness, non-ground-total `isGroundJoinable`, `verifyEqProof` `Overflow`, and `HoTerm`/`Mixfix` exponential Hindley-Milner type-DAG OOM bomb. **Slice B**: Fixed variable capture in `Fol.clausify`/`substFormula`, `distributeCnf` infinite loop, memoized LPO/MPO & `IntInf` KBO, TPTP delimiter stack, $O(2^n)$ `Modal` `MIff` NNF blowup, `Sat` overflow-safe DIMACS, VSIDS `heapify` on underflow, `O(k log k)` dedup & iterative 3-state clause minimization, `Theories.zModN` OOM cap, `UniversalAlgebra` proof DAG early rejection, and `ProofExport` Rocq identifier collision/injectivity & $O(n)$ `satRupToRocq`. |
| `lib/math/realinf` | | Done | **Slice A**: Fixed critical certified-ball soundness bugs in `RealBall` exact comparisons under wide exponent gaps, `rootN` lower bound, `RealElem`/`ComplexElem` upward-rounding `Mag` in error denominators, `expm1SmallBS` remainder, `agm(1,-4)` branch cut, `BallSeries.revertVec`/`sqrtCore` leading-zero drop, `Mag.toString` downward rounding near powers of 10, `BigFloat` huge-exponent 128-bit formatting & `O(n log n)` hex parsing, `RealInf` `log10Two60` typo & `ellipticK`/`E` real domain, and `ComplexInf.decideZero` pattern-match swallow. **Slice B**: Fixed `bfcSchurQr` `col >= n`, rewrote `matEigen` with Schur back-substitution + Rump Brouwer certified eigenpairs, fixed `jacobi` near-repeated bounds & `complexQr` `zlarfg`, fixed `realDet`/`complexDet` `0 * indeterminate`, `sumEulerMaclaurin` dropped tail (`10^36x`), `tanhSinh` interior singularity, `ball_analysis` Brent/Cauchy envelopes/pole collision, `LSeries.checkFeq` `posInf -> ~prec`, cone check, `hardyOnData` branch cut, and 5 major speedups (`symTridiagQr`, `intTab` reuse, `prodEulerRat` zeta skip, `prodNumRat` root bound, hoisted `LSeries.mul`/`divL` `init`). **Slice C (`special_ball`)**: Fixed upward-rounded `Mag` denominators & `BigFloat`/`Real.ceil` overflow guards across 12.5k LOC, Carlson `RJ` `e4` formula bug, `lambertWComplex` wrong-branch certification near `-1/e`, `airyComplexAll`/`fresnelSC` infinite recursion, `besselIAsympPos`/`besselKAsympDirect`/`besselYZero` bugs, `expIntEn` `n > 5001` sign & dropped `logTerm`, `upperGammaAsympRatio`, `risingFactorial`, `agmKE`, `polylogCrandall`/annulus/`x=1`, `lerch*`, `polylogMultDirect`, `bernoulliBallEvenLarge`, plus cached `glNodesWeights`, adaptive Laplace `lerchContour`, and lazy `gammaMellinInv` `asympCache`. |
| `lib/mesh/csg` | | Done | Fixed scale-blind `1e-6` welding/degeneracy tolerances & cell grids breaking `< 1e-6` and `> 1e6` meshes via scale-invariant KD-trees and dimensionless degeneracy checks; deferred phantom vertex/edge splits until confirmed overlap and fixed `splitSegCrossings` fixed-point splitting; replaced `O(M*N)` ray-parity classification with cached `Geom3dSpatial.octree`; enforced `MeshLimits` in `corefinePair`/`evaluate`; fixed `splitByPlaneImpl` figure-8 pinch vertices, loop containment, and `O(V log V)` lookup. |
| `lib/sqlite` | | Done | **Slice A**: Fixed critical WAL close data loss on backfill error & checkpoint truncate race, WAL `-shm` slot OOB, hot-journal/WAL multi-TB file-extension OOM bombs, B-tree 2 GiB overflow OOM & cycle/depth/OOB guards, VFS `LockPending` leak & FD leaks, Pager savepoint dirty-eviction & rollback->WAL auto-detection, `integrityCheck`/`VACUUM` `child < root` false positives, `Backup` self-copy & lock leak, `realToInt64ExactOpt` `-2^63` affinity, zero-alloc varints/rowid seeks, and `O(\|dirty\|+\|durable\|)` `SimVfs.truncate`. **Slice B**: Blocked `LIKE`/`GLOB` ReDoS with linear-space matcher + fixed `[!a]`/unclosed `[`, fixed `O(2^k)` CTE planner blowup, `FromSubquery`/`CteInline`/`View` alias retagging, `ORDER BY 1`/`DISTINCT ORDER BY`/`LEFT->INNER`/dropped zero-ref `WHERE` planner bugs, `WITHOUT ROWID` duplicate PK autoindex, `printf`/`replace`/`hex`/`quote`/`json_*` pre-alloc OOM bombs, KMP `instr`/`replace`, Okasaki RBT `wrapDistinct`, `O(1)` `json_group_array`, JSON5 numbers, and Datetime/Pragma overflow bugs. **Slice C**: Fixed transactional DDL rollbacks, `CREATE UNIQUE INDEX` `After` duplicate check, `AuthRead` on `SELECT *`/`RETURNING *`, subquery depth reset, `SqliteWindow` $O(N^2) \to O(N)$ Two-Stack SWAG, `SqliteFts5` $O(N^k) \to O(kN + N\log N)$ `NEAR` sweep + parser infinite loops + savepoints + 64-bit `bm25`, `SqliteRtree` forced-reinsert `%_rowid`/`%_parent` corruption & `NaN`/`Inf` safety, `SqliteDml` self-ref/cascade FK counters + cascade triggers + `Int64Table` `seenKeys`, and `SqliteExec` exact `RowidRangeSeek` & `PriorityQueue` external sort. |
| `lib/tensor` | | Done | **Slice A**: Fixed `unaryViaReal` F64 contiguous slice overrun corrupting sliced views, `TensorInternal.validateShapeForDtype` enforcing `maxBytes` across constructors/`matmulTyped`/`einsum`, zero-alloc exact power-of-2 `Float16`/`BFloat16`, C99 `c128Div` scaling, `cTan`/`realLn1p`/`realExpm1`/`realAsinh`/`realFloorRem`, `O(log e)` modular integer `pow` & 1 Mi-bit `IntInf` cap, `softmax`/`norm`/`cumsum`/`quantile`/`argmin`/`argmax`/`cdist` NaN/empty/underflow fixes, `TensorPretty` `[2]^20` OOM cap, and `TensorOptimize` Strong Wolfe backtracking. **Slice B**: Fixed `matrixPower (A, ~3)` computing `A^{-5}` (`Int.quot` vs `div`), `qz` dropping leading blocks on singular `B` deflation, `svd2x2` `s2` cancellation, `gebal` overflow/underflow infinite loop, `dlanv2`/`eigvecs`/`qz`/`sylvester`/`logm`/`sqrtm`/`expm`/`cond`/`qr`/`ldlt` extreme-scale/zero/defective/branch-cut bugs, `lyapunovDiscrete` $O(n^4) \to O(n^3)$, and BLAS `alpha=0`/`beta=0`/`nrm2`/`rotg`/`syrk` `NaN`/overflow contracts. |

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
