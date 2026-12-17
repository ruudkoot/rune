-- Module Foreign.C, chapter 25 of the Haskell 2010 Report: the interface
-- of its three modules of C's marshalling, as the chapter gives it, as
-- provenance.tsv says. A modified version of the Report, which does not
-- define Haskell 2010: LICENSE says what was changed.

module Foreign.C (
    module Foreign.C.Types, module Foreign.C.String, module Foreign.C.Error
  ) where

import Foreign.C.Types
import Foreign.C.String
import Foreign.C.Error
