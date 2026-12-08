-- GeneralizedNewtypeDeriving of classes of several parameters (MultiParamTypeClasses): a deriving clause gives the
-- class its types before the newtype's, `deriving (C [a])` with a variable of its own (GHC's tcrun031), and
-- `deriving (MonadState Int)` of a class with a functional dependency, over a state monad whose Monad is derived too;
-- each instance the representation's at the same types, cast whole (D37). GHC 9.4.7, given the Functor and
-- Applicative instances its Monad needs, prints the same.
module Main (main) where

class C a b where
  op :: a -> b -> b

instance C [a] Char where
  op [] x = x
  op _ _ = 'z'

newtype T = T Char deriving (Show, C [a])

class Monad m => MonadState s m | m -> s where
  get :: m s
  put :: s -> m ()

newtype State s a = State (s -> (a, s))

runState :: State s a -> s -> (a, s)
runState (State f) = f

instance Monad (State s) where
  return a = State (\s -> (a, s))
  State m >>= k = State (\s -> let (a, s') = m s in runState (k a) s')

instance MonadState s (State s) where
  get = State (\s -> (s, s))
  put s = State (\_ -> ((), s))

newtype Counter a = Counter (State Int a) deriving (Monad, MonadState Int)

runCounter :: Counter a -> Int -> (a, Int)
runCounter (Counter m) = runState m

tick :: Counter Int
tick = do
  n <- get
  put (n + 1)
  return n

main :: IO ()
main = do
  print (op [] 'x')
  print (op [] (T 'y'))
  print (op "ab" (T 'y'))
  print (runCounter (tick >> tick >> tick) 10)
  print (runCounter (mapM (const tick) "abcd") 0)
