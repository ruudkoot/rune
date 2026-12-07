-- StandaloneDeriving: a deriving declaration beside a deriving clause of the same class makes a second instance
-- (4.3.2); GHC 9.4.7 refuses it too.
module Main (main) where

data Colour = Red | Green deriving (Eq)

deriving instance Eq Colour

main :: IO ()
main = print (Red == Green)
