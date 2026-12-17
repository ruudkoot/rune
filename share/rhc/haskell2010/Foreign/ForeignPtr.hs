-- Module Foreign.ForeignPtr, chapter 29 of the Haskell 2010 Report, which
-- prints no code for it: base 4.3's portable code (the instances,
-- newForeignPtr, withForeignPtr, newForeignPtrEnv and the four that
-- allocate), and rhc's ForeignPtr and its finalizers (the haskell2010
-- roadmap's M16, D30's B), as provenance.tsv says. A modified version of
-- the Report and of base, which does not define Haskell 2010: LICENSE says
-- what was changed.
--
-- A ForeignPtr is an address and a cell of its finalizers, which
-- castForeignPtr shares. rhc's collector runs no finalizer (D30): a
-- ForeignPtr's finalizers run when finalizeForeignPtr is called on it, or
-- else when the program ends, after main returns or raises, or at exitWith
-- (PreludeRuntime2010's rtExit), each once; a ForeignPtr's the newest
-- first, as base runs them, and of the ForeignPtrs the newest first. One
-- that raises does not stop the rest: finalizeForeignPtr raises again the
-- first a finalizer raised, after the rest have run, and the end of the
-- program drops it. touchForeignPtr has nothing to keep alive and does
-- nothing; a ForeignPtr's address is valid until its finalizers run.

module Foreign.ForeignPtr (
    ForeignPtr, FinalizerPtr, FinalizerEnvPtr,
    newForeignPtr, newForeignPtr_, addForeignPtrFinalizer,
    newForeignPtrEnv, addForeignPtrFinalizerEnv,
    withForeignPtr, finalizeForeignPtr,
    unsafeForeignPtrToPtr, touchForeignPtr, castForeignPtr,
    mallocForeignPtr, mallocForeignPtrBytes, mallocForeignPtrArray, mallocForeignPtrArray0
  ) where

import PreludeRuntime (Ref, ref_new, ref_get, ref_set, unsafe_perform_io)
import PreludeRuntime2010 (rtCatchAll, rtOnExit)
import Foreign.Ptr (Ptr, FunPtr, castPtr)
import Foreign.Storable (Storable(sizeOf))
import Foreign.Marshal.Alloc (malloc, mallocBytes, finalizerFree)

-- ---- 29.1, the type and its finalizers ----

data ForeignPtr a = ForeignPtr (Ptr a) (Ref Cell)

-- a ForeignPtr's finalizers, the newest first, and its number in the
-- table of those the end of the program finalizes, 0 where it is in none
data Cell = Cell Int [IO ()]

type FinalizerPtr a        = FunPtr (Ptr a -> IO ())
type FinalizerEnvPtr env a = FunPtr (Ptr env -> Ptr a -> IO ())

-- a finalizer called, C's function at its address
foreign import ccall "dynamic" callFinalizer    :: FunPtr (Ptr a -> IO ()) -> Ptr a -> IO ()
foreign import ccall "dynamic" callFinalizerEnv :: FunPtr (Ptr env -> Ptr a -> IO ()) -> Ptr env -> Ptr a -> IO ()

-- base's, by the address (base-4.3.1.0 Foreign/ForeignPtr.hs, its branch
-- for compilers other than GHC and nhc98)
instance Eq (ForeignPtr a) where
    p == q  =  unsafeForeignPtrToPtr p == unsafeForeignPtrToPtr q

instance Ord (ForeignPtr a) where
    compare p q  =  compare (unsafeForeignPtrToPtr p) (unsafeForeignPtrToPtr q)

instance Show (ForeignPtr a) where
    showsPrec p f = showsPrec p (unsafeForeignPtrToPtr f)

-- ---- the end of the program's table: the cells with finalizers, by their
-- numbers, the newest first; the next number; and whether atExit is in
-- PreludeRuntime2010's list (rtOnExit) and not yet begun ----

data Table = Table [(Int, Ref Cell)] Int Bool

table :: Ref Table
table = unsafe_perform_io (ref_new (Table [] 1 False))

-- a cell entered in the table, its number
enter :: Ref Cell -> IO Int
enter r = do
    Table cells next on <- ref_get table
    if on then return () else rtOnExit atExit
    ref_set table (Table ((next, r) : cells) (next + 1) True)
    return next

-- the cell of a number taken out of the table
leave :: Int -> IO ()
leave k = do
    Table cells next on <- ref_get table
    ref_set table (Table (filter (\(n, _) -> n /= k) cells) next on)

