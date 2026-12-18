-- Module Foreign, chapter 24 of the Haskell 2010 Report: the interfaces of
-- the modules of language-independent marshalling, combined, as the chapter
-- gives them, as provenance.tsv says. A modified version of the Report, which
-- does not define Haskell 2010: LICENSE says what was changed.

module Foreign (
    module Data.Bits, module Data.Int, module Data.Word, module Foreign.Ptr,
    module Foreign.ForeignPtr, module Foreign.StablePtr,
    module Foreign.Storable, module Foreign.Marshal
  ) where

import Data.Bits
import Data.Int
import Data.Word
import Foreign.Ptr
import Foreign.ForeignPtr
import Foreign.StablePtr
import Foreign.Storable
import Foreign.Marshal
