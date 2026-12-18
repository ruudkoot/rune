-- GeneralizedNewtypeDeriving: the newtype strategy derives for a newtype alone, and D is a data type; GHC 9.4.7
-- refuses it too ("GeneralizedNewtypeDeriving cannot be used on non-newtypes").
module Main (main) where

data D = D Int deriving newtype (Eq)

main :: IO ()
main = print (D 1 == D 1)