-- the end of the program: each cell's finalizers, the newest cell first;
-- a cell is emptied and taken out before its finalizers run, and one a
-- finalizer enters is run too
atExit :: IO ()
atExit = do
    Table cells next _ <- ref_get table
    ref_set table (Table cells next False)
    finalizeAll

finalizeAll :: IO ()
finalizeAll = do
    Table cells next on <- ref_get table
    case cells of
      [] -> return ()
      (_, r) : rest -> do
        ref_set table (Table rest next on)
        Cell _ fs <- ref_get r
        ref_set r (Cell 0 [])
        rtCatchAll (runAll fs) (\_ -> return ())
        finalizeAll

-- each finalizer run in turn, even where one raises; the first exception
-- raised again once the rest have run
runAll :: [IO ()] -> IO ()
runAll []       = return ()
runAll (f : fs) = rtCatchAll f (\e -> runAll fs >> ioError e) >> runAll fs

-- a finalizer added to a cell, the newest
addFinalizer :: Ref Cell -> IO () -> IO ()
addFinalizer r f = do
    Cell k fs <- ref_get r
    k' <- if k == 0 then enter r else return k
    ref_set r (Cell k' (f : fs))

-- ---- 29.1.1 ----

-- base's
newForeignPtr :: FinalizerPtr a -> Ptr a -> IO (ForeignPtr a)
newForeignPtr finalizer p
  = do fObj <- newForeignPtr_ p
       addForeignPtrFinalizer finalizer fObj
       return fObj

newForeignPtr_ :: Ptr a -> IO (ForeignPtr a)
newForeignPtr_ p = ref_new (Cell 0 []) >>= \r -> return (ForeignPtr p r)

addForeignPtrFinalizer :: FinalizerPtr a -> ForeignPtr a -> IO ()
addForeignPtrFinalizer fin (ForeignPtr p r) = addFinalizer r (callFinalizer fin p)

-- base's
newForeignPtrEnv :: FinalizerEnvPtr env a -> Ptr env -> Ptr a -> IO (ForeignPtr a)
newForeignPtrEnv finalizer env p
  = do fObj <- newForeignPtr_ p
       addForeignPtrFinalizerEnv finalizer env fObj
       return fObj

addForeignPtrFinalizerEnv :: FinalizerEnvPtr env a -> Ptr env -> ForeignPtr a -> IO ()
addForeignPtrFinalizerEnv fin env (ForeignPtr p r) = addFinalizer r (callFinalizerEnv fin env p)

-- base's
withForeignPtr :: ForeignPtr a -> (Ptr a -> IO b) -> IO b
withForeignPtr fo io
  = do r <- io (unsafeForeignPtrToPtr fo)
       touchForeignPtr fo
       return r

-- the finalizers run now, and not again: the cell emptied and taken out
-- of the table before they run
finalizeForeignPtr :: ForeignPtr a -> IO ()
finalizeForeignPtr (ForeignPtr _ r) = do
    Cell k fs <- ref_get r
    ref_set r (Cell 0 [])
    if k == 0 then return () else leave k
    runAll fs

-- ---- 29.1.2 ----

unsafeForeignPtrToPtr :: ForeignPtr a -> Ptr a
unsafeForeignPtrToPtr (ForeignPtr p _) = p

touchForeignPtr :: ForeignPtr a -> IO ()
touchForeignPtr _ = return ()

castForeignPtr :: ForeignPtr a -> ForeignPtr b
castForeignPtr (ForeignPtr p r) = ForeignPtr (castPtr p) r

-- ---- 29.1.3, base's: C's malloc, and free its finalizer ----

mallocForeignPtr :: Storable a => IO (ForeignPtr a)
mallocForeignPtr = do
  r <- malloc
  newForeignPtr finalizerFree r

mallocForeignPtrBytes :: Int -> IO (ForeignPtr a)
mallocForeignPtrBytes n = do
  r <- mallocBytes n
  newForeignPtr finalizerFree r

mallocForeignPtrArray :: Storable a => Int -> IO (ForeignPtr a)
mallocForeignPtrArray  = doMalloc undefined
  where
    doMalloc            :: Storable b => b -> Int -> IO (ForeignPtr b)
    doMalloc dummy size  = mallocForeignPtrBytes (size * sizeOf dummy)

mallocForeignPtrArray0      :: Storable a => Int -> IO (ForeignPtr a)
mallocForeignPtrArray0 size  = mallocForeignPtrArray (size + 1)
