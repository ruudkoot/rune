{-# LANGUAGE Haskell2010, FunctionalDependencies, FlexibleInstances, FlexibleContexts, UndecidableInstances #-}
-- The haskell2010 roadmap's M23: functional dependencies, HsLint's
-- improvement by Sulzmann et al. 2007's rules (Fig. 2) against the
-- checker's (Jones 2000, 6.2-6.4)
module Main (main) where

-- a method whose type names `c` alone: `e` determined (6.3)
class Collection c e | c -> e where
  empty :: c
  insert :: e -> c -> c
  toL :: c -> [e]

instance Collection [a] a where
  empty = []
  insert = (:)
  toL = id

-- improvement between two wanted predicates: `e` of both uses one
pair x y = insert x (insert y empty)

-- from the signature's context: `insert`'s and `empty`'s `e` the given's
fromList :: Collection c e => [e] -> c
fromList = foldr insert empty

-- from an instance: the element type Char
chars = toL (pair 'a' 'b' :: [Char])

class Monad m => MonadState s m | m -> s where
  get :: m s
  put :: s -> m ()

newtype State s a = State (s -> (a, s))

runState :: State s a -> s -> (a, s)
runState (State f) = f

instance Monad (State s) where
  return a = State (\s -> (a, s))
  State g >>= f = State (\s -> let (a, s') = g s in runState (f a) s')

instance MonadState s (State s) where
  get = State (\s -> (s, s))
  put s = State (\_ -> ((), s))

newtype ReaderT r m a = ReaderT (r -> m a)

runReaderT :: ReaderT r m a -> r -> m a
runReaderT (ReaderT f) = f

instance Monad m => Monad (ReaderT r m) where
  return a = ReaderT (\_ -> return a)
  ReaderT g >>= f = ReaderT (\r -> g r >>= \a -> runReaderT (f a) r)

-- a lifting instance: its determined `s` is the context's (Def. 14)
instance MonadState s m => MonadState s (ReaderT r m) where
  get = ReaderT (\_ -> get)
  put s = ReaderT (\_ -> put s)

-- a local binding whose state type the outer one fixes (6.4)
tick :: State Int Int
tick = step
  where
    step = do
      n <- get
      put (n + 1)
      return n

-- unsigned: the predicates' `s` one (6.2), generalised with `m`
swap k = do
  a <- get
  put (k a)
  b <- get
  return (a, b)

-- an instance whose context names a variable its head does not, which
-- the context's dependency determines (a class without dependencies)
class Named a where
  named :: a -> String

instance (Collection c e, Show e) => Named (Box c) where
  named (Box c) = concatMap show (toL c)

newtype Box c = Box c

main :: IO ()
main = do
  print (toL (fromList [1, 2, 3 :: Int] :: [Int]))
  putStrLn chars
  print (runState tick 41)
  print (runState (runReaderT (swap (* 2)) 'r') (5 :: Int))
  putStrLn (named (Box "xyz"))
