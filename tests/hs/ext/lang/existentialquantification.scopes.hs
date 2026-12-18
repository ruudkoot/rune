-- ExistentialQuantification: a constructor's hidden types in scope over
-- what follows its pattern in `do`, a comprehension and a pattern guard;
-- `K {}`; a hidden variable that shadows the type's parameter; one the
-- fields do not mention; a context of several classes on one variable;
-- nested patterns and clauses that fall through to the next.
-- GHC 9.4.7 prints the same.
module Main where

data Obj = forall a. (Show a, Ord a) => Obj [a]

largest :: Obj -> String
largest (Obj []) = "empty"
largest (Obj xs) = show (maximum xs)

data Tagged t = forall t. Show t => Tagged t | Untagged

tagged :: Tagged Int -> String
tagged t = case t of
  Tagged x -> show x
  Untagged -> "untagged"

data Phantom = forall p. Phantom Int

unPhantom :: Phantom -> Int
unPhantom (Phantom n) = n

isObj :: Obj -> Bool
isObj Obj {} = True

data Wrap = forall a. Show a => Wrap (Maybe a)

firstShown :: [Wrap] -> String
firstShown ws = head ([show v | Wrap (Just v) <- ws] ++ ["none"])

guarded :: Wrap -> String
guarded w
  | Wrap (Just v) <- w, s <- show v, length s > 1 = "long " ++ s
  | Wrap Nothing <- w = "nothing"
  | otherwise = "short"

main :: IO ()
main = do
  Obj xs <- return (Obj "existential")
  putStrLn (show (length xs) ++ " " ++ show (minimum xs))
  mapM_ (putStrLn . largest) [Obj [3, 1, 2 :: Int], Obj ([] :: [Bool]), Obj ["b", "a"]]
  putStrLn (tagged (Tagged 'c') ++ " " ++ tagged (Tagged (Just ())) ++ " " ++ tagged Untagged)
  print (unPhantom (Phantom 7), isObj (Obj [()]))
  putStrLn (firstShown [Wrap (Nothing :: Maybe Int), Wrap (Just [1, 2 :: Int]), Wrap (Just 'z')])
  putStrLn (firstShown [Wrap (Nothing :: Maybe Int)])
  mapM_ (putStrLn . guarded) [Wrap (Just (10 :: Int)), Wrap (Just 'q'), Wrap (Nothing :: Maybe ())]
