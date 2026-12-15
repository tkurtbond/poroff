MODULE RoffHeap;
(* RoffHeap: the collector's chunks for troff and nroff. poc's
   collector grows its heap in chunks of 256 KB at least, and troff and
   nroff, making many small objects (frames, strings, diversions),
   collect often with chunks that small. A minimum of 2 MB, set before
   the formatter allocates, cut nroff's instructions on doc.tr by 4.6%
   and troff's by 1.3%, for 0.3 to 0.6 MB more at the peak; 8 MB saved
   more but added 4 MB to nroff's (PLAN.md, Phase 14.2, the user's
   #2a). troff and nroff import it before TroffCmd, so that its body
   runs before the formatter's modules'.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT GarbageCollectedHeap;

CONST ChunkBytes = 2 * 1024 * 1024;

BEGIN
  GarbageCollectedHeap.SetChunkSize(ChunkBytes)
END RoffHeap.
