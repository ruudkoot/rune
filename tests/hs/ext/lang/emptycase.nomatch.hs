-- EmptyCase: a `case` of no alternatives over a type that has constructors
-- forces its scrutinee, then fails to match. GHC 9.4.7 fails the same way
-- ("Non-exhaustive patterns in case").
module Main (main) where

newtype Age = Age Int

older :: Age -> Bool
older a = case a of {}

main :: IO ()
main = do
  print (length [older (Age 1), older undefined])
  print (older (Age 30))
