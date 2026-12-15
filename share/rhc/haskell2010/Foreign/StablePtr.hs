-- Module Foreign.StablePtr, chapter 36 of the Haskell 2010 Report, which
-- prints no code for it: rhc's (the haskell2010 roadmap's M16, D30), as
-- provenance.tsv says. A modified version of the Report, which does not
-- define Haskell 2010: LICENSE says what was changed.
--
-- A StablePtr is the number of a slot of a table of values in Haskell, a
-- Word64 as a Ptr's address is; castStablePtrToPtr gives an address of
-- the same bits, which C keeps and gives back, and castPtrToStablePtr
-- takes it back. Slot 0 holds nothing, so that no StablePtr is nullPtr's;
-- a slot freed is used again, the table doubled where none is free. A
-- value is held unevaluated, in a box at ()'s type, which Core's
-- stable_cast gives back at its own. deRefStablePtr and freeStablePtr of a
-- number the table does not hold, one freed among them, raise an IOError,
-- where 36.1 leaves them undefined.

module Foreign.StablePtr (
    StablePtr, newStablePtr, deRefStablePtr, freeStablePtr,
    castStablePtrToPtr, castPtrToStablePtr
  ) where

import PreludeBuiltin (primElided)    -- the reader's binding of a primitive (src/rhc/library.sml, I5 to I7)
import PreludeRuntime (Ref, Arr, ref_new, ref_get, ref_set, arr_new, arr_read, arr_set, unsafe_perform_io,
                       IOErrorKind(IllegalOperation), primMakeIOError)
import PreludeRuntime2010 (Ptr(Ptr), word64_from_int, word64_to_int, word64_lt)
import Data.Word (Word64)

-- 36.1: the number of a slot, 8.4.2's basic foreign type StablePtr a,
-- passed as an address (HsForeign's Pointer)
newtype StablePtr a = StablePtr Word64

instance Eq (StablePtr a) where
    StablePtr a == StablePtr b  =  a == b

-- Core's primitive (CorePrim): a value as one of another type, unchanged
stable_cast :: a -> b

-- a value, unevaluated, of a type the table does not know
data Box a = Box a

-- the table: its slots, as many as its size, the next never used, and
-- those freed
data Table = Table (Arr (Maybe (Box ()))) Int Int [Int]

table :: Ref Table
table = unsafe_perform_io (arr_new 16 Nothing >>= \slots -> ref_new (Table slots 16 1 []))

newStablePtr :: a -> IO (StablePtr a)
newStablePtr x = do
    Table slots size next free <- ref_get table
    let held = Just (stable_cast (Box x))
        give i = return (StablePtr (word64_from_int i))
    case free of
      i : rest -> arr_set slots i held >> ref_set table (Table slots size next rest) >> give i
      [] | next < size -> arr_set slots next held >> ref_set table (Table slots size (next + 1) []) >> give next
         | otherwise -> do
             bigger <- arr_new (2 * size) Nothing
             mapM_ (\i -> arr_read slots i >>= arr_set bigger i) [1 .. size - 1]
             ref_set table (Table bigger (2 * size) next [])
             newStablePtr x

deRefStablePtr :: StablePtr a -> IO a
deRefStablePtr p = slot "deRefStablePtr" p >>= \(_, b) -> case stable_cast b of Box x -> return x

freeStablePtr :: StablePtr a -> IO ()
freeStablePtr p = do
    (i, _) <- slot "freeStablePtr" p
    Table slots size next free <- ref_get table
    arr_set slots i Nothing
    ref_set table (Table slots size next (i : free))

-- the slot of a StablePtr and its box, or an IOError where the table does
-- not hold it
slot :: String -> StablePtr a -> IO (Int, Box ())
slot what (StablePtr w) = do
    Table slots _ next _ <- ref_get table
    if word64_lt w (word64_from_int 1) || not (word64_lt w (word64_from_int next)) then none
      else let i = word64_to_int w
           in arr_read slots i >>= \held -> case held of
                                              Just b  -> return (i, b)
                                              Nothing -> none
  where
    none = ioError (primMakeIOError IllegalOperation (what ++ ": a stable pointer the table does not hold") Nothing Nothing)

castStablePtrToPtr :: StablePtr a -> Ptr ()
castStablePtrToPtr (StablePtr w) = Ptr w

castPtrToStablePtr :: Ptr () -> StablePtr a
castPtrToStablePtr (Ptr w) = StablePtr w
