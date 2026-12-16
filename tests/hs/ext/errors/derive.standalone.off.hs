-- Without StandaloneDeriving a module has no deriving declaration (5, 4.3.3).
module Main (main) where

data Colour = Red | Green

deriving instance Eq Colour

main :: IO ()
main = print (Red == Green)
