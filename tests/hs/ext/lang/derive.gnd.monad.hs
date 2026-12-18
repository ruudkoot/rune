-- GeneralizedNewtypeDeriving's main use, mtl's shape without mtl: a newtype over a reader transformer of the
-- program's own derives Functor and Monad; both newtypes are given fewer arguments than their parameters, so Core
-- to Mid boxes them, and App's box is made transparent, its values its field's, so that the reader's dictionaries
-- cast whole are App's (D37, the lead's ruling on GND through a boxed newtype). GHC 9.4.7, given Applicative too
-- (its Monad's superclass, which Haskell 2010's has not), prints the same.
module Main (main) where

newtype ReaderT r m a = ReaderT { runReaderT :: r -> m a }

instance Functor m => Functor (ReaderT r m) where
  fmap f (ReaderT g) = ReaderT (\r -> fmap f (g r))

instance Monad m => Monad (ReaderT r m) where
  return x = ReaderT (\_ -> return x)
  ReaderT m >>= k = ReaderT (\r -> m r >>= \a -> runReaderT (k a) r)

ask :: Monad m => ReaderT r m r
ask = ReaderT return

lift :: m a -> ReaderT r m a
lift m = ReaderT (\_ -> m)

data Env = Env { depth :: Int, label :: String }

newtype App a = App (ReaderT Env IO a) deriving (Functor, Monad)

runApp :: App a -> Env -> IO a
runApp (App m) = runReaderT m

env :: App Env
env = App ask

say :: String -> App ()
say s = App (lift (putStrLn s))

walk :: Int -> App Int
walk 0 = do
  e <- env
  say (label e ++ " at the bottom")
  return (depth e)
walk n = do
  e <- env
  m <- walk (n - 1)
  return (m + n + depth e)

main :: IO ()
main = do
  r <- runApp (walk 1000) (Env 2 "app")
  print r
  xs <- runApp (fmap (map (* 2)) (mapM (\i -> fmap (+ i) (return i)) [1, 2, 3])) (Env 0 "")
  print xs
