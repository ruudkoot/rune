-- Without DefaultSignatures a class's body has no `default` signature; GHC 9.4.7 refuses it too ("Use
-- DefaultSignatures to enable default signatures").
module Main (main) where

class Describe a where
  describe :: a -> String
  default describe :: Show a => a -> String
  describe x = show x

main :: IO ()
main = return ()
