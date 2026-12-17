-- E10's item 3 (results/E10/progs/Marshal.hs), for Haskell 2010: its two acceptances, 8.4.2's marshallable types: a
-- newtype of a newtype of a basic type, whose constructors are in scope, and IO of one (refused/Marshal holds its four
-- refusals).
module Main (main) where

import Foreign.C.Types (CInt(..))

newtype Age = Age CInt

foreign import ccall "abs" ok1 :: Age -> Age
foreign import ccall "abs" ok2 :: CInt -> IO CInt

main :: IO ()
main = do
  case ok1 (Age (-3)) of Age n -> print n
  ok2 (-4) >>= print
