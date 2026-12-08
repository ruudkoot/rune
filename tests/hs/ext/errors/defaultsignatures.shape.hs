-- DefaultSignatures: a default signature has the method's type with a context of its own, and this one's result
-- is another; GHC 9.4.7 refuses it too ("does not match its corresponding non-default type signature").
module Main (main) where

class Describe a where
  describe :: a -> String
  default describe :: Show a => a -> Int
  describe _ = 0

main :: IO ()
main = return ()
