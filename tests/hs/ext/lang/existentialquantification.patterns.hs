-- ExistentialQuantification under M19f's patterns (M25): an existential
-- constructor taken apart under a bang pattern and as a view's result, in
-- a function's clause, a lambda and a case's alternative, and a view whose
-- expression names a variable of a hidden type that a pattern to its left
-- binds. Output: GHC 9.4.7's.
module Main (main) where

data Showable = forall a. Show a => MkShowable a

data Pair = forall a. (Show a, Eq a) => Pair a a

wrap :: Int -> Showable
wrap n = if even n then MkShowable n else MkShowable (show n)

bang :: Showable -> String
bang !(MkShowable x) = show x

viewed :: Int -> String
viewed (wrap -> MkShowable x) = show x

same :: Pair -> Bool
same !(Pair x y) = x == y

-- the view's expression names x, of the type Pair hides
both :: Pair -> Showable -> String
both (Pair x _) ((\s -> case s of MkShowable z -> show z ++ " " ++ show x) -> r) = r

main :: IO ()
main = do
  mapM_ (putStrLn . bang . wrap) [1, 2]
  mapM_ (putStrLn . viewed) [3, 4]
  putStrLn ((\ !(Pair a b) -> show a ++ show b) (Pair 'p' 'q'))
  putStrLn (case 5 of (wrap -> MkShowable v) -> show v)
  print (same (Pair True True), same (Pair "a" "b"))
  putStrLn (both (Pair (1 :: Int) 2) (MkShowable [()]))
