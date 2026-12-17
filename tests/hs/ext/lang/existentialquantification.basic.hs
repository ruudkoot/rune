-- ExistentialQuantification: a constructor that hides types, its context
-- on them, taken apart by `case`, a function's clauses and a lambda; a
-- type the constructor hides used only through its context.
-- GHC 9.4.7 prints the same.
module Main where

data Showable = forall a. Show a => MkShowable a

instance Show Showable where
  show (MkShowable a) = show a

data Box b = forall a. MkBox (a -> b) a

open :: Box b -> b
open (MkBox f x) = f x

data Counter = forall s. MkCounter s (s -> s) (s -> Int)

run :: Int -> Counter -> Int
run n c = case c of
  MkCounter s step out -> out (iterate step s !! n)

data Pair = forall a b. (Eq a, Show b) => MkPair a a b

describe :: Pair -> String
describe (MkPair x y lbl)
  | x == y = show lbl ++ ": same"
  | otherwise = show lbl ++ ": different"

data Shape = forall a. (Show a) => Shape String a | Plain Int

shapes :: [Shape]
shapes = [Shape "circle" (1.5 :: Double), Plain 3, Shape "label" "x"]

render :: Shape -> String
render (Shape name v) = name ++ "=" ++ show v
render (Plain n) = "plain " ++ show n

main :: IO ()
main = do
  print [MkShowable (1 :: Int), MkShowable "two", MkShowable (Just True)]
  print (map MkShowable [3, 4 :: Integer])
  print (open (MkBox length "hello"), open (MkBox not False))
  print (run 5 (MkCounter (0 :: Int) (+ 2) id), run 3 (MkCounter "" ('x' :) length))
  putStrLn (describe (MkPair 'a' 'a' (1 :: Int)))
  putStrLn (describe (MkPair [1, 2 :: Int] [2] "list"))
  mapM_ (putStrLn . render) shapes
  print (map (\(MkShowable v) -> length (show v)) [MkShowable (), MkShowable [LT, GT]])
