-- rows: lib.foreignmarshal.export.unsafelocalstate lib.foreignmarshalarray.export.allocaarray lib.foreignmarshalarray.export.allocaarray0 lib.foreignmarshalarray.export.mallocarray0 lib.foreignmarshalarray.export.reallocarray lib.foreignmarshalarray.export.reallocarray0 lib.foreignmarshalarray.export.peekarray lib.foreignmarshalarray.export.peekarray0 lib.foreignmarshalarray.export.pokearray lib.foreignmarshalarray.export.pokearray0 lib.foreignmarshalarray.export.newarray lib.foreignmarshalarray.export.newarray0 lib.foreignmarshalarray.export.witharray lib.foreignmarshalarray.export.witharray0 lib.foreignmarshalarray.export.witharraylen lib.foreignmarshalarray.export.witharraylen0 lib.foreignmarshalarray.export.copyarray lib.foreignmarshalarray.export.movearray lib.foreignmarshalarray.export.lengtharray0 lib.foreignmarshalarray.export.advanceptr lib.foreignmarshalerror.export.throwif lib.foreignmarshalerror.export.throwifneg lib.foreignmarshalerror.export.throwifnegu lib.foreignmarshalerror.export.throwifnull lib.foreignmarshalerror.export.throwifu lib.foreignmarshalerror.export.void lib.foreignmarshalutils.export.new lib.foreignmarshalutils.export.with lib.foreignmarshalutils.export.frombool lib.foreignmarshalutils.export.tobool lib.foreignmarshalutils.export.maybenew lib.foreignmarshalutils.export.maybepeek lib.foreignmarshalutils.export.maybewith lib.foreignmarshalutils.export.withmany lib.foreignmarshalutils.export.copybytes lib.foreignmarshalutils.export.movebytes
-- Report 2010 30, 32, 33 and 34: Foreign.Marshal.Array, Foreign.Marshal.Error and Foreign.Marshal.Utils export
-- what their export lists give, each name imported by name and used at its type, and Foreign.Marshal exports
-- unsafeLocalState with the names of the four modules it re-exports.
module Main (main) where

import Data.Int (Int16)
import Foreign.Ptr (Ptr, nullPtr)
import Foreign.Marshal.Array (mallocArray, mallocArray0, allocaArray, allocaArray0, reallocArray, reallocArray0,
                              peekArray, peekArray0, pokeArray, pokeArray0, newArray, newArray0,
                              withArray, withArray0, withArrayLen, withArrayLen0,
                              copyArray, moveArray, lengthArray0, advancePtr)
import Foreign.Marshal.Error (throwIf, throwIf_, throwIfNeg, throwIfNeg_, throwIfNull, void)
import Foreign.Marshal.Utils (with, new, fromBool, toBool, maybeNew, maybeWith, maybePeek, withMany,
                              copyBytes, moveBytes)
import Foreign.Marshal (unsafeLocalState)
import qualified Foreign.Marshal as M

allocs :: (IO (Ptr Int16), IO (Ptr Int16), IO Int, IO Int, IO (Ptr Int16), IO (Ptr Int16))
allocs = (mallocArray 2, mallocArray0 2, allocaArray 2 (\p -> return (const 0 (p :: Ptr Int16))),
          allocaArray0 2 (\p -> return (const 0 (p :: Ptr Int16))), reallocArray nullPtr 2, reallocArray0 nullPtr 2)

marshals :: Ptr Int16 -> (IO [Int16], IO [Int16], IO (), IO ())
marshals p = (peekArray 2 p, peekArray0 0 p, pokeArray p [1, 2], pokeArray0 0 p [1, 2])

combined :: (IO (Ptr Int16), IO (Ptr Int16), IO Int, IO Int, IO Int, IO Int)
combined = (newArray [1], newArray0 0 [1], withArray [1 :: Int16] (const (return 0)),
            withArray0 0 [1 :: Int16] (const (return 0)), withArrayLen [1 :: Int16] (\n _ -> return n),
            withArrayLen0 0 [1 :: Int16] (\n _ -> return n))

copies :: Ptr Int16 -> (IO (), IO (), IO Int, Ptr Int16)
copies p = (copyArray p p 1, moveArray p p 1, lengthArray0 0 p, advancePtr p 1)

errors :: (IO Int, IO (), IO Int, IO (), IO (Ptr Int16), IO ())
errors = (throwIf (< 0) show (return 1), throwIf_ (< 0) show (return (1 :: Int)), throwIfNeg show (return 1),
          throwIfNeg_ show (return (1 :: Int)), throwIfNull "null" (return nullPtr), void (return 'x'))

utils :: (IO (Ptr Int16), IO Int, Int, Bool, IO (Ptr Int16), IO Int, Ptr Int16 -> IO (Maybe Int16), IO Int)
utils = (new 1, with (1 :: Int16) (const (return 0)), fromBool True, toBool (1 :: Int),
         maybeNew new (Just 1), maybeWith with (Just (1 :: Int16)) (const (return 0)), maybePeek (\_ -> return 1),
         withMany with [1 :: Int16] (return . length))

bytes :: Ptr Int16 -> (IO (), IO ())
bytes p = (copyBytes p p 0, moveBytes p p 0)

-- Foreign.Marshal's own name, and one of each module it re-exports
local :: (Int, IO (Ptr Int16), IO (Ptr Int16), IO (), IO (Ptr Int16))
local = (unsafeLocalState (return 1), M.malloc, M.newArray [1], M.void (return ()), M.new 1)

main :: IO ()
main = allocs `seq` marshals `seq` combined `seq` copies `seq` errors `seq` utils `seq` bytes `seq` local `seq` return ()
