-- RankNTypes with ExistentialQuantification (the haskell2010 roadmap's
-- M26 over M25): constructors that hide a type and have a field of a
-- polytype, built and taken apart by `case`, a clause, a lambda and a
-- pattern guard; in `W` the hidden `c` stands first only under the
-- field's `forall`, so that Core's order of the hidden types is not the
-- `forall`'s
module Main where

data T = forall a. Show a => MkT (forall b. b -> a) a

data U = forall a. MkU (forall b. [b] -> [a]) [a] (a -> String)

data W = forall a c. MkW (forall b. b -> c) a (a -> c) (c -> String)

useT :: T -> String
useT (MkT f x) = show (f 'c') ++ " " ++ show (f True) ++ " " ++ show x

useU :: U -> String
useU u = case u of
  MkU g xs sh -> concatMap sh (g "ab" ++ g [()] ++ xs)

useW :: W -> String
useW = \w -> case w of MkW k a h sh -> sh (k ()) ++ "/" ++ sh (k "q") ++ "/" ++ sh (h a)

guarded :: W -> String
guarded w
  | MkW k _ _ sh <- w = sh (k (Just 'z'))
  | otherwise = "none"

main :: IO ()
main = do
  putStrLn (useT (MkT (const (42 :: Int)) 7))
  putStrLn (useT (MkT (\_ -> "s") "t"))
  putStrLn (useU (MkU (\bs -> map (const 'x') bs) "yz" (: [])))
  putStrLn (useW (MkW (const (3 :: Int)) True (\b -> if b then 1 else 0) show))
  putStrLn (guarded (MkW (const 'k') () (const 'u') (: "!")))
  case MkT (const False) True of
    MkT h y -> print (show (h ()) ++ show y)
