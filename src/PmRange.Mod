MODULE PmRange;
(*
 * Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.
 *
 * Derived from Plan 9 source code published at the 9fans list by Rob Pike,
 * <http://lists.cse.psu.edu/archives/9fans/2002-February/015773.html>
 *
 * Copyright (C) 2003, Lucent Technologies Inc. and others.
 * All Rights Reserved.
 *
 * Distributed under the terms of the Lucent Public License Version 1.02.
 *)
(*	from "range.h	1.3 (gritter) 10/30/05", "range.cc	1.3 (gritter)
	10/30/05" and "queue.cc	1.3 (gritter) 10/30/05" *)
(*
 * Translated from C++ to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* PmRange: pm's ranges, streams and queues, and the passes over the
   slugs that make the ranges.

   Ported from heirloom-doctools' mpm/range.h and range.cc (the range
   classes, stream, generator, queue, doprefix, readslugs, findend,
   markp, markbreak, fixslugs, checkout, makeranges, startup) and
   queue.cc's queues and enqueue functions (queue::check, the ranges'
   enqueue, anymore), at 2e9b0c6, under their licence, the Lucent
   Public License 1.02 (LICENSE.d/LUCENT.LICENSE).

   Ranges interpose a layer between slugs and the rest of the program;
   this is important because of the grossness of the slug data
   structure (made necessary by its origins in troff output). Ranges
   also group together other ranges into meaningful chunks like
   unbreakable stream objects, floatable objects, and page headers and
   footers. Height returns a range's height as of the latest
   composition, RawHt its original height in the input.

   The C's range classes are RangeDesc and its extensions, their
   virtual functions type-bound procedures. A stream is a record,
   copied to walk it as the C copies one; its functions, which the C
   doesn't make virtual, are plain procedures here. A queue is a
   stream kept in the order of its ranges' serial numbers.

   What differs from the C (PLAN.md, Phase 16.2, chunk 2):
   - The C's "now slug array can hold %d slugs" warning, which told of
     its array growing, is gone (the user's #4b).
   - fixslugs' "s slug (type %d) has dv = %d, line %d" gave its
     arguments to the wrong conversions, printing a pointer as a
     number; here it is "%s slug (type %d) has dv = %d, line %d".
   - Memory bugs, fixed (decision 11): the end of the input inside a
     US, BF, UF, PT or BT ends every one open, where the C went on
     from a null pointer; and the end of the input in the first "x"
     lines doprefix copies, where it looped for ever. *)

IMPORT RoffOut, P := PmSlug;

