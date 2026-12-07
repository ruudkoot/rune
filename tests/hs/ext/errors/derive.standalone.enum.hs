-- StandaloneDeriving: a deriving declaration derives Enum for an enumeration alone, as a clause does (10.2); GHC 9.4.7
-- refuses it too.
module Main (main) where

data T = A | B Int

deriving instance Enum T

main :: IO ()
main = print (fromEnum A)
