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
| `lib/bdd` | | Pending | |
| `lib/binfmt` | COMP14 | Pending | |
| `lib/color` | | Pending | |
| `lib/crypto` | | Pending | |
| `lib/encoding` | | Pending | |
| `lib/exif` | | Pending | |
| `lib/fd` | | Pending | |
| `lib/geom3d` | | Pending | |
| `lib/idna` | | Pending | |
| `lib/io` | COMP14 | Pending | |
| `lib/math/algebra` | | Pending | |
| `lib/net` | | Pending | |
| `lib/ogg` | | Pending | |
| `lib/pretty` | COMP14 | Pending | |
| `lib/regex` | | Pending | |
| `lib/simplex` | | Pending | |
| `lib/source` | COMP14 | Pending | |
| `lib/suffix` | | Pending | |
| `lib/test/property` | HARNESS | Pending | |
| `lib/x64` | COMP14 | Pending | |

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
