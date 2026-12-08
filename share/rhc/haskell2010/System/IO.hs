-- Module System.IO, chapter 41 of the Haskell 2010 Report, which prints no
-- code for it: rhc's library of Haskell 98's IO, the names 2010 gives this
-- module, and base 4.3's withFile and fixIO, as provenance.tsv says. A
-- modified version of the Report and of 98's code, which does not define
-- Haskell 2010: LICENSE says what was changed. hSetFileSize,
-- hIsTerminalDevice, hSetEcho, hGetEcho and hShow are M14's, over
-- primitives of the runtime this module cannot reach yet.

module System.IO (
    IO, fixIO,
    FilePath,
    Handle, stdin, stdout, stderr,
    withFile, openFile, IOMode(ReadMode, WriteMode, AppendMode, ReadWriteMode),
    hClose,
    readFile, writeFile, appendFile,
    hFileSize,
    hIsEOF, isEOF,
    BufferMode(NoBuffering, LineBuffering, BlockBuffering),
    hSetBuffering, hGetBuffering, hFlush,
    hGetPosn, hSetPosn, HandlePosn, hSeek, SeekMode(AbsoluteSeek, RelativeSeek, SeekFromEnd),
    hTell,
    hIsOpen, hIsClosed, hIsReadable, hIsWritable, hIsSeekable,
    hWaitForInput, hReady, hGetChar, hGetLine, hLookAhead, hGetContents,
    hPutChar, hPutStr, hPutStrLn, hPrint,
    interact, putChar, putStr, putStrLn, print,
    getChar, getLine, getContents, readIO, readLn
    ) where

import Data.Ix(Ix)
import PreludeRuntime                      -- Handle, HandlePosn, IOError's details (rhc's)
import PreludeRuntime2010                  -- interact's and getLine's names (rhc's: D23)
import System.IO.Error (try)

-- Handle and HandlePosn are PreludeRuntime's (98's overlay ov.io.handles),
-- and their Eq and Show PreludeRuntime2010's


data IOMode      =  ReadMode | WriteMode | AppendMode | ReadWriteMode
                    deriving (Eq, Ord, Ix, Bounded, Enum, Read, Show)
data SeekMode    =  AbsoluteSeek | RelativeSeek | SeekFromEnd
                    deriving (Eq, Ord, Ix, Bounded, Enum, Read, Show)

openFile              :: FilePath -> IOMode -> IO Handle
openFile f m          =  primOpenFile f (fromEnum m)
hClose                :: Handle -> IO ()
hClose                =  primHClose

hFileSize             :: Handle -> IO Integer
hFileSize             =  primHFileSize
hIsEOF                :: Handle -> IO Bool
hIsEOF                =  primHIsEOF
isEOF                 :: IO Bool
isEOF                 =  hIsEOF stdin

hGetBuffering         :: Handle  -> IO BufferMode
hGetBuffering h       =  primHGetBuffering h >>= \(m, n) ->
                         return (if m == 0 then NoBuffering
                                 else if m == 1 then LineBuffering
                                 else BlockBuffering (if n > 0 then Just n else Nothing))
hFlush                :: Handle -> IO () 
hFlush                =  primHFlush
hGetPosn              :: Handle -> IO HandlePosn
hGetPosn              =  primHGetPosn
hSetPosn              :: HandlePosn -> IO () 
hSetPosn (HandlePosn h p) = primHSeek h 0 p
hSeek                 :: Handle -> SeekMode -> Integer -> IO () 
hSeek h m n           =  primHSeek h (fromEnum m) n
hTell                 :: Handle -> IO Integer
hTell h               =  primHGetPosn h >>= \(HandlePosn _ p) -> return p

hWaitForInput	      :: Handle -> Int -> IO Bool
hWaitForInput         =  primHWaitForInput
hReady                :: Handle -> IO Bool 
hReady h	      =  hWaitForInput h 0
hGetChar              :: Handle -> IO Char
hGetChar              =  primHGetChar
hLookAhead            :: Handle -> IO Char
hLookAhead            =  primHLookAhead
hGetContents          :: Handle -> IO String
hGetContents          =  primHGetContents
hPutChar              :: Handle -> Char -> IO ()
hPutChar              =  primHPutChar
hPutStr               :: Handle -> String -> IO ()
hPutStr               =  primHPutStr
hPutStrLn             :: Handle -> String -> IO ()
hPutStrLn h s         =  hPutStr h s >> hPutChar h '\n'
hPrint                :: Show a => Handle -> a -> IO ()
hPrint h x            =  hPutStrLn h (show x)

hIsOpen               :: Handle -> IO Bool
hIsOpen               =  primHIsOpen
hIsClosed             :: Handle -> IO Bool
hIsClosed             =  primHIsClosed
hIsReadable           :: Handle -> IO Bool
hIsReadable           =  primHIsReadable
hIsWritable           :: Handle -> IO Bool
hIsWritable           =  primHIsWritable
hIsSeekable           :: Handle -> IO Bool
hIsSeekable           =  primHIsSeekable

-- bracket, 98's, which 2010 no longer exports, for withFile: an exception
-- from closing the handle is raised by withFile rather than act's (41)

bracket        :: IO a -> (a -> IO b) -> (a -> IO c) -> IO c
bracket before after m = do
        x  <- before
        rs <- try (m x)
        after x
        case rs of
           Right r -> return r
           Left  e -> ioError e

-- fixIO: base 4.3's (System/IO.hs:459-465), the runtime's cell for its
-- IORef and interleave for unsafeInterleaveIO; the result forced before
-- the action gives it an error, where base's raises NonTermination
fixIO          :: (a -> IO a) -> IO a
fixIO k        =  do r      <- ref_new early
                     ans    <- interleave (ref_get r)
                     result <- k ans
                     ref_set r result
                     return result
  where early  =  error "System.IO.fixIO: the result is needed before it is given"

withFile       :: FilePath -> IOMode -> (Handle -> IO r) -> IO r
withFile name mode = bracket (openFile name mode) hClose
