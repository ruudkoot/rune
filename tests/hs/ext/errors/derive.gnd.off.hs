-- Without GeneralizedNewtypeDeriving Num is no class rhc derives for a newtype (the hint that names it is
-- hs/language's hint2010-gnd); GHC 9.4.7 refuses it too ("Perhaps you intended to use GeneralizedNewtypeDeriving").
module Main (main) where

newtype Age = Age Int deriving (Eq, Show, Num)

main :: IO ()
main = print (Age 1 + Age 2)
