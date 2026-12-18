{-# LANGUAGE Haskell2010, MultiParamTypeClasses, FunctionalDependencies, FlexibleInstances, FlexibleContexts,
             UndecidableInstances #-}
-- mtl's classes with functional dependencies, MonadRWS's three merged into
-- one full dependency, and their lifting instances, which break the
-- Coverage Condition under UndecidableInstances (the haskell2010
-- roadmap's M23, D35); the state's, the reader's and the log's types
-- found by improvement
module Main (main) where

class Log w where
  none :: w
  plus :: w -> w -> w

instance Log [a] where
  none = []
  plus = (++)

class Monad m => MonadState s m | m -> s where
  get :: m s
  put :: s -> m ()

class Monad m => MonadReader r m | m -> r where
  ask :: m r
  local :: (r -> r) -> m a -> m a

class (Log w, Monad m) => MonadWriter w m | m -> w where
  tell :: w -> m ()

class (MonadReader r m, MonadWriter w m, MonadState s m) => MonadRWS r w s m | m -> r, m -> w, m -> s

class MonadTrans t where
  lift :: Monad m => m a -> t m a

newtype Identity a = Identity { runIdentity :: a }

instance Monad Identity where
  return = Identity
  Identity a >>= f = f a

newtype StateT s m a = StateT { runStateT :: s -> m (a, s) }

instance Monad m => Monad (StateT s m) where
  return a = StateT (\s -> return (a, s))
  StateT g >>= f = StateT (\s -> g s >>= \(a, s') -> runStateT (f a) s')

instance MonadTrans (StateT s) where
  lift m = StateT (\s -> m >>= \a -> return (a, s))

newtype ReaderT r m a = ReaderT { runReaderT :: r -> m a }

instance Monad m => Monad (ReaderT r m) where
  return a = ReaderT (\_ -> return a)
  ReaderT g >>= f = ReaderT (\r -> g r >>= \a -> runReaderT (f a) r)

instance MonadTrans (ReaderT r) where
  lift m = ReaderT (\_ -> m)

newtype WriterT w m a = WriterT { runWriterT :: m (a, w) }

instance (Log w, Monad m) => Monad (WriterT w m) where
  return a = WriterT (return (a, none))
  WriterT g >>= f = WriterT (g >>= \(a, w) -> runWriterT (f a) >>= \(b, w') -> return (b, plus w w'))

instance Log w => MonadTrans (WriterT w) where
  lift m = WriterT (m >>= \a -> return (a, none))

newtype MaybeT m a = MaybeT { runMaybeT :: m (Maybe a) }

instance Monad m => Monad (MaybeT m) where
  return a = MaybeT (return (Just a))
  MaybeT g >>= f = MaybeT (g >>= maybe (return Nothing) (runMaybeT . f))

instance MonadTrans MaybeT where
  lift m = MaybeT (m >>= return . Just)

nothing :: Monad m => MaybeT m a
nothing = MaybeT (return Nothing)

newtype RWST r w s m a = RWST { runRWST :: r -> s -> m (a, s, w) }

instance (Log w, Monad m) => Monad (RWST r w s m) where
  return a = RWST (\_ s -> return (a, s, none))
  RWST g >>= f = RWST (\r s -> g r s >>= \(a, s', w) -> runRWST (f a) r s' >>= \(b, s'', w') -> return (b, s'', plus w w'))

-- the instances at each transformer's own
instance Monad m => MonadState s (StateT s m) where
  get = StateT (\s -> return (s, s))
  put s = StateT (\_ -> return ((), s))

instance Monad m => MonadReader r (ReaderT r m) where
  ask = ReaderT return
  local f m = ReaderT (runReaderT m . f)

instance (Log w, Monad m) => MonadWriter w (WriterT w m) where
  tell w = WriterT (return ((), w))

instance (Log w, Monad m) => MonadState s (RWST r w s m) where
  get = RWST (\_ s -> return (s, s, none))
  put s = RWST (\_ _ -> return ((), s, none))

instance (Log w, Monad m) => MonadReader r (RWST r w s m) where
  ask = RWST (\r s -> return (r, s, none))
  local f m = RWST (\r s -> runRWST m (f r) s)

instance (Log w, Monad m) => MonadWriter w (RWST r w s m) where
  tell w = RWST (\_ s -> return ((), s, w))

instance (Log w, Monad m) => MonadRWS r w s (RWST r w s m)

-- the lifting instances: the determined type is not the head's
-- determining one's (UndecidableInstances)
instance MonadState s m => MonadState s (ReaderT r m) where
  get = lift get
  put = lift . put

instance (Log w, MonadState s m) => MonadState s (WriterT w m) where
  get = lift get
  put = lift . put

instance MonadState s m => MonadState s (MaybeT m) where
  get = lift get
  put = lift . put

instance MonadReader r m => MonadReader r (StateT s m) where
  ask = lift ask
  local f m = StateT (\s -> local f (runStateT m s))

instance MonadReader r m => MonadReader r (MaybeT m) where
  ask = lift ask
  local f m = MaybeT (local f (runMaybeT m))

instance MonadWriter w m => MonadWriter w (StateT s m) where
  tell = lift . tell

instance MonadWriter w m => MonadWriter w (ReaderT r m) where
  tell = lift . tell

instance MonadWriter w m => MonadWriter w (MaybeT m) where
  tell = lift . tell

instance MonadRWS r w s m => MonadRWS r w s (MaybeT m)

-- the state's type, Int, by improvement from the instance at StateT Int
counter :: StateT Int Identity String
counter = do
  n <- get
  put (n + 1)
  m <- get
  return (show n ++ " then " ++ show m)

-- through the lifting instance at ReaderT, then StateT's
both :: ReaderT Int (StateT Int Identity) Int
both = do
  r <- ask
  s <- get
  put (s + r)
  return (r * s)

-- every class of MonadRWS from its one context
step :: MonadRWS String [String] Int m => m ()
step = do
  r <- ask
  s <- get
  tell [r ++ ":" ++ show s]
  put (s + 1)

-- unsigned: its predicates' improvement from one another (m -> s)
twice k = do
  a <- get
  put (k a)
  b <- get
  put (k b)
  return (a == b)

-- through MaybeT's lifting instances, MonadRWS among them
guarded :: Int -> MaybeT (RWST String [String] Int Identity) Int
guarded limit = do
  step
  step
  s <- get
  if s > limit then nothing else local (++ "!") step
  t <- get
  return (s + t)

whole :: RWST String [String] Int Identity Bool
whole = do
  step
  e <- local (map succ) ask
  tell [e]
  twice (* 2)

main :: IO ()
main = do
  putStrLn (fst (runIdentity (runStateT counter 41)))
  print (runIdentity (runStateT (runReaderT both 3) 4))
  let (b, s, w) = runIdentity (runRWST whole "rws" 5)
  print (b, s, w)
  let (r1, s1, w1) = runIdentity (runRWST (runMaybeT (guarded 10)) "m" 1)
  print (r1, s1, w1)
  let (r2, s2, w2) = runIdentity (runRWST (runMaybeT (guarded 1)) "m" 1)
  print (r2, s2, w2)
  print (fst (runIdentity (runStateT (twice succ) 'x')))
