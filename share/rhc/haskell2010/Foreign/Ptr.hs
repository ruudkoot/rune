-- Module Foreign.Ptr, chapter 31 of the Haskell 2010 Report, which prints
-- no code for it: its two types, Ptr and FunPtr, which a foreign
-- declaration passes (8.4.2), PreludeRuntime2010's, as provenance.tsv
-- says. Their operations are the roadmap's M16's. A modified version of
-- the Report, which does not define Haskell 2010: LICENSE says what was
-- changed.

module Foreign.Ptr (
    Ptr, FunPtr
  ) where

import PreludeRuntime2010 (Ptr, FunPtr)
