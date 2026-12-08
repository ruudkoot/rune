-- DefaultSignatures: an instance that takes the default gives its context at its type, and Hidden has no Show;
-- GHC 9.4.7 refuses it too ("No instance for (Show Hidden) arising from a use of '$dmdescribe'").
module Main (main) where

class Describe a where
  describe :: a -> String
  default describe :: Show a => a -> String
  describe x = show x

data Hidden = Hidden

instance Describe Hidden

main :: IO ()
main = putStrLn (describe Hidden)
