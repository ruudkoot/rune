# NAG Compatibility: Base Utilities

<!-- Area: Mathematics -->

Typed NAG Mark 31.1 compatibility facade (`lib/compat/nag/base`) covering base
utility chapters `A02`, `M01`, `X01`, `X02`, `X03`, and `X05` via shallow
delegation over Rune Layer 1 libraries.

## Isolation Boundary

`lib/compat/nag/base` is a strictly isolated vendor compatibility facade. It
never imports `lib/compat/pari*` or `lib/compat/magma*`, and zero libraries
outside `lib/compat/nag*` may depend on it. All numerical, sorting, ranking,
and calendar algorithms live in Layer 1 (`lib/math/float`, `lib/collections`,
`lib/calendar`, and the Standard Basis Library); every routine here exposes
canonical NAG short names alongside descriptive long-name aliases as thin
wrappers.

## Signatures

- **Complex Arithmetic (`A02`):** `NAG_A02` (`NagA02`) delegating to `Complex`.
- **Sorting and Searching (`M01`):** `NAG_M01` (`NagM01`) delegating to `Rank`,
  `VectorSort`, and `BinarySearch`.
- **Mathematical Constants (`X01`):** `NAG_X01` (`NagX01`) delegating to
  `FloatConst`.
- **Machine Constants (`X02`):** `NAG_X02` (`NagX02`) delegating to
  `FloatConst`.
- **Inner Products (`X03`):** `NAG_X03` (`NagX03`) delegating to `DotAcc`.
- **Date and Time Utilities (`X05`):** `NAG_X05` (`NagX05`) delegating to
  `DateTime`, `CivilDate`, `TimeOfDay`, `CalendarFormat`, and Basis `Timer`.
