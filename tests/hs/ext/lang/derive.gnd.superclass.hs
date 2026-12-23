-- GeneralizedNewtypeDeriving, classes with superclasses: the methods are the field's instance's, the superclasses'
-- dictionaries the newtype's own instances, never the field's (D37): a hand-written Eq under a derived Ord, a
-- hand-written Show under a class of the program's own, by a clause and by a declaration, its method with a type
-- variable and a context of its own; a derived context, whose superclass's instance has one; a derived monad over a
-- hand-written applicative of the program's own; and an instance that is recursive. GHC 9.4.7 prints the same.
module Main (main) where

newtype Mod10 = Mod10 Int deriving newtype Ord

instance Eq Mod10 where
  Mod10 a == Mod10 b = a `mod` 10 == b `mod` 10

-- Eq as Ord's superclass
same :: Ord a => a -> a -> Bool
same x y = x == y

class Show a => Pretty a where
  pretty :: a -> String
  pretty x = "<" ++ show x ++ ">"
  labelled :: Show b => b -> a -> String
  labelled l x = show l ++ " " ++ pretty x

instance Pretty Int

newtype Score = Score Int deriving newtype Pretty

instance Show Score where
  show (Score n) = "Score " ++ show n

newtype Rank = Rank Int

instance Show Rank where
  show (Rank n) = "Rank " ++ show n

deriving newtype instance Pretty Rank

all3 :: Pretty a => a -> String
all3 x = show x ++ " " ++ pretty x ++ " " ++ labelled True x

newtype Box a = Box a deriving newtype Ord

instance Eq a => Eq (Box a) where
  Box _ == Box _ = True

class Fmap f where
  fmp :: (a -> b) -> f a -> f b

class Fmap f => App f where
  pur :: a -> f a
  ap :: f (a -> b) -> f a -> f b

class App m => Mon m where
  bnd :: m a -> (a -> m b) -> m b

-- a state of one number, which pur leaves as it is
newtype Counter a = Counter (Int -> (a, Int))

run :: Counter a -> (a, Int)
run (Counter f) = f 0

instance Fmap Counter where
  fmp f (Counter g) = Counter (\n -> let (a, m) = g n in (f a, m))

instance App Counter where
  pur a = Counter (\n -> (a, n))
  ap (Counter f) (Counter g) = Counter (\n -> let (h, m) = f n
                                                  (a, k) = g m
                                              in (h a, k))

instance Mon Counter where
  bnd (Counter g) f = Counter (\n -> let (a, m) = g n
                                         Counter h = f a
                                     in h m)

-- its applicative is written by hand, and its pur counts
newtype Logged a = Logged (Counter a) deriving newtype Mon

unLogged :: Logged a -> Counter a
unLogged (Logged c) = c

instance Fmap Logged where
  fmp f (Logged c) = Logged (fmp f c)

instance App Logged where
  pur a = Logged (Counter (\n -> (a, n + 100)))
  ap (Logged f) (Logged g) = Logged (ap f g)

step :: Mon m => m Int
step = bnd (pur 1) (\x -> ap (fmp (+) (pur x)) (pur 2))

newtype Rose = Rose [Rose] deriving newtype (Eq, Ord)

main :: IO ()
main = do
  print (Mod10 3 == Mod10 13, same (Mod10 3) (Mod10 13))
  putStrLn (all3 (Score 3))
  putStrLn (all3 (Rank 7))
  print (same (Box (1 :: Int)) (Box 2), Box (1 :: Int) < Box 2)
  print (run (unLogged step), run step)
  print (compare (Rose [Rose []]) (Rose []), same (Rose []) (Rose []))
