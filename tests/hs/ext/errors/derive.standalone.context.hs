-- StandaloneDeriving: a deriving declaration's context is written, not found, and must give what the fields need;
-- GHC 9.4.7 refuses it too (no instance for Eq a).
module Main (main) where

data T a = T a Int

deriving instance Eq (T a)

main :: IO ()
main = print (T 'x' 1 == T 'x' 1)
