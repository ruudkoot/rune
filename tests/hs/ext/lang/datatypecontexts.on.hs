-- DatatypeContexts on, as in both editions (4.2.1; E5's P18 probe): a
-- context on `data` and `newtype`, which NoDatatypeContexts refuses
-- (nodatatypecontexts.data in tests/hs/ext/errors).
-- GHC 9.4.7 prints the same.
module Main (main) where

data Eq a => Set a = Set [a]
newtype Ord a => Box a = Box a

member :: Eq a => a -> Set a -> Bool
member x (Set xs) = x `elem` xs

main :: IO ()
main = case Box 'q' of
  Box c -> print (member (3 :: Int) (Set [1, 2, 3]), c)