CONST
  NoGoal* = -1;  (* NOGOAL *)

  (* primeflush: what mergestream's prime does with a range *)
  No* = 0;
  Yes* = 1;
  Expected* = 2;
  Unexpected* = 3;

  Infinity* = 1000001;  (* a serial number past every range's *)

  (* the queues queue::check names *)
  Weird = 0; SQueue = 1; BfQueue = 2; UfQueue = 3;

TYPE
  Slug = P.Slug;

  Range* = POINTER TO RangeDesc;
  Stream* = POINTER TO StreamDesc;

  Block* = POINTER TO BlockDesc;  (* strblk: ranges are linked by these *)
  BlockDesc* = RECORD
    next*: Block;
    rp*: Range
  END;

  (* A stream is a sequence of ranges; we use this data structure a
     lot to traverse various sequences that crop up in page-making. *)
  StreamDesc* = RECORD
    first*, last*, curr*: Block
  END;

  (* A queue is a distinguished kind of stream. It keeps its contents
     in order by the serial numbers of the ranges. A queue can be
     blocked from dequeuing something to indicate that it's not worth
     considering the queue again on a given page. *)
  SlugArray = POINTER TO ARRAY OF Slug;

  QueueDesc* = RECORD (StreamDesc)
    blocked*: BOOLEAN;
    which: INTEGER  (* SQueue, BfQueue, UfQueue or Weird, for check *)
  END;

  (* A generator iterates through all the ranges of a stream (not just
     the root ranges of nestranges). *)
  Generator* = POINTER TO GeneratorDesc;
  GeneratorDesc* = RECORD
    s: StreamDesc;
    child: Generator
  END;

  RangeDesc* = RECORD
    first-: Slug;  (* earliest slug in range *)
    accumV: INTEGER  (* accumulated V to this point *)
  END;

  VboxRange = POINTER TO VboxRangeDesc;
  VboxRangeDesc = RECORD (RangeDesc)
    dv: INTEGER;  (* inherited from slug *)
    base: INTEGER;  (* inherited from slug *)
    brk: INTEGER  (* 0 => ok to break after, 1 => no break *)
  END;

  SpRange = POINTER TO SpRangeDesc;
  SpRangeDesc = RECORD (RangeDesc) dv: INTEGER END;

  TmRange = POINTER TO RECORD (RangeDesc) END;
  CoordRange = POINTER TO RECORD (RangeDesc) END;
  NeRange = POINTER TO RECORD (RangeDesc) END;
  McRange = POINTER TO RECORD (RangeDesc) END;
  CmdRange = POINTER TO RECORD (RangeDesc) END;
  ParmRange = POINTER TO RECORD (RangeDesc) END;
  BsRange = POINTER TO RECORD (RangeDesc) END;
  EndRange = POINTER TO RECORD (RangeDesc) END;
  EofRange = POINTER TO RECORD (RangeDesc) END;

  (* A nestrange packages together a sequence of ranges, its subrange.
     Other parts of the program reach in and alter the dimensions of
     some of these ranges, so when the height of a range is requested
     it is computed completely afresh. (Note: the alternative, of
     keeping around many copies of ranges with different dimensions,
     was abandoned because of the difficulty of ensuring that exactly
     one copy of each original range would be output.) *)
  NestRange = POINTER TO NestRangeDesc;
  NestRangeDesc = RECORD (RangeDesc)
    subrange: Stream;
    isbreaking: INTEGER;
    rawdv: INTEGER
  END;

  UsRange = POINTER TO UsRangeDesc;
  UsRangeDesc = RECORD (NestRangeDesc) END;

  UfRange = POINTER TO UfRangeDesc;
  UfRangeDesc = RECORD (NestRangeDesc) goalV, goal2: INTEGER END;

  BfRange = POINTER TO BfRangeDesc;
  BfRangeDesc = RECORD (NestRangeDesc) goalV, goal2: INTEGER END;

  PtRange = POINTER TO PtRangeDesc;
  PtRangeDesc = RECORD (NestRangeDesc) pgno: INTEGER END;

  BtRange = POINTER TO BtRangeDesc;
  BtRangeDesc = RECORD (NestRangeDesc) pgno: INTEGER END;

VAR
  (* the three queues on which ranges reside *)
  squeue*, bfqueue*, ufqueue*: QueueDesc;
  text: QueueDesc;  (* unexamined input ranges; the real data *)
  ptlist*, btlist*: StreamDesc;  (* page titles *)
  lastrange*: Range;  (* the EOF block (trailer, etc.) goes here *)

  (* the slugs of the file being read: slugs[0..slugp], slugs[slugp]
     eofslug's, the C's slugp pointing at it *)
  slugs: SlugArray;
  slugp: INTEGER;

(* ---- range: the defaults ---- *)

PROCEDURE InitRange*(r: Range; p: Slug);
BEGIN
  r.first := p; r.accumV := 0
END InitRange;

(* headstr's text, in the message being built *)
PROCEDURE (r: Range) MsgHead*;
BEGIN
  IF r.first # NIL THEN P.MsgHead(r.first) END
END MsgHead;

PROCEDURE (r: Range) MsgType*;
BEGIN
  P.MsgType(r.first)
END MsgType;

PROCEDURE (r: Range) SerialNo*(): INTEGER;
BEGIN
  RETURN r.first.serialnum
END SerialNo;

PROCEDURE (r: Range) LineNo*(): INTEGER;
BEGIN
  RETURN r.first.linenum
END LineNo;

PROCEDURE (r: Range) Accum*(): INTEGER;
BEGIN
  RETURN r.accumV
END Accum;

PROCEDURE (r: Range) SetAccum*(n: INTEGER);
BEGIN
  r.accumV := n
END SetAccum;

PROCEDURE (r: Range) Dump*;
BEGIN
  P.Dump(r.first)
END Dump;

PROCEDURE (r: Range) RDump*;
BEGIN
  r.Dump
END RDump;

PROCEDURE (r: Range) Print*(cv, col: INTEGER): INTEGER;
BEGIN
  P.SlugOut(r.first, col); RETURN cv
END Print;

PROCEDURE (r: Range) Floatable*(): BOOLEAN;
BEGIN
  RETURN FALSE
END Floatable;

PROCEDURE (r: Range) BrkAfter*(): BOOLEAN;
BEGIN
  RETURN TRUE
END BrkAfter;

PROCEDURE (r: Range) IsNested*(): BOOLEAN;
BEGIN
  RETURN FALSE
END IsNested;

PROCEDURE (r: Range) IsSp*(): BOOLEAN;
BEGIN
  RETURN FALSE
END IsSp;

PROCEDURE (r: Range) IsVbox*(): BOOLEAN;
BEGIN
  RETURN FALSE
END IsVbox;

PROCEDURE (r: Range) IsNeed*(): BOOLEAN;
BEGIN
  RETURN FALSE
END IsNeed;

PROCEDURE (r: Range) IsCmd*(): BOOLEAN;
BEGIN
  RETURN FALSE
END IsCmd;

PROCEDURE (r: Range) CmdType*(): INTEGER;
BEGIN
  RETURN -1
END CmdType;

PROCEDURE (r: Range) IsParm*(): BOOLEAN;
BEGIN
  RETURN FALSE
END IsParm;

PROCEDURE (r: Range) ParmType*(): INTEGER;
BEGIN
  RETURN -1
END ParmType;

PROCEDURE (r: Range) Parm*(): INTEGER;
BEGIN
  RETURN -1
END Parm;

PROCEDURE (r: Range) Breakable*(): BOOLEAN;
BEGIN
  RETURN FALSE
END Breakable;

PROCEDURE (r: Range) ForceFlush*(): INTEGER;
BEGIN
  RETURN Unexpected
END ForceFlush;

PROCEDURE (r: Range) Pn*(): INTEGER;
BEGIN
  RETURN 0
END Pn;

(* see PmPage's peeloff *)
PROCEDURE (r: Range) Children*(): Stream;
BEGIN
  RETURN NIL
END Children;

PROCEDURE (r: Range) KillKids*;
END KillKids;

PROCEDURE (r: Range) Height*(): INTEGER;
BEGIN
  RETURN 0
END Height;

PROCEDURE (r: Range) RawHt*(): INTEGER;
BEGIN
  RETURN 0
END RawHt;

PROCEDURE (r: Range) NeedHt*(): INTEGER;
BEGIN
  RETURN 0
END NeedHt;

PROCEDURE (r: Range) Reheight*(VAR cv, mv: INTEGER);
END Reheight;

PROCEDURE (r: Range) Rerawht*(VAR cv, mv: INTEGER);
END Rerawht;

PROCEDURE (r: Range) SetHeight*(n: INTEGER);
END SetHeight;

(* goals of floatables *)
PROCEDURE (r: Range) Restore*;
END Restore;

PROCEDURE (r: Range) Goal*(): INTEGER;
BEGIN
  RETURN NoGoal
END Goal;

PROCEDURE (r: Range) SetGoal*(n: INTEGER);
END SetGoal;

PROCEDURE (r: Range) PickGoal*(acv: INTEGER; scale: LONGREAL);
END PickGoal;

PROCEDURE (r: Range) NumCol*(): INTEGER;
BEGIN
  RETURN r.first.ncol
END NumCol;

PROCEDURE (r: Range) IsSentinel*(): BOOLEAN;
BEGIN
  RETURN FALSE
END IsSentinel;

PROCEDURE (r: Range) Clone*(): Range;
BEGIN
  RETURN NIL
END Clone;

PROCEDURE (r: Range) Breaking*(): BOOLEAN;
BEGIN
  RETURN FALSE
END Breaking;

PROCEDURE (r: Range) SetBreaking*;
END SetBreaking;

(* ---- streams ---- *)

(* freeall: not a destructor; called explicitly *)
PROCEDURE FreeAll*(VAR s: StreamDesc);
BEGIN
  s.first := NIL; s.last := NIL; s.curr := NIL
END FreeAll;

PROCEDURE More*(VAR s: StreamDesc): BOOLEAN;
BEGIN
  RETURN (s.curr # NIL) & (s.curr.rp # NIL)
END More;

PROCEDURE Current*(VAR s: StreamDesc): Range;
BEGIN
  RETURN s.curr.rp
END Current;

PROCEDURE Next*(VAR s: StreamDesc): Range;
BEGIN
  IF (s.curr # NIL) & (s.curr.next # NIL) THEN RETURN s.curr.next.rp
  ELSE RETURN NIL
  END
END Next;

PROCEDURE Advance*(VAR s: StreamDesc);
BEGIN
  s.curr := s.curr.next
END Advance;

(* A copy of s, to walk it, as the C's "stream s = *this" *)
PROCEDURE Copy*(VAR s: StreamDesc; VAR c: StreamDesc);
BEGIN
  c.first := s.first; c.last := s.last; c.curr := s.curr
END Copy;

PROCEDURE Dump*(VAR s: StreamDesc);
  VAR c: StreamDesc; r: Range;
BEGIN
  Copy(s, c);
  WHILE More(c) DO r := Current(c); r.Dump; Advance(c) END
END Dump;

PROCEDURE RDump*(VAR s: StreamDesc);
  VAR c: StreamDesc; r: Range;
BEGIN
  Copy(s, c);
  WHILE More(c) DO r := Current(c); r.RDump; Advance(c) END
END RDump;

PROCEDURE Append*(VAR s: StreamDesc; r: Range): Range;
BEGIN
  IF s.last = NIL THEN
    NEW(s.first); s.curr := s.first; s.last := s.first
  ELSE
    NEW(s.last.next);
    s.last := s.last.next;
    IF s.curr = NIL THEN s.curr := s.last END
  END;
  s.last.next := NIL;
  s.last.rp := r;
  RETURN r
END Append;

PROCEDURE Add*(VAR s: StreamDesc; r: Range);
BEGIN
  IF Append(s, r) = NIL THEN END
END Add;

(* split: duplicate current() range *)
PROCEDURE Split*(VAR s: StreamDesc);
  VAR s2: Block;
BEGIN
  NEW(s2);
  s2.rp := s.curr.rp.Clone();
  s2.next := s.curr.next;
  IF s.last = s.curr THEN s.last := s2 END;
  s.curr.next := s2;
  s.curr.rp.KillKids  (* children only in the 2nd one *)
END Split;

PROCEDURE Height*(VAR s: StreamDesc): INTEGER;
  VAR c: StreamDesc; h: INTEGER; r: Range;
BEGIN
  Copy(s, c); h := 0;
  WHILE More(c) DO r := Current(c); INC(h, r.Height()); Advance(c) END;
  RETURN h
END Height;

PROCEDURE RawHt*(VAR s: StreamDesc): INTEGER;
  VAR c: StreamDesc; h: INTEGER; r: Range;
BEGIN
  Copy(s, c); h := 0;
  WHILE More(c) DO r := Current(c); INC(h, r.RawHt()); Advance(c) END;
  RETURN h
END RawHt;

(* measure: record high-water mark of stream; sets nested stream
   heights *)
PROCEDURE Measure*(VAR s: StreamDesc): INTEGER;
  VAR c: StreamDesc; curv, maxv: INTEGER; r: Range;
BEGIN
  Copy(s, c); maxv := 0; curv := 0;
  WHILE More(c) DO r := Current(c); r.Reheight(curv, maxv); Advance(c) END;
  RETURN maxv
END Measure;

PROCEDURE RawMeasure*(VAR s: StreamDesc): INTEGER;
  VAR c: StreamDesc; curv, maxv: INTEGER; r: Range;
BEGIN
  Copy(s, c); maxv := 0; curv := 0;
  WHILE More(c) DO r := Current(c); r.Rerawht(curv, maxv); Advance(c) END;
  RETURN maxv
END RawMeasure;

PROCEDURE RestoreAll*(VAR s: StreamDesc): INTEGER;
  VAR c: StreamDesc; r: Range;
BEGIN
  Copy(s, c);
  WHILE More(c) DO r := Current(c); r.Restore; Advance(c) END;
  RETURN Measure(s)
END RestoreAll;

(* ---- generators ---- *)

PROCEDURE InitGen*(VAR g: GeneratorDesc; VAR s: StreamDesc);
BEGIN
  Copy(s, g.s); g.child := NIL
END InitGen;

PROCEDURE GenNext*(VAR g: GeneratorDesc): Range;
  VAR r: Range; c: Stream;
BEGIN
  IF g.child # NIL THEN
    r := GenNext(g.child^);
    IF r # NIL THEN RETURN r END;
    g.child := NIL
  END;
  IF ~More(g.s) THEN RETURN NIL END;
  r := Current(g.s);
  IF r.IsNested() THEN NEW(g.child); c := r.Children(); InitGen(g.child^, c^) END;
  Advance(g.s);
  RETURN r
END GenNext;

(* ---- queues ---- *)

(* We use the stream function current() to access a queue's head.
   Thus, queue member curr should always point to its first range. *)
PROCEDURE Check(VAR q: QueueDesc; whence: ARRAY OF CHAR);
BEGIN
  IF P.Dbg(8) THEN
    RoffOut.String("#checking ");
    CASE q.which OF
    | SQueue: RoffOut.String("squeue")
    | BfQueue: RoffOut.String("bfqueue")
    | UfQueue: RoffOut.String("ufqueue")
    ELSE RoffOut.String("weird queue")
    END;
    RoffOut.Ln
  END;
  IF q.first # q.curr THEN
    P.Msg("check("); P.MsgStr(whence); P.MsgStr("): first != curr, line ");
    P.MsgInt(q.curr.rp.LineNo()); P.MsgChar(0AX); P.Fatal
  END
END Check;

PROCEDURE Enqueue*(VAR q: QueueDesc; r: Range): Range;
  VAR newguy: Block;
BEGIN
  IF P.Dbg(8) THEN RoffOut.String("#entering queue::enqueue()"); RoffOut.Ln END;
  Check(q, "queue::enqueue");
  IF (q.last = NIL) OR (q.last.rp.SerialNo() < r.SerialNo()) THEN  (* common case *)
    RETURN Append(q, r)
  END;
  IF P.Dbg(8) THEN RoffOut.String("#queue::enqueue() pushing back"); RoffOut.Ln END;
  NEW(newguy);
  newguy.rp := r;
  IF r.SerialNo() < q.first.rp.SerialNo() THEN
    newguy.next := q.first;
    q.first := newguy; q.curr := newguy;
    RETURN newguy.rp
  END;
  IF P.Dbg(8) THEN
    RoffOut.String("#queue::enqueue() searching down queue"); RoffOut.Ln
  END;
  q.curr := q.first;
  WHILE (q.curr.next # NIL) & (q.curr.next.rp.SerialNo() < r.SerialNo()) DO
    q.curr := q.curr.next
  END;
  newguy.next := q.curr.next;
  q.curr.next := newguy;
  q.curr := q.first;  (* restore important queue condition *)
  RETURN newguy.rp
END Enqueue;

PROCEDURE Dequeue*(VAR q: QueueDesc): Range;
  VAR retval: Range;
BEGIN
  IF P.Dbg(8) THEN RoffOut.String("#entering queue::dequeue()"); RoffOut.Ln END;
  Check(q, "queue::dequeue");
  q.curr := q.first.next;
  retval := q.first.rp;
  q.first := q.curr;
  IF q.curr = NIL THEN q.last := NIL END;
  RETURN retval
END Dequeue;

(* queue::more, which hides stream::more where the C calls it on a
   queue as a queue *)
PROCEDURE QMore*(VAR q: QueueDesc): BOOLEAN;
BEGIN
  RETURN ~q.blocked & More(q)
END QMore;

PROCEDURE Empty*(VAR q: QueueDesc): BOOLEAN;
BEGIN
  RETURN ~More(q)
END Empty;

PROCEDURE QSerialNo*(VAR q: QueueDesc): INTEGER;
BEGIN
  IF Empty(q) THEN RETURN Infinity ELSE RETURN q.curr.rp.SerialNo() END
END QSerialNo;

PROCEDURE InitQueue*(VAR q: QueueDesc);
BEGIN
  FreeAll(q); q.blocked := FALSE; q.which := Weird
END InitQueue;

PROCEDURE AnyMore*(): BOOLEAN;
BEGIN
  RETURN ~(Empty(squeue) & Empty(ufqueue) & Empty(bfqueue))
END AnyMore;

(* When ranges are told to enqueue themselves, they are being rejected
   from the stage back onto their original queues. They reset any
   parameters that may have been altered by staging or trial
   composition. *)
PROCEDURE (r: Range) Enqueue*(block: BOOLEAN);
BEGIN
  IF Enqueue(squeue, r) = NIL THEN END;
  IF block THEN squeue.blocked := TRUE END
END Enqueue;

(* ---- vboxrange ---- *)

PROCEDURE (r: VboxRange) Dump*;
BEGIN
  RoffOut.String("#### VBOX brk? "); RoffOut.Int(r.brk);
  RoffOut.String(" dv "); RoffOut.Int(r.dv);
  RoffOut.String(" ht "); RoffOut.Int(r.dv + r.base); RoffOut.Ln
END Dump;

PROCEDURE (r: VboxRange) Print*(cv, col: INTEGER): INTEGER;
BEGIN
  INC(cv, r.dv);
  RoffOut.Char("V"); RoffOut.Int(cv); RoffOut.Ln;
  P.SlugOut(r.first, col);
  RETURN cv + r.base
END Print;

PROCEDURE (r: VboxRange) BrkAfter*(): BOOLEAN;
BEGIN
  RETURN r.brk = 0
END BrkAfter;

PROCEDURE (r: VboxRange) IsVbox*(): BOOLEAN;
BEGIN
  RETURN TRUE
END IsVbox;

PROCEDURE (r: VboxRange) ForceFlush*(): INTEGER;
BEGIN
  RETURN No
END ForceFlush;

PROCEDURE (r: VboxRange) Height*(): INTEGER;
BEGIN
  RETURN r.dv + r.base
END Height;

PROCEDURE (r: VboxRange) RawHt*(): INTEGER;
BEGIN
  RETURN r.first.dv + r.first.base
END RawHt;

PROCEDURE (r: VboxRange) Reheight*(VAR cv, mv: INTEGER);
BEGIN
  INC(cv, r.dv + r.base); mv := P.Max(mv, cv)
END Reheight;

PROCEDURE (r: VboxRange) Rerawht*(VAR cv, mv: INTEGER);
BEGIN
  INC(cv, r.RawHt()); mv := P.Max(mv, cv)
END Rerawht;

(* ---- sprange ---- *)

PROCEDURE (r: SpRange) Dump*;
BEGIN
  RoffOut.String("#### SP dv "); RoffOut.Int(r.dv);
  RoffOut.String(" (originally "); RoffOut.Int(r.first.dv);
  RoffOut.Char(")"); RoffOut.Ln
END Dump;

PROCEDURE (r: SpRange) Print*(cv, col: INTEGER): INTEGER;
BEGIN
  P.SlugOut(r.first, col); RETURN cv + r.dv
END Print;

PROCEDURE (r: SpRange) IsSp*(): BOOLEAN;
BEGIN
  RETURN TRUE
END IsSp;

PROCEDURE (r: SpRange) ForceFlush*(): INTEGER;
BEGIN
  RETURN Yes
END ForceFlush;

PROCEDURE (r: SpRange) Height*(): INTEGER;
BEGIN
  RETURN r.dv
END Height;

PROCEDURE (r: SpRange) RawHt*(): INTEGER;
BEGIN
  RETURN r.first.dv
END RawHt;

PROCEDURE (r: SpRange) Reheight*(VAR cv, mv: INTEGER);
BEGIN
  IF cv # mv THEN
    P.Msg("slug "); P.MsgInt(r.first.serialnum); P.MsgStr(": an imbedded SP, line ");
    P.MsgInt(r.first.linenum); P.MsgChar(0AX); P.Warning
  END;
  INC(cv, r.dv);
  mv := P.Max(mv, cv)
END Reheight;

PROCEDURE (r: SpRange) Rerawht*(VAR cv, mv: INTEGER);
BEGIN
  INC(cv, r.RawHt());
  mv := P.Max(mv, cv)
END Rerawht;

PROCEDURE (r: SpRange) SetHeight*(n: INTEGER);
BEGIN
  r.dv := n
END SetHeight;

(* ---- the simple ones ---- *)

PROCEDURE (r: TmRange) ForceFlush*(): INTEGER;
BEGIN
  RETURN No
END ForceFlush;

PROCEDURE (r: CoordRange) ForceFlush*(): INTEGER;
BEGIN
  RETURN No
END ForceFlush;

PROCEDURE (r: CoordRange) Print*(cv, col: INTEGER): INTEGER;
BEGIN
  P.SlugOut(r.first, col);
  RoffOut.String(" Y "); RoffOut.Int(cv); RoffOut.Ln;
  RETURN cv
END Print;

PROCEDURE (r: NeRange) IsNeed*(): BOOLEAN;
BEGIN
  RETURN TRUE
END IsNeed;

PROCEDURE (r: NeRange) ForceFlush*(): INTEGER;
BEGIN
  RETURN Yes
END ForceFlush;

PROCEDURE (r: NeRange) NeedHt*(): INTEGER;
BEGIN
  RETURN r.first.dv
END NeedHt;

PROCEDURE (r: McRange) ForceFlush*(): INTEGER;
BEGIN
  RETURN Yes
END ForceFlush;

PROCEDURE (r: CmdRange) IsCmd*(): BOOLEAN;
BEGIN
  RETURN TRUE
END IsCmd;

PROCEDURE (r: CmdRange) ForceFlush*(): INTEGER;
BEGIN
  RETURN Yes
END ForceFlush;

PROCEDURE (r: CmdRange) CmdType*(): INTEGER;
BEGIN
  RETURN r.first.parm
END CmdType;

PROCEDURE (r: ParmRange) IsParm*(): BOOLEAN;
BEGIN
  RETURN TRUE
END IsParm;

PROCEDURE (r: ParmRange) ForceFlush*(): INTEGER;
BEGIN
  RETURN Yes
END ForceFlush;

PROCEDURE (r: ParmRange) ParmType*(): INTEGER;
BEGIN
  RETURN r.first.parm
END ParmType;

PROCEDURE (r: ParmRange) Parm*(): INTEGER;
BEGIN
  RETURN r.first.parm2
END Parm;

PROCEDURE (r: BsRange) ForceFlush*(): INTEGER;
BEGIN
  RETURN No
END ForceFlush;

(* endrange and eofrange keep the default, Unexpected *)

(* ---- nestrange ---- *)

PROCEDURE InitNest(r: NestRange; p: Slug; s: Stream);
BEGIN
  InitRange(r, p); r.subrange := s; r.isbreaking := 0; r.rawdv := -1
END InitNest;

PROCEDURE (r: NestRange) Restore*;
BEGIN
  IF RestoreAll(r.subrange^) = 0 THEN END
END Restore;

PROCEDURE (r: NestRange) Children*(): Stream;
BEGIN
  RETURN r.subrange
END Children;

PROCEDURE (r: NestRange) KillKids*;
BEGIN
  NEW(r.subrange); FreeAll(r.subrange^)
END KillKids;

PROCEDURE (r: NestRange) Height*(): INTEGER;
BEGIN
  RETURN Measure(r.subrange^)
END Height;

PROCEDURE (r: NestRange) RawHt*(): INTEGER;
BEGIN
  IF (r.rawdv < 0) OR (r.isbreaking # 0) THEN r.rawdv := RawMeasure(r.subrange^) END;
  RETURN r.rawdv
END RawHt;

(* the C's, which adds to mv and sets cv: kept *)
PROCEDURE (r: NestRange) Reheight*(VAR cv, mv: INTEGER);
BEGIN
  INC(mv, Measure(r.subrange^)); cv := P.Max(mv, cv)
END Reheight;

PROCEDURE (r: NestRange) Rerawht*(VAR cv, mv: INTEGER);
BEGIN
  INC(mv, r.RawHt()); cv := P.Max(mv, cv)
END Rerawht;

PROCEDURE (r: NestRange) IsNested*(): BOOLEAN;
BEGIN
  RETURN TRUE
END IsNested;

PROCEDURE (r: NestRange) ForceFlush*(): INTEGER;
BEGIN
  RETURN Expected
END ForceFlush;

PROCEDURE (r: NestRange) Print*(curv, col: INTEGER): INTEGER;
  VAR ocurv: INTEGER; s: StreamDesc; c: Range;
BEGIN
  ocurv := curv;
  P.SlugOut(r.first, col);
  Copy(r.subrange^, s);
  WHILE More(s) DO c := Current(s); curv := c.Print(curv, col); Advance(s) END;
  RETURN ocurv + r.Height()
END Print;

PROCEDURE (r: NestRange) Breaking*(): BOOLEAN;
BEGIN
  RETURN r.isbreaking # 0
END Breaking;

PROCEDURE (r: NestRange) SetBreaking*;
BEGIN
  INC(r.isbreaking)
END SetBreaking;

PROCEDURE (r: NestRange) RDump*;
BEGIN
  r.Dump;
  IF r.subrange # NIL THEN RDump(r.subrange^) END
END RDump;

PROCEDURE (r: UsRange) Dump*;
BEGIN
  RoffOut.String("#### US"); RoffOut.Char(09X); RoffOut.String("dv ");
  RoffOut.Int(r.Height()); RoffOut.Ln
END Dump;

PROCEDURE (r: UsRange) Clone*(): Range;
  VAR t: UsRange;
BEGIN
  NEW(t); t^ := r^; RETURN t
END Clone;

(* pickgoal: the goal nearer acv, the goals scaled by scale if over 1 *)
PROCEDURE PickGoal(acv: INTEGER; scale: LONGREAL; VAR goalV, goal2: INTEGER);
BEGIN
  IF scale > 1 THEN
    goalV := P.Trunc(scale * goalV);
    goal2 := P.Trunc(scale * goal2)
  END;
  IF ABS(acv - goalV) > ABS(acv - goal2) THEN goalV := goal2 END
END PickGoal;

PROCEDURE (r: UfRange) Dump*;
BEGIN
  RoffOut.String("#### UF   dv "); RoffOut.Int(r.Height());
  RoffOut.String(" goal "); RoffOut.Int(r.goalV);
  RoffOut.String(" goal2 "); RoffOut.Int(r.goal2); RoffOut.Ln
END Dump;

PROCEDURE (r: UfRange) Floatable*(): BOOLEAN;
BEGIN
  RETURN TRUE
END Floatable;

PROCEDURE (r: UfRange) Restore*;
BEGIN
  r.goalV := r.first.parm; r.goal2 := r.first.parm2  (* the C's ht *)
END Restore;

PROCEDURE (r: UfRange) Enqueue*(block: BOOLEAN);
BEGIN
  r.Restore;  (* both goal positions *)
  IF Enqueue(ufqueue, r) = NIL THEN END;
  IF block THEN ufqueue.blocked := TRUE END
END Enqueue;

PROCEDURE (r: UfRange) Clone*(): Range;
  VAR t: UfRange;
BEGIN
  NEW(t); t^ := r^; RETURN t
END Clone;

PROCEDURE (r: UfRange) Goal*(): INTEGER;
BEGIN
  RETURN r.goalV
END Goal;

PROCEDURE (r: UfRange) SetGoal*(n: INTEGER);
BEGIN
  r.goalV := n; r.goal2 := n
END SetGoal;

PROCEDURE (r: UfRange) PickGoal*(acv: INTEGER; scale: LONGREAL);
BEGIN
  PickGoal(acv, scale, r.goalV, r.goal2)
END PickGoal;

PROCEDURE (r: BfRange) Dump*;
BEGIN
  RoffOut.String("#### BF   dv "); RoffOut.Int(r.Height());
  RoffOut.String(" goal "); RoffOut.Int(r.goalV);
  RoffOut.String(" goal2 "); RoffOut.Int(r.goal2); RoffOut.Ln
END Dump;

PROCEDURE (r: BfRange) Floatable*(): BOOLEAN;
BEGIN
  RETURN TRUE
END Floatable;

PROCEDURE (r: BfRange) Restore*;
BEGIN
  r.goalV := r.first.parm; r.goal2 := r.first.parm2
END Restore;

PROCEDURE (r: BfRange) Enqueue*(block: BOOLEAN);
BEGIN
  r.Restore;  (* both goal positions *)
  IF Enqueue(bfqueue, r) = NIL THEN END;
  IF block THEN bfqueue.blocked := TRUE END
END Enqueue;

PROCEDURE (r: BfRange) Clone*(): Range;
  VAR t: BfRange;
BEGIN
  NEW(t); t^ := r^; RETURN t
END Clone;

PROCEDURE (r: BfRange) Goal*(): INTEGER;
BEGIN
  RETURN r.goalV
END Goal;

PROCEDURE (r: BfRange) SetGoal*(n: INTEGER);
BEGIN
  r.goalV := n; r.goal2 := n
END SetGoal;

PROCEDURE (r: BfRange) PickGoal*(acv: INTEGER; scale: LONGREAL);
BEGIN
  PickGoal(acv, scale, r.goalV, r.goal2)
END PickGoal;

PROCEDURE (r: BfRange) Breakable*(): BOOLEAN;
BEGIN
  RETURN TRUE  (* can be broken *)
END Breakable;

PROCEDURE (r: PtRange) Pn*(): INTEGER;
BEGIN
  RETURN r.pgno
END Pn;

PROCEDURE (r: PtRange) Dump*;
BEGIN
  RoffOut.String("#### PT   pgno "); RoffOut.Int(r.pgno);
  RoffOut.String(" dv "); RoffOut.Int(r.Height()); RoffOut.Ln
END Dump;

PROCEDURE (r: BtRange) Dump*;
BEGIN
  RoffOut.String("#### BT   pgno "); RoffOut.Int(r.pgno);
  RoffOut.String(" dv "); RoffOut.Int(r.Height()); RoffOut.Ln
END Dump;

(* A floatable whose goal is goal and whose subrange is empty, for
   movefloats' sentinel: the C's has no subrange, which only its goal
   is asked of *)
PROCEDURE NewSentinelFloat*(goal: INTEGER): Range;
  VAR r: UfRange; s: Stream;
BEGIN
  NEW(r); NEW(s); FreeAll(s^); InitNest(r, NIL, s); r.SetGoal(goal);
  RETURN r
END NewSentinelFloat;

(* ---- functions that munge the troff output stored in slugs ---- *)

(* doprefix: copy the first "x" commands to output *)
PROCEDURE DoPrefix;
  VAR c: INTEGER;
BEGIN
  LOOP
    c := P.Getc();
    IF c = P.Eof THEN EXIT END;
    IF c # ORD("x") THEN P.Ungetc(c); EXIT END;
    RoffOut.Char(CHR(c));
    REPEAT
      c := P.Getc();
      IF c # P.Eof THEN RoffOut.Char(CHR(c)) END
    UNTIL (c = 0AH) OR (c = P.Eof);
    INC(P.linenum)
  END
END DoPrefix;

PROCEDURE ReadSlugs;
  VAR n, i: INTEGER; b: SlugArray; s: Slug;
BEGIN
  NEW(slugs, 15000); n := 0;
  REPEAT
    IF n >= LEN(slugs^) - 1 THEN
      NEW(b, 2 * LEN(slugs^));
      FOR i := 0 TO n - 1 DO b[i] := slugs[i] END;
      slugs := b
    END;
    s := P.GetSlug(); slugs[n] := s; INC(n)
  UNTIL s.type = P.Eof;
  slugs[n] := P.EofSlug(); slugp := n;
  FOR i := 0 TO n - 1 DO slugs[i].next := slugs[i + 1] END;
  RoffOut.String("# "); RoffOut.Int(slugp); RoffOut.String(" slugs"); RoffOut.Ln
END ReadSlugs;

PROCEDURE FindEnd(sp: INTEGER): INTEGER;
  VAR p: INTEGER;
BEGIN
  p := sp;
  WHILE slugs[p].type = slugs[sp].type DO INC(p) END;  (* skip runs, espec UF UF UF *)
  WHILE p < slugp DO
    CASE slugs[p].type OF
    | P.Us, P.Uf, P.Bf, P.Pt, P.Bt: p := FindEnd(p)
    | P.End: RETURN p
    ELSE
    END;
    INC(p)
  END;
  P.Msg("walked past EOF in findend looking for "); P.MsgInt(slugs[sp].type);
  P.MsgStr(" ("); P.MsgType(slugs[sp]); P.MsgStr("), line ");
  P.MsgInt(slugs[sp].linenum); P.MsgChar(0AX); P.Fatal;
  RETURN sp
END FindEnd;

(* markp: should VBOX i of n be marked to prevent breaking after it? *)
PROCEDURE MarkP(i, n, parm: INTEGER): INTEGER;
BEGIN
  IF i >= n - 1 THEN RETURN 0
  ELSIF (i <= parm - 2) OR (i >= n - parm) THEN RETURN 1
  ELSE RETURN 0
  END
END MarkP;

(* markbreak: mark impermissible breakpoints in BS's. The parm field of
   a VBOX is >0 if we shouldn't break after it. *)
PROCEDURE MarkBreak(p: INTEGER);
  VAR parm, n, i, op: INTEGER;
    goahead: BOOLEAN;  (* true until we see the next BS *)
    nowmark: BOOLEAN;  (* true when we should be marking *)
BEGIN
  parm := 0;  (* how many lines must stay on page *)
  goahead := TRUE; nowmark := FALSE; n := 0;
  WHILE slugs[p].type = P.Bs DO parm := slugs[p].parm; INC(p) END;  (* latest BS parm applies *)
  op := p;
  WHILE goahead DO
    CASE slugs[p].type OF
    | P.Vbox:  (* count VBOXes so second pass knows how far to end of BS *)
      IF slugs[p].dv > 0 THEN INC(n) END
    | P.Us:  (* mark around EQ/EN, etc. *)
      nowmark := TRUE;
      p := FindEnd(p)
    | P.Uf, P.Bf, P.Pt, P.Bt:  (* but not around floats, PTs, and BTs *)
      p := FindEnd(p)
    | P.Sp:  (* naked SP: probable macro botch *)
      nowmark := TRUE  (* mark around it anyhow *)
    | P.Bs, P.End, P.Eof:  (* next paragraph; END, a probable macro botch *)
      goahead := FALSE;  (* stop work after marking *)
      nowmark := TRUE
    ELSE
    END;
    INC(p);
    IF nowmark THEN
      i := 0;  (* VBOX counter for second pass *)
      WHILE op < p DO
        CASE slugs[op].type OF
        | P.Vbox:
          IF slugs[op].dv > 0 THEN slugs[op].parm := MarkP(i, n, parm) END;
          INC(i)
        | P.Us, P.Sp, P.Bs, P.End, P.Eof:  (* caused second pass to begin *)
          op := p
        | P.Uf, P.Bf, P.Pt, P.Bt:  (* skip on this pass too *)
          op := FindEnd(op)
        ELSE
        END;
        INC(op)
      END;
      IF i # n THEN
        P.Msg("markbreak failed : i "); P.MsgInt(i); P.MsgStr(" n "); P.MsgInt(n);
        P.MsgChar(0AX); P.Warning
      END;
      op := p;
      nowmark := FALSE; n := 0
    END
  END
END MarkBreak;

(* The message "%s slug (type %d) has <what> = %d, line %d" *)
PROCEDURE SlugWarning(s: Slug; what: ARRAY OF CHAR; n: INTEGER);
BEGIN
  P.Msg(""); P.MsgType(s); P.MsgStr(" slug (type "); P.MsgInt(s.type);
  P.MsgStr(") has "); P.MsgStr(what); P.MsgStr(" = "); P.MsgInt(n);
  P.MsgStr(", line "); P.MsgInt(s.linenum); P.MsgChar(0AX); P.Warning
END SlugWarning;

(* fixslugs: adjust bases and dv's, set parameters, etc. *)
PROCEDURE FixSlugs;
  VAR prevV, s: Slug; p, firstNP, firstFO, firstPL, pagesize: INTEGER;
BEGIN
  prevV := NIL;
  FOR p := 0 TO slugp - 1 DO
    s := slugs[p];
    IF s.type = P.Vbox THEN
      prevV := s
    ELSE
      IF s.base # 0 THEN SlugWarning(s, "base", s.base) END;
      IF (s.type # P.Sp) & (s.type # P.Ne) THEN
        IF s.type = P.Page THEN prevV := NIL END;
        IF s.dv # 0 THEN
          IF prevV # NIL THEN
            prevV.base := P.Max(prevV.base, s.dv);
            s.dv := 0
          ELSE
            SlugWarning(s, "dv", s.dv)
          END
        END
      END
    END
  END;
  prevV := NIL;
  firstNP := 0; firstFO := 0; firstPL := 0;
  p := 0;
  WHILE p < slugp DO
    s := slugs[p];
    CASE s.type OF
    (* adjust the dv in a sequence of VBOXes by subtracting from each
       the base of the preceding VBOX *)
    | P.Vbox:
      IF prevV # NIL THEN DEC(s.dv, prevV.base) END;
      prevV := s
    | P.Sp:
      s.dv := P.Max(s.dv, 0)
    | P.Page:
      P.Neutralize(s);
      prevV := NIL
    (* record only first "declarations" of Page Top and bottom (FO) *)
    | P.Parm:
      CASE s.parm OF
      | P.NP:
        IF firstNP = 0 THEN P.pagetop := s.parm2 END; INC(firstNP);
        P.Neutralize(s)
      | P.FO:
        IF firstFO = 0 THEN P.pagebot := s.parm2 END; INC(firstFO);
        P.Neutralize(s)
      | P.PL:
        IF firstPL = 0 THEN P.physbot := s.parm2 END; INC(firstPL);
        P.Neutralize(s)
      ELSE
      END
    (* things that begin groups; not US, which should nest properly *)
    | P.Uf, P.Bf:
      WHILE slugs[p + 1].type = s.type DO  (* join adjacent identical *)
        slugs[p + 1].parm2 := s.parm;  (* parm is latest, parm2 is previous *)
        P.Neutralize(s);  (* so it's not seen later *)
        INC(p); s := slugs[p]
      END
    (* none of the above *)
    | P.Us, P.Pt, P.Bt, P.Bs, P.End, P.Tm, P.Coord, P.Ne, P.Mc, P.Cmd, P.Eof:
    ELSE
      P.Msg("Unknown slug type "); P.MsgInt(s.type); P.MsgStr(" in fixslugs, line ");
      P.MsgInt(s.linenum); P.MsgChar(0AX); P.Warning
    END;
    INC(p)
  END;
  pagesize := P.pagebot - P.pagetop;
  IF pagesize = 0 THEN P.Msg("Page dimensions not declared"); P.MsgChar(0AX); P.Fatal END;
  IF P.physbot = 0 THEN P.physbot := P.pagebot + P.pagetop END;
  RoffOut.String("# page top "); RoffOut.Int(P.pagetop);
  RoffOut.String(" bot "); RoffOut.Int(P.pagebot);
  RoffOut.String(" size "); RoffOut.Int(pagesize);
  RoffOut.String(" physbot "); RoffOut.Int(P.physbot); RoffOut.Ln;
  FOR p := 0 TO slugp - 1 DO
    s := slugs[p];
    CASE s.type OF
    (* normalize float parameters *)
    | P.Bf, P.Uf:
      s.parm := P.Max(P.Min(s.parm - P.pagetop, pagesize), 0);  (* primary goal *)
      s.parm2 := P.Max(P.Min(s.parm2 - P.pagetop, pagesize), 0)  (* secondary goal *)
    (* normalize need parameters *)
    | P.Ne:
      s.dv := P.Max(P.Min(s.dv, pagesize), 0)
    (* mark permissible breaks *)
    | P.Bs:
      MarkBreak(p)
    ELSE
    END;
    IF P.Dbg(1) THEN P.Dump(s) END
  END
END FixSlugs;

(* checkout: check that everything was printed *)
PROCEDURE CheckOut*;
  VAR p: INTEGER; s: Slug;
BEGIN
  p := 0;
  WHILE p < slugp DO
    s := slugs[p];
    CASE s.type OF
    | P.Pt, P.Bt:
      p := FindEnd(p)
    | P.Sp, P.Vbox:
      IF s.seen # 1 THEN
        P.Msg(""); P.MsgType(s); P.MsgStr(" slug "); P.MsgInt(s.serialnum);
        P.MsgStr(" seen "); P.MsgInt(s.seen); P.MsgStr(" times"); P.MsgChar(0AX);
        P.Warning
      END
    ELSE
    END;
    INC(p)
  END
END CheckOut;

PROCEDURE NewVbox(p: Slug): Range;
  VAR r: VboxRange;
BEGIN
  NEW(r); InitRange(r, p); r.dv := p.dv; r.base := p.base; r.brk := p.parm;
  RETURN r
END NewVbox;

PROCEDURE NewSp(p: Slug): Range;
  VAR r: SpRange;
BEGIN
  NEW(r); InitRange(r, p); r.dv := p.dv;
  RETURN r
END NewSp;

(* makeranges: the ranges of slugs[p..], at nesting level, onto s, to
   the END that closes the level (its index given), or to the input's
   end (-1 given, so that every level open ends there) *)
PROCEDURE MakeRanges(p: INTEGER; VAR s: StreamDesc; level: INTEGER): INTEGER;
  VAR sl: Slug; t: Stream; tm: TmRange; co: CoordRange; ne: NeRange;
    mc: McRange; cmd: CmdRange; parm: ParmRange; bs: BsRange;
    end: EndRange; eof: EofRange; us: UsRange; uf: UfRange; bf: BfRange;
    pt: PtRange; bt: BtRange; nest: NestRange;
BEGIN
  WHILE p < slugp DO
    sl := slugs[p];
    nest := NIL;
    CASE sl.type OF
    | P.Vbox: Add(s, NewVbox(sl))
    | P.Sp: Add(s, NewSp(sl))
    | P.Bs: NEW(bs); InitRange(bs, sl); Add(s, bs)
    | P.Us: NEW(us); nest := us; Add(s, us)
    | P.Bf:
      NEW(bf); nest := bf; bf.goalV := sl.parm; bf.goal2 := sl.parm2; Add(s, bf)
    | P.Uf:
      NEW(uf); nest := uf; uf.goalV := sl.parm; uf.goal2 := sl.parm2; Add(s, uf)
    | P.Pt: NEW(pt); nest := pt; pt.pgno := sl.parm; Add(ptlist, pt)
    | P.Bt: NEW(bt); nest := bt; bt.pgno := sl.parm; Add(btlist, bt)
    | P.End:
      NEW(end); InitRange(end, sl); Add(s, end);
      RETURN p
    | P.Tm: NEW(tm); InitRange(tm, sl); Add(s, tm)
    | P.Coord: NEW(co); InitRange(co, sl); Add(s, co)
    | P.Ne:
      IF level # 0 THEN
        P.Msg("Nested NE commands are ignored, line "); P.MsgInt(sl.linenum);
        P.MsgChar(0AX); P.Warning;
        sl.dv := 0
      END;
      NEW(ne); InitRange(ne, sl); Add(s, ne)
    | P.Mc: NEW(mc); InitRange(mc, sl); Add(s, mc)
    | P.Cmd:
      IF level # 0 THEN
        P.Msg("Nested command ignored, line "); P.MsgInt(sl.linenum);
        P.MsgChar(0AX); P.Warning
      END;
      NEW(cmd); InitRange(cmd, sl); Add(s, cmd)
    | P.Parm:
      IF level # 0 THEN
        P.Msg("Nested parameter ignored, line "); P.MsgInt(sl.linenum);
        P.MsgChar(0AX); P.Warning
      END;
      NEW(parm); InitRange(parm, sl); Add(s, parm)
    | P.Eof:
      NEW(eof); InitRange(eof, sl); lastrange := eof;
      RETURN -1
    ELSE
    END;
    IF nest # NIL THEN
      NEW(t); FreeAll(t^);
      InitNest(nest, sl, t);
      p := MakeRanges(p + 1, t^, level + 1);
      IF p < 0 THEN RETURN -1 END
    END;
    INC(p)
  END;
  RETURN p
END MakeRanges;

(* startup: read the input (PmSlug's) into slugs and ranges, and the
   ranges onto their queues *)
PROCEDURE Startup*;
  VAR r: Range;
BEGIN
  DoPrefix;  (* peel off 'x' commands *)
  ReadSlugs;  (* read everything into slugs *)
  FixSlugs;  (* measure parameters and clean up *)
  IF MakeRanges(0, text, 0) = 0 THEN END;  (* add range superstructure *)
  IF Measure(text) = 0 THEN END;  (* heights of nested things *)
  IF RawMeasure(text) = 0 THEN END;
  WHILE QMore(text) DO
    r := Dequeue(text);
    IF P.Dbg(2) THEN r.Dump END;
    r.Enqueue(FALSE)
  END
END Startup;

BEGIN
  InitQueue(squeue); squeue.which := SQueue;
  InitQueue(bfqueue); bfqueue.which := BfQueue;
  InitQueue(ufqueue); ufqueue.which := UfQueue;
  InitQueue(text);
  FreeAll(ptlist); FreeAll(btlist);
  lastrange := NIL; slugs := NIL; slugp := 0
END PmRange.
