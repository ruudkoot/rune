-- E10's item 3 (results/E10/progs/Abstract.hs), for Haskell 2010: a newtype exported abstractly, whose constructor a
-- client does not see (8.4.2: then it is no marshallable foreign type there).
module Abstract (Secret, mkSecret, Open(..)) where

import Foreign.C.Types (CInt(..))

newtype Secret = MkSecret CInt
newtype Open = MkOpen CInt

mkSecret :: CInt -> Secret
mkSecret = MkSecret

instance Show Secret where
  showsPrec p (MkSecret n) = showsPrec p n
