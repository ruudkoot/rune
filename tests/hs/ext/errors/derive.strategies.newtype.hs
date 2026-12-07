-- DerivingStrategies: the newtype strategy is GeneralizedNewtypeDeriving's, which rhc does not have yet; GHC 9.4.7
-- refuses it too without GeneralizedNewtypeDeriving.
module Main (main) where

newtype Age = Age Int deriving newtype (Eq)

main :: IO ()
main = print (Age 1 == Age 2)
