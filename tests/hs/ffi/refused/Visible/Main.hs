-- E10's item 3 (results/E10/progs/Visible.hs), for Haskell 2010: Open's constructor is visible here, Secret's is not;
-- 8.4.2 allows c_open and refuses c_secret. Across modules, the desugarer needs each newtype's representation from
-- Abstract's unit.
module Main (main) where

import Foreign.C.Types (CInt(..))
import Abstract

foreign import ccall "abs" c_open :: Open -> Open
foreign import ccall "abs" c_secret :: Secret -> Secret

main :: IO ()
main = do
  case c_open (MkOpen (-5)) of MkOpen n -> print n
  print (c_secret (mkSecret (-7)))
