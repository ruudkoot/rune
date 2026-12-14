# INI

<!-- Area: Data formats -->

Multi-dialect INI configuration file library covering portable Standard and
Strict INI plus Python `configparser` (`BasicInterpolation`,
`ExtendedInterpolation`, `[DEFAULT]`, indented continuations), Git
`git-config(1)` (`[section "subsection"]`, partial quoting, `\` continuations,
multi-values), Freedesktop.org Desktop Entry / GLib `GKeyFile` (strict groups,
`#`-only comments, `;`-lists, section 5 locale fallback), `systemd.syntax(7)`
(comment-interleaved `\` continuations, empty-assignment list reset), PHP
`parse_ini_string` (`key[]`/`key[sub]` arrays, multi-line quotes), Windows
Win32 (UTF-16LE/Windows-1252 BOMs via `lib/encoding`, CRLF), and EditorConfig
(glob `[...]` headers), with constant-memory streaming (`IniStream`),
cycle-safe variable interpolation (`IniInterp`), `lib/pretty` and `lib/json`
bridges, validating builders (`IniBuild`), path expressions (`IniPath`),
lossless span-preserving CST minimal-diff updating (`IniDoc`), and a pure Huet
zipper cursor (`IniCursor`).
