-- RankNTypes: a type synonym whose right side is a polytype, as a
-- parameter's, a result's and a field's type, its variables fresh at each
-- use (GHC's tc158, tc160 and tc203 are of this form), and a synonym of a
-- type with a context in it (T3692's). GHC 9.4.7 prints the same.
module Main (main) where

type Id = forall a. a -> a
type Shower = forall a. Show a => a -> String
type Lift f = forall a. a -> f a

pair :: Id -> (Int, Char)
pair f = (f 1, f 'c')

both :: Shower -> String
both sh = sh True ++ sh [1, 2 :: Int]

-- a synonym of a polytype in a result
idOf :: Int -> Id
idOf _ = id

-- a synonym given another synonym's polytype
liftBoth :: Lift Maybe -> (Maybe Int, Maybe Char)
liftBoth l = (l 1, l 'z')

-- a synonym with a nested polytype, used inside itself
type Nest = forall a. a -> Id
nest :: Nest
nest _ = id

data Box = Box { unBox :: Id, name :: String }

main :: IO ()
main = do
  print (pair id)
  putStrLn (both show)
  print (idOf 3 'q', idOf 4 False)
  print (liftBoth Just)
  print (nest () 'n', nest 'x' (7 :: Int))
  let b = Box { unBox = id, name = "box" }
  print (unBox b 'q', unBox b (7 :: Int), name b)
