-- RankNTypes: a function's parameter of a polytype, written in its
-- signature, used at several types in its body (arguments checked against
-- polytypes, with and without a context, simplified subsumption); a
-- constructor's field of a polytype; a lambda and a variable of the top
-- level as such arguments. GHC 9.4.7 prints the same.
module Main (main) where

both :: (forall a. a -> a) -> (Int, Bool)
both f = (f 1, f True)

showBoth :: (forall a. Show a => a -> String) -> Int -> Bool -> String
showBoth sh n b = sh n ++ " " ++ sh b

applyList :: (forall a. [a] -> [a]) -> ([Int], String) -> ([Int], String)
applyList g (xs, s) = (g xs, g s)

data Id = MkId (forall a. a -> a)

useId :: Id -> (Char, Int)
useId (MkId f) = (f 'x', f 3)

twice :: (forall a. a -> a) -> Int -> Int
twice f n = f (f n)

-- a polymorphic argument passed on
passOn :: (forall a. [a] -> Int) -> ([Bool], String) -> Int
passOn f p = count f p
  where
    count :: (forall a. [a] -> Int) -> ([Bool], String) -> Int
    count g (xs, s) = g xs + g s

main :: IO ()
main = do
  print (both id)
  putStrLn (showBoth (\x -> "<" ++ show x ++ ">") 7 False)
  putStrLn (showBoth show 8 True)
  print (applyList reverse ([1, 2, 3], "abc"))
  print (applyList (take 2) ([5, 6, 7], "xyz"))
  print (useId (MkId id))
  print (useId (MkId (\x -> x)))
  print (twice id 9)
  print (passOn length ([True, False], "abc"))
