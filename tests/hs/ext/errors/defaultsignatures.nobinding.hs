-- DefaultSignatures: a default signature with no default method; GHC 9.4.7 refuses it too ("has a generic-default
-- signature without a binding").
module Main (main) where

class Describe a where
  describe :: a -> String
  default describe :: Show a => a -> String

main :: IO ()
main = return ()
