MODULE PmPage;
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
(*	from "page.h	1.3 (gritter) 10/30/05", "page.cc	1.4 (gritter)
	10/30/05" and "queue.cc	1.3 (gritter) 10/30/05" *)
(*
 * Translated from C++ to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* PmPage: pm's pages, made from the ranges on PmRange's queues.

   Ported from heirloom-doctools' mpm/page.h and page.cc (mergestream,
   multicol, sentrange, page, movefloats, swapright, filter,
   trimspace, justify, wouldfit, peeloff, makepage, conv) and
   queue.cc's mergestream::prime, mergestream::pend, page::cmdproc and
   page::parmproc, at 2e9b0c6, under their licence, the Lucent Public
   License 1.02 (LICENSE.d/LUCENT.LICENSE).

   The mergestream currpage.stage serves as a staging area for page
   makeup: when primed, it contains a minimal acceptable chunk of input
   ranges. The page must either take or leave everything that's on
   stage. The multicol currpage.twocol is the two-column piece of the
   page to which two-column ranges are currently being added.

   What differs from the C (PLAN.md, Phase 16.2, chunk 2):
   - justify's height()*excess is reckoned in 64 bits, where the C's
     int could overflow (the user's #7b); the rest of its arithmetic is
     the C's: the product made a float, divided by hsp in single
     precision, 0.5 added in double, the sum truncated.
   - Memory bugs, fixed (decision 11): movefloats holds any number of
     ranges, where the C's array held 1000; and a chunk of two-column
     ranges with nothing in it, which the C read through a null
     pointer, goes to the left column if it fits, else the right. *)

IMPORT RoffOut, RoffReals, RoffDiag, P := PmSlug, R := PmRange;

CONST
  Draft = FALSE; Final = TRUE;  (* DRAFT, FINAL: compose's defonly *)
  AndBlock = TRUE;  (* ANDBLOCK: range.Enqueue's block *)
  Huge = 10000000;  (* movefloats' sentinel's goal *)

TYPE
  Range = R.Range;
  Page = POINTER TO PageDesc;
  RangeArray = POINTER TO ARRAY OF Range;

  MergeStream = POINTER TO MergeStreamDesc;
  MergeStreamDesc = RECORD (R.QueueDesc)
    currpage: Page  (* current page that's accepting stuff *)
  END;

  (* All ranges on definite must be placed when the multicol is
     printed. Each of these definite ranges also resides on one of
     column[0] and [1], which represent the current best guess about
     how to divide definite between the two columns. The page sets
     htavail to indicate how tall it is allowed to become. *)
  Multicol = POINTER TO MulticolDesc;
  MulticolDesc = RECORD (R.RangeDesc)
    currpage: Page;
    definite: R.StreamDesc;  (* definitely on page *)
    scratch: R.StreamDesc;  (* for trial compositions *)
    column: ARRAY 2 OF R.StreamDesc;  (* left (0) and right (1) columns *)
    leftblocked: BOOLEAN;  (* not OK to add to left column? *)
    htavail: INTEGER;  (* max possible ht, set by page's tryout *)
    prevhtavail: INTEGER  (* max 2-colht last time we added something *)
  END;

  (* These sentinel ranges are used to separate the ranges on
     twocol.definite into the chunks in which they came from the
     staging area. Thus, they preserve the results of the computation
     that was done to prime page.stage. *)
  SentRange = POINTER TO SentRangeDesc;
  SentRangeDesc = RECORD (R.RangeDesc) END;

  PageDesc = RECORD
    pagesize: INTEGER;  (* allowed maximum height *)
    prevncol: INTEGER;  (* was last item tried 1- or 2-column? *)
    vsince: INTEGER;  (* how many vboxes from "current" BS (to avoid
      putting a single line on a page with a very large floatable) *)
    definite: R.StreamDesc;  (* definitely on page, in input order *)
    scratch: R.StreamDesc;  (* playground in which to alter page *)
    stage: MergeStream;
    twocol: Multicol
  END;

VAR
  minfull*: LONGREAL;  (* minimum fullness before padding *)
  coltol*: LONGREAL;  (* tolerance for division into two columns *)
  ptemp: RangeArray;  (* for movefloats *)
  tops, bots: BOOLEAN;  (* page's print's statics: no message yet *)

(* ---- movefloats and its kin ---- *)

PROCEDURE SwapRight(n: INTEGER);  (* used by movefloats *)
  VAR t: Range;
BEGIN
  t := ptemp[n]; ptemp[n] := ptemp[n + 1]; ptemp[n + 1] := t;
  ptemp[n].SetAccum(ptemp[n + 1].Accum() - ptemp[n + 1].RawHt() + ptemp[n].RawHt());
  ptemp[n + 1].SetAccum(ptemp[n].Accum() + ptemp[n + 1].RawHt())
END SwapRight;

PROCEDURE Room(n: INTEGER);
  VAR b: RangeArray; i: INTEGER;
BEGIN
  IF n >= LEN(ptemp^) THEN
    NEW(b, 2 * n);
    FOR i := 0 TO SHORT(LEN(ptemp^)) - 1 DO b[i] := ptemp[i] END;
    ptemp := b
  END
END Room;

(* Figure out the goal position for each floating range on scratch,
   and move it past stream ranges until it's as close to its goal as
   possible. *)
PROCEDURE MoveFloats(VAR scratch: R.StreamDesc; scale: LONGREAL);
  VAR nranges, accumV, i, j: INTEGER; rtemp: Range;
BEGIN
  nranges := 0;
  WHILE R.More(scratch) DO
    Room(nranges); ptemp[nranges] := R.Current(scratch); INC(nranges);
    R.Advance(scratch)
  END;
  R.FreeAll(scratch);
  Room(nranges);
  rtemp := R.NewSentinelFloat(Huge);
  ptemp[nranges] := rtemp;
  accumV := 0;  (* compute accum values and pick closest goal for floats *)
  FOR i := 0 TO nranges - 1 DO
    ptemp[i].PickGoal(accumV, scale);
    INC(accumV, ptemp[i].RawHt());
    ptemp[i].SetAccum(accumV)
  END;
  i := nranges;  (* stably sort floats to bottom *)
  WHILE i > 0 DO
    DEC(i);
    j := i;
    WHILE (j < nranges) & (ptemp[j].Goal() > ptemp[j + 1].Goal()) DO
      SwapRight(j); INC(j)
    END
  END;
  IF P.Dbg(16) THEN
    RoffOut.String("#movefloats:  before floating, from bottom:"); RoffOut.Ln
  END;
  i := nranges;  (* find topmost float *)
  LOOP
    DEC(i);
    IF (i < 0) OR (ptemp[i].Goal() = R.NoGoal) THEN EXIT END;
    IF P.Dbg(16) THEN
      RoffOut.String("# serialno "); RoffOut.Int(ptemp[i].SerialNo());
      RoffOut.String(" goal "); RoffOut.Int(ptemp[i].Goal());
      RoffOut.String(" height "); RoffOut.Int(ptemp[i].RawHt()); RoffOut.Ln
    END
  END;
  (* i+1 is topmost float: move each float up the page as long as
     closer to its goal *)
  INC(i);
  WHILE i < nranges DO
    j := i;
    WHILE (j > 0)
        & (ptemp[j].Goal() <= ptemp[j - 1].Accum() + P.Quot(ptemp[j].RawHt(), 2))
        & (ptemp[j - 1].Goal() = R.NoGoal) DO
      SwapRight(j - 1); DEC(j)
    END;
    INC(i)
  END;
  IF ptemp[nranges] # rtemp THEN
    P.Msg("goal sentinel has disappeared from movefloats"); P.Fatal
  END;
  FOR i := 0 TO nranges - 1 DO R.Add(scratch, ptemp[i]) END  (* copy sorted list back *)
END MoveFloats;

(* Traverse the leaves of a tree of ranges, filtering out only SP and
   VBOX. *)
PROCEDURE Filter(VAR g: R.GeneratorDesc): Range;
  VAR r: Range;
BEGIN
  REPEAT r := R.GenNext(g) UNTIL (r = NIL) OR r.IsVbox() OR r.IsSp();
  RETURN r
END Filter;

(* Zero out leading and trailing spaces; coalesce adjacent SP's. The
   first VBOX, read to end the leading SPs, is not made prevr, as in
   the C. *)
PROCEDURE TrimSpace(VAR scratch: R.StreamDesc);
  VAR r, prevr: Range; g: R.GeneratorDesc;
BEGIN
  prevr := NIL;
  R.InitGen(g, scratch);
  LOOP
    r := Filter(g);
    IF (r = NIL) OR ~r.IsSp() THEN EXIT END;
    r.SetHeight(0);  (* zap leading SP *)
    prevr := r
  END;
  LOOP
    r := Filter(g);
    IF r = NIL THEN EXIT END;
    IF r.IsSp() THEN
      IF (prevr # NIL) & prevr.IsSp() THEN  (* coalesce adjacent SPs *)
        r.SetHeight(P.Max(r.RawHt(), prevr.Height()));
        prevr.SetHeight(0)
      ELSE  (* a VBOX intervened *)
        r.SetHeight(r.RawHt())
      END
    END;
    prevr := r
  END;
  IF (prevr # NIL) & prevr.IsSp() THEN  (* zap *all* trailing space *)
    prevr.SetHeight(0)  (* (since it all coalesced into the last one) *)
  END
END TrimSpace;

(* Pad the non-zero SP's in scratch so the total height is wantht.
   Note that the SP values in scratch are not the raw values, and
   indeed may already have been padded. *)
PROCEDURE Justify(VAR scratch: R.StreamDesc; wantht: INTEGER);
  VAR r: Range; nsp, hsp, adjht, excess, h, delta: INTEGER;
    g: R.GeneratorDesc; prod: LONGINT; x: LONGREAL; num, den, q: REAL;
BEGIN
  nsp := 0; hsp := 0;
  adjht := R.Height(scratch);
  R.InitGen(g, scratch);  (* find all the spaces *)
  r := R.GenNext(g);
  WHILE r # NIL DO
    IF r.IsSp() & (r.Height() > 0) THEN INC(nsp); INC(hsp, r.Height()) END;
    r := R.GenNext(g)
  END;
  excess := wantht - adjht;
  IF excess < 0 THEN
    P.Msg("something on page "); P.MsgInt(P.userpn); P.MsgStr(" is oversize by ");
    P.MsgInt(-excess); P.MsgChar(0AX); P.Warning
  END;
  IF P.Dbg(16) THEN
    RoffOut.String("# justify "); RoffOut.Int(P.userpn);
    RoffOut.String(": excess "); RoffOut.Int(excess);
    RoffOut.String(" nsp "); RoffOut.Int(nsp);
    RoffOut.String(" hsp "); RoffOut.Int(hsp);
    RoffOut.String(" adjht "); RoffOut.Int(adjht); RoffOut.Ln
  END;
  IF (excess <= 0) OR (nsp = 0) THEN RETURN END;
  R.InitGen(g, scratch);  (* redistribute the excess space *)
  r := R.GenNext(g);
  WHILE r # NIL DO
    IF r.IsSp() & (r.Height() > 0) THEN
      h := r.Height();
      prod := LONG(h) * excess;
      x := prod; num := RoffReals.Single(SHORT(x));
      x := hsp; den := RoffReals.Single(SHORT(x));
      q := RoffReals.Single(num / den);
      delta := P.Trunc(RoffReals.Double(LONG(q) + 0.5D0));
      IF P.Dbg(16) THEN
        RoffOut.String("# pad space "); RoffOut.Int(h);
        RoffOut.String(" by "); RoffOut.Int(delta);
        RoffOut.String(": hsp "); RoffOut.Int(hsp);
        RoffOut.String(" excess "); RoffOut.Int(excess); RoffOut.Ln
      END;
      r.SetHeight(h + delta)
    END;
    r := R.GenNext(g)
  END
END Justify;

(* If s1 were added to s, would the height of the composed result be at
   most maxht? *)
PROCEDURE WouldFit(VAR s1, s: R.StreamDesc; maxht: INTEGER): BOOLEAN;
  VAR scratch, cd: R.StreamDesc; x: LONGREAL; fits: BOOLEAN;
BEGIN
  IF R.RawHt(s1) + R.RawHt(s) <= maxht THEN RETURN TRUE END;
  R.FreeAll(scratch);
  R.Copy(s, cd);
  WHILE R.More(cd) DO R.Add(scratch, R.Current(cd)); R.Advance(cd) END;
  R.Copy(s1, cd);
  WHILE R.More(cd) DO R.Add(scratch, R.Current(cd)); R.Advance(cd) END;
  x := R.RawHt(scratch);
  MoveFloats(scratch, x / maxht);
  TrimSpace(scratch);
  fits := R.Height(scratch) <= maxht;
  R.FreeAll(scratch);
  RETURN fits
END WouldFit;

(* From the head of queue qp, peel off a piece whose raw height is at
   most space. *)
PROCEDURE PeelOff(VAR qp: R.StreamDesc; space: INTEGER): BOOLEAN;
  VAR s1, s2: R.Stream; r: Range;
BEGIN
  r := R.Current(qp); s1 := r.Children();
  IF s1 # NIL THEN r := R.Current(s1^) END;
  IF ~((s1 # NIL) & R.More(s1^) & (r.Height() <= space)) THEN
    (* in other words, either qp's head is not nested, or its first
       subrange is also too big, so we give up *)
    RETURN FALSE
  END;
  R.Split(qp);
  r := R.Current(qp); s1 := r.Children();
  r := R.Next(qp); s2 := r.Children();
  LOOP
    IF ~R.More(s2^) THEN EXIT END;
    r := R.Current(s2^);
    IF r.RawHt() > space THEN EXIT END;
    R.Add(s1^, r);
    DEC(space, r.RawHt());
    R.Advance(s2^)
  END;
  RETURN TRUE
END PeelOff;

(* ---- multicol ---- *)

PROCEDURE NewMulticol(cp: Page): Multicol;
  VAR m: Multicol;
BEGIN
  NEW(m); R.InitRange(m, NIL);
  m.currpage := cp;
  R.FreeAll(m.definite); R.FreeAll(m.scratch);
  R.FreeAll(m.column[0]); R.FreeAll(m.column[1]);
  m.leftblocked := FALSE;
  m.htavail := 0;
  m.prevhtavail := -1;
  m.SetGoal(R.NoGoal);
  RETURN m
END NewMulticol;

(* the two-column piece behaves as part of the stream of single-column
   input *)
PROCEDURE (m: Multicol) NumCol*(): INTEGER;
BEGIN
  RETURN 1
END NumCol;

PROCEDURE (m: Multicol) NonEmpty(): BOOLEAN;
BEGIN
  RETURN R.More(m.definite)
END NonEmpty;

(* during trimspace *)
PROCEDURE (m: Multicol) IsVbox*(): BOOLEAN;
BEGIN
  RETURN m.NonEmpty()
END IsVbox;

PROCEDURE (m: Multicol) RawHt*(): INTEGER;
BEGIN
  RETURN P.Max(R.RawHt(m.column[0]), R.RawHt(m.column[1]))
END RawHt;

(* Report an upper bound on how tall the current two-column object is.
   The (possibly composed) heights of the two columns give a crude
   upper bound on the total height. If the result is more than the
   height available for the two-column object, then the columns are
   each composed to give a better estimate of their heights. *)
PROCEDURE (m: Multicol) Height*(): INTEGER;
  VAR retval, i: INTEGER; x: LONGREAL;
BEGIN
  retval := P.Max(R.Height(m.column[0]), R.Height(m.column[1]));
  IF retval < m.htavail THEN RETURN retval END;
  FOR i := 0 TO 1 DO
    x := R.Height(m.column[i]);
    MoveFloats(m.column[i], x / m.currpage.pagesize);
    TrimSpace(m.column[i])
  END;
  RETURN P.Max(R.Height(m.column[0]), R.Height(m.column[1]))
END Height;

PROCEDURE (m: Multicol) Reheight*(VAR cv, mv: INTEGER);
BEGIN
  INC(cv, m.Height()); mv := P.Max(mv, cv)
END Reheight;

PROCEDURE (m: Multicol) Dump*;
BEGIN
  RoffOut.String("####2COL dv "); RoffOut.Int(m.Height()); RoffOut.Ln;
  RoffOut.String("# left column:"); RoffOut.Ln;
  R.Dump(m.column[0]);
  RoffOut.String("# right column:"); RoffOut.Ln;
  R.Dump(m.column[1])
END Dump;

PROCEDURE (m: Multicol) Print*(cv, col: INTEGER): INTEGER;
  VAR curv, maxv: INTEGER; r: Range;
BEGIN
  IF col # 0 THEN
    P.Msg("multicolumn output must start in left column"); P.MsgChar(0AX); P.Fatal
  END;
  curv := cv; maxv := cv;  (* print left column *)
  WHILE R.More(m.column[0]) DO
    r := R.Current(m.column[0]); curv := r.Print(curv, 0);
    maxv := P.Max(maxv, curv);
    R.Advance(m.column[0])
  END;
  curv := cv;  (* print right column *)
  WHILE R.More(m.column[1]) DO
    r := R.Current(m.column[1]); curv := r.Print(curv, 1);
    maxv := P.Max(maxv, curv);
    R.Advance(m.column[1])
  END;
  RETURN maxv
END Print;

(* All of stream s is destined for one column or the other; which is it
   to be? *)
PROCEDURE ChooseCol(m: Multicol; VAR s: R.StreamDesc; goalht: INTEGER);
  VAR dest: INTEGER; cd: R.StreamDesc; r: Range;
BEGIN
  IF ~m.leftblocked & WouldFit(s, m.column[0], goalht) THEN
    dest := 0
  ELSE
    dest := 1;
    IF R.More(s) THEN r := R.Current(s) END;
    IF R.More(s) & ~r.Floatable() THEN
      (* a stream item is going into the right column, so no more can
         go into the left *)
      m.leftblocked := TRUE
    END
  END;
  R.Copy(s, cd);
  WHILE R.More(cd) DO R.Add(m.column[dest], R.Current(cd)); R.Advance(cd) END
END ChooseCol;

PROCEDURE (m: Multicol) Stretch(wantht: INTEGER);
  VAR i: INTEGER;
BEGIN
  IF wantht < m.Height() THEN
    P.Msg("page "); P.MsgInt(P.userpn); P.MsgStr(": two-column chunk cannot shrink");
    P.MsgChar(0AX); P.Fatal
  END;
  FOR i := 0 TO 1 DO Justify(m.column[i], wantht) END;
  IF P.Dbg(16) THEN
    RoffOut.String("#col hts: left "); RoffOut.Int(R.Height(m.column[0]));
    RoffOut.String(" right "); RoffOut.Int(R.Height(m.column[1])); RoffOut.Ln
  END
END Stretch;

(* Try, very hard, to put everything in the multicol into two columns
   so that the total height is at most htavail. *)
PROCEDURE (m: Multicol) Compose(defonly: BOOLEAN);
  VAR cd: R.StreamDesc; ministage: R.QueueDesc; r: Range;
    rawht, halfheight, maxht, i: INTEGER; x: LONGREAL;
BEGIN
  IF ~m.NonEmpty() THEN m.SetHeight(0); RETURN END;
  (* fill scratch with everything destined for either column *)
  R.FreeAll(m.scratch);
  R.Copy(m.definite, cd);
  WHILE R.More(cd) DO R.Add(m.scratch, R.Current(cd)); R.Advance(cd) END;
  IF ~defonly THEN
    R.Copy(m.currpage.stage^, cd);
    WHILE R.More(cd) DO
      r := R.Current(cd);
      IF r.NumCol() = 2 THEN R.Add(m.scratch, r) END;
      R.Advance(cd)
    END
  END;
  IF R.RestoreAll(m.scratch) = 0 THEN END;  (* in particular, floatables' goals *)
  rawht := R.RawHt(m.scratch);
  halfheight := P.Trunc(coltol * rawht);
  IF defonly THEN maxht := halfheight ELSE maxht := m.htavail END;  (* choose a goal height *)
  LOOP  (* secondtry *)
    FOR i := 0 TO 1 DO R.FreeAll(m.column[i]) END;
    m.leftblocked := FALSE;
    R.Copy(m.scratch, cd);
    WHILE R.More(cd) DO
      (* for the minimally acceptable chunks that are to be added to
         either column *)
      R.InitQueue(ministage);
      LOOP
        IF ~R.More(cd) THEN EXIT END;
        r := R.Current(cd);
        IF r.IsSentinel() THEN EXIT END;
        IF R.Enqueue(ministage, r) = NIL THEN END;
        R.Advance(cd)
      END;
      ChooseCol(m, ministage, maxht);
      IF R.More(cd) THEN R.Advance(cd) END  (* past sentinel *)
    END;
    IF (m.Height() > m.htavail) & (maxht # m.htavail) THEN
      (* We tried to balance the columns, but the result was too tall.
         Go back and try again with the less ambitious goal of fitting
         the space available. *)
      maxht := m.htavail
    ELSE
      EXIT
    END
  END;
  FOR i := 0 TO 1 DO
    x := R.RawHt(m.column[i]);
    MoveFloats(m.column[i], x / m.currpage.pagesize);
    TrimSpace(m.column[i])
  END;
  IF P.Dbg(32) THEN
    RoffOut.String("#multicol::compose: htavail "); RoffOut.Int(m.htavail);
    RoffOut.String(" maxht "); RoffOut.Int(maxht);
    RoffOut.String(" dv "); RoffOut.Int(m.Height()); RoffOut.Ln;
    m.Dump
  END;
  IF defonly THEN m.Stretch(m.Height()) END
END Compose;

(* ---- sentrange ---- *)

PROCEDURE (r: SentRange) NumCol*(): INTEGER;
BEGIN
  RETURN 2
END NumCol;

PROCEDURE (r: SentRange) IsSentinel*(): BOOLEAN;
BEGIN
  RETURN TRUE
END IsSentinel;

(* ---- page ---- *)

PROCEDURE NewPage(p: INTEGER): Page;
  VAR pg: Page;
BEGIN
  NEW(pg);
  pg.pagesize := p;
  pg.prevncol := 1;
  pg.vsince := 0;
  R.FreeAll(pg.definite); R.FreeAll(pg.scratch);
  NEW(pg.stage); R.InitQueue(pg.stage^); pg.stage.currpage := pg;
  R.squeue.blocked := FALSE; R.bfqueue.blocked := FALSE; R.ufqueue.blocked := FALSE;
  pg.twocol := NewMulticol(pg);
  RETURN pg
END NewPage;

PROCEDURE Blank(pg: Page): BOOLEAN;
BEGIN
  RETURN ~R.More(pg.definite) & ~R.More(pg.twocol.definite)
END Blank;

(* add to one of the definite queues (definite or twocol.definite) *)
PROCEDURE AddDef(pg: Page; r: Range);
BEGIN
  IF P.Dbg(4) THEN RoffOut.String("#entering page::adddef()"); RoffOut.Ln END;
  CASE r.NumCol() OF
  | 1: R.Add(pg.definite, r)
  | 2: R.Add(pg.twocol.definite, r)
  ELSE
    P.Msg(""); P.MsgInt(r.NumCol()); P.MsgStr("-column range unexpected");
    P.MsgChar(0AX); P.Fatal
  END
END AddDef;

(* Fill the scratch area with ranges destined for the page. If defonly
   is FALSE, then add anything that's on stage: this is a trial run. If
   defonly, use only what's definitely on the page. *)
PROCEDURE MakeScratch(pg: Page; defonly: BOOLEAN);
  VAR cd: R.StreamDesc; r: Range;
BEGIN
  R.FreeAll(pg.scratch);
  R.Copy(pg.definite, cd);
  WHILE R.More(cd) DO R.Add(pg.scratch, R.Current(cd)); R.Advance(cd) END;
  IF ~defonly THEN
    R.Copy(pg.stage^, cd);
    WHILE R.More(cd) DO
      r := R.Current(cd);
      IF r.NumCol() = 1 THEN R.Add(pg.scratch, r) END;
      R.Advance(cd)
    END
  END;
  IF pg.twocol.NonEmpty() THEN R.Add(pg.scratch, pg.twocol) END
END MakeScratch;

(* To compose the page, we (1) fill scratch with the stuff that's meant
   to go on the page; (2) compose scratch as best we can; (3) set the
   maximum height available to the two-column part of the page; (4)
   have the two-column part compose itself. In the computation of
   twocol.htavail, it does not matter that twocol.Height() is merely an
   upper bound, because it is merely being subtracted out to give the
   exact total height of the single-column stuff. *)
PROCEDURE Compose(pg: Page; final: BOOLEAN);
  VAR adjht, sh: INTEGER; x: LONGREAL;
BEGIN
  MakeScratch(pg, final);
  adjht := R.RawHt(pg.scratch);
  IF P.Dbg(16) THEN
    RoffOut.String("# page "); RoffOut.Int(P.userpn);
    RoffOut.String(" measure "); RoffOut.Int(adjht); RoffOut.Ln
  END;
  x := adjht;
  MoveFloats(pg.scratch, x / pg.pagesize);
  TrimSpace(pg.scratch);
  sh := R.Height(pg.scratch);
  pg.twocol.htavail := pg.pagesize - (sh - pg.twocol.Height());
  pg.twocol.Compose(final);
  adjht := R.Height(pg.scratch);
  IF P.Dbg(16) THEN
    RoffOut.String("# page "); RoffOut.Int(P.userpn);
    RoffOut.String(" measure "); RoffOut.Int(adjht);
    RoffOut.String(" after trim"); RoffOut.Ln
  END
END Compose;

(* Accept the current contents of the stage. If the stage contains
   two-column ranges, add a sentinel to indicate the end of a chunk of
   stage contents. *)
PROCEDURE Commit(pg: Page);
  VAR numcol: INTEGER; s: SentRange; r: Range;
BEGIN
  IF P.Dbg(4) THEN RoffOut.String("#entering page::commit()"); RoffOut.Ln END;
  numcol := 0;
  WHILE R.QMore(pg.stage^) DO
    r := R.Dequeue(pg.stage^);
    numcol := r.NumCol();
    AddDef(pg, r)
  END;
  IF numcol = 2 THEN NEW(s); R.InitRange(s, NIL); AddDef(pg, s) END
END Commit;

(* Send the current contents of the stage back to its source. *)
PROCEDURE Welsh(pg: Page);
  VAR r: Range;
BEGIN
  IF P.Dbg(4) THEN RoffOut.String("#entering page::welsh()"); RoffOut.Ln END;
  WHILE R.QMore(pg.stage^) DO r := R.Dequeue(pg.stage^); r.Enqueue(AndBlock) END
END Welsh;

(* A sequence of two-column ranges waits on the stage. So long as the
   page's skeleton hasn't changed (that is, the maximum height available
   to the two-column chunk is the same) we just use the columns that
   have been built up so far, and choose a column into which to put the
   stage. If the skeleton has changed, however, then we may need to make
   entirely new decisions about which column gets what, so we recompose
   the whole page. *)
PROCEDURE (m: Multicol) TryOut;
BEGIN
  IF m.htavail = m.prevhtavail THEN
    ChooseCol(m, m.currpage.stage^, m.htavail)
  ELSE
    Compose(m.currpage, Draft)
  END;
  m.prevhtavail := m.htavail
END TryOut;

(* There are four possibilities for consecutive calls to TryOut. If
   we're processing a sequence of single-column ranges, TryOut uses the
   original algorithm: (1) conservative test; (2) costly test; (3) split
   a breakable item. If we're processing a sequence of double-column
   ranges, TryOut defers to twocol's, which gradually builds up the
   contents of the two columns until they're as tall as they can be
   without exceeding twocol.htavail. If we're processing a sequence of
   single-column ranges and we get a double-column range, then we use
   Compose to build a skeleton page and set twocol.htavail, the maximum
   height that should be occupied by twocol. If we're processing a
   sequence of double-column ranges and we get a single-column range,
   then we should go back and squish the double-column chunk as short
   as possible before we see if we can fit the single-column range. *)
PROCEDURE TryOut(pg: Page);
  VAR curnumcol, space, dh: INTEGER; peeled: BOOLEAN; r: Range;
BEGIN
  IF ~R.QMore(pg.stage^) THEN
    P.Msg("empty stage in page::tryout()"); P.MsgChar(0AX); P.Fatal
  END;
  r := R.Current(pg.stage^);
  curnumcol := r.NumCol();
  IF P.Dbg(32) THEN
    RoffOut.String("#page::tryout(): ncol = "); RoffOut.Int(curnumcol);
    RoffOut.String(", prevncol = "); RoffOut.Int(pg.prevncol);
    RoffOut.String("; on stage:"); RoffOut.Ln;
    R.Dump(pg.stage^);
    RoffOut.String("#END of stage contents"); RoffOut.Ln
  END;
  CASE curnumcol OF
  | 1:
    IF pg.prevncol = 2 THEN Compose(pg, Final) END;
    IF WouldFit(pg.stage^, pg.definite, pg.pagesize - pg.twocol.Height()) THEN
      Commit(pg)
    ELSE
      peeled := r.Breakable();
      IF ~peeled & Blank(pg) THEN
        dh := R.Height(pg.definite);
        space := pg.pagesize - (dh + pg.twocol.Height());
        peeled := PeelOff(pg.stage^, space)
      END;
      IF peeled THEN
        (* first add the peeled-off part that fits *)
        AddDef(pg, R.Dequeue(pg.stage^));
        (* then send the rest back for later *)
        r := R.Current(pg.stage^); r.SetBreaking;
        Welsh(pg)
      ELSIF Blank(pg) THEN
        r.RDump;
        P.Msg("A "); P.MsgType(r.first);
        P.MsgStr(" is too big to continue."); P.MsgChar(0AX); P.Fatal
      ELSE
        Welsh(pg)
      END
    END
  | 2:
    IF pg.prevncol = 1 THEN Compose(pg, Draft) ELSE pg.twocol.TryOut END;
    IF R.Height(pg.scratch) <= pg.pagesize THEN Commit(pg) ELSE Welsh(pg) END
  ELSE
    P.Msg("unexpected number of columns in tryout(): ");
    P.MsgInt(r.NumCol()); P.MsgChar(0AX); P.Fatal
  END;
  pg.prevncol := curnumcol
END TryOut;

(* ---- queue.cc: the stage ---- *)

PROCEDURE Stage(ms: MergeStream; r: Range);
BEGIN
  IF R.Enqueue(ms^, r) = NIL THEN END
END Stage;

PROCEDURE Empty(ms: MergeStream): BOOLEAN;
BEGIN
  RETURN R.Empty(ms^)
END Empty;

(* Fill the staging area with a minimal chunk of input ranges. *)
PROCEDURE Prime(ms: MergeStream): BOOLEAN;
  VAR brkok: BOOLEAN; needheight: INTEGER; r, sq, bf, uf: Range; cp: Page;
BEGIN
  IF P.Dbg(4) THEN RoffOut.String("#entering mergestream::prime()"); RoffOut.Ln END;
  IF ~Empty(ms) THEN RETURN TRUE END;
  cp := ms.currpage;
  brkok := TRUE;  (* is it OK to break after the last VBOX that was
    added to the stage? *)
  needheight := -1;  (* minimum acceptable height of the chunk being
    constructed on stage *)
  (* If the range at the head of any queue is breaking, deal with it
     first. *)
  IF R.QMore(R.squeue) THEN sq := R.Current(R.squeue) END;
  IF R.QMore(R.bfqueue) THEN bf := R.Current(R.bfqueue) END;
  IF R.QMore(R.ufqueue) THEN uf := R.Current(R.ufqueue) END;
  IF R.QMore(R.squeue) & sq.Breaking() THEN
    Stage(ms, R.Dequeue(R.squeue))
  ELSIF R.QMore(R.bfqueue) & (bf.Breaking()
      OR (R.QSerialNo(R.bfqueue) < R.QSerialNo(R.squeue))) THEN
    Stage(ms, R.Dequeue(R.bfqueue))
  ELSIF R.QMore(R.ufqueue) & (uf.Breaking()
      OR (R.QSerialNo(R.ufqueue) < R.QSerialNo(R.squeue))) THEN
    Stage(ms, R.Dequeue(R.ufqueue))
  ELSE
    LOOP
      IF ~R.QMore(R.squeue) THEN EXIT END;
      (* Fill the stage with enough ranges to be a valid chunk. *)
      r := R.Dequeue(R.squeue);
      IF r.IsVbox() THEN  (* VBOX *)
        IF P.Dbg(16) THEN
          RoffOut.String("#VBOX: !empty: "); IF Empty(ms) THEN RoffOut.Char("0") ELSE RoffOut.Char("1") END;
          RoffOut.String("; brkok: "); IF brkok THEN RoffOut.Char("1") ELSE RoffOut.Char("0") END;
          RoffOut.String("; vsince: "); RoffOut.Int(cp.vsince); RoffOut.Ln
        END;
        IF ~Empty(ms)  (* there's something there *)
            & brkok  (* it's OK to break here *)
            & (cp.vsince >= 2)  (* enough stream has gone onto this page *)
            & (R.RawHt(ms^) >= needheight)  (* current need has been satisfied *)
        THEN
          (* the stage already contains enough ranges, so this one can
             wait *)
          r.Enqueue(FALSE);
          EXIT
        ELSE
          IF r.RawHt() > 0 THEN
            INC(cp.vsince);
            brkok := r.BrkAfter()
          END;
          Stage(ms, r)
        END
      ELSIF r.IsNested() OR r.IsSp() THEN  (* US, SP *)
        IF ~Empty(ms) & (R.RawHt(ms^) >= needheight) THEN  (* enough already, wait *)
          r.Enqueue(FALSE);
          EXIT
        END;
        cp.vsince := 0;
        Stage(ms, r);
        IF R.Height(ms^) >= needheight THEN EXIT END
      ELSIF r.IsNeed() THEN  (* NE *)
        IF ~Empty(ms) & (R.RawHt(ms^) >= needheight) THEN
          (* not currently working on an unsatisfied NEed *)
          r.Enqueue(FALSE);
          EXIT
        END;
        (* deal with overlapping NEeds *)
        needheight := R.RawHt(ms^) + P.Max(needheight - R.RawHt(ms^), r.NeedHt());
        Stage(ms, r)
      ELSIF r.ForceFlush() = R.No THEN
        Stage(ms, r)
      ELSIF r.ForceFlush() = R.Yes THEN
        cp.vsince := 0;
        IF ~Empty(ms) THEN  (* ready or not, r must wait *)
          r.Enqueue(FALSE);
          EXIT
        END;
        Stage(ms, r);
        EXIT
      ELSE
        P.Msg("unexpected  "); r.MsgType; P.MsgChar("["); r.MsgHead;
        P.MsgStr("] in prime(), line "); P.MsgInt(r.LineNo()); P.MsgChar(0AX);
        P.Fatal
      END
    END
  END;
  RETURN R.QMore(ms^)  (* FALSE if nothing was staged *)
END Prime;

PROCEDURE CmdProc(pg: Page);
  VAR st: MergeStream; r: Range;
BEGIN
  st := pg.stage;
  IF R.Next(st^) # NIL THEN
    P.Msg("more than a single command on bsqueue"); P.MsgChar(0AX); P.Fatal
  END;
  r := R.Current(st^);
  CASE r.CmdType() OF
  | P.FC:  (* freeze the current 2-column range and start a new one *)
    AddDef(pg, R.Dequeue(st^));
    pg.twocol.Compose(Final);
    AddDef(pg, pg.twocol);
    pg.twocol := NewMulticol(pg)
  | P.BP:  (* force a page break *)
    AddDef(pg, R.Dequeue(st^));
    R.squeue.blocked := TRUE
  | P.FL:  (* flush out all floatables that precede this range: no more
      stream input allowed until they're past *)
    IF (R.QSerialNo(st^) > R.QSerialNo(R.ufqueue))
        OR (R.QSerialNo(st^) > R.QSerialNo(R.bfqueue)) THEN
      r := R.Dequeue(st^); r.Enqueue(AndBlock)
    ELSE
      AddDef(pg, R.Dequeue(st^))
    END
  ELSE
    r.Dump;
    P.Msg("unknown command"); P.MsgChar(0AX); P.Fatal
  END
END CmdProc;

PROCEDURE ParmProc(pg: Page);
  VAR st: MergeStream; parm: INTEGER; r: Range;
BEGIN
  st := pg.stage;
  IF R.Next(st^) # NIL THEN
    P.Msg("more than a single parameter on bsqueue"); P.MsgChar(0AX); P.Fatal
  END;
  r := R.Current(st^);
  parm := r.Parm();
  CASE r.ParmType() OF
  | P.NP:  (* page top margin *)
    IF Blank(pg) THEN P.pagetop := parm END;
    pg.pagesize := P.pagebot - P.pagetop
  | P.FO:
    IF Blank(pg) THEN P.pagebot := parm END;
    pg.pagesize := P.pagebot - P.pagetop
  | P.PL:
    IF Blank(pg) THEN P.physbot := parm END
  | P.MF:
    minfull := 0.01D0 * parm
  | P.CT:
    coltol := 0.01D0 * parm
  | P.WARN:
    P.wantwarn := parm # 0
  | P.DBG:
    P.dbg := parm
  ELSE
    r.Dump;
    P.Msg("unknown parameter"); P.MsgChar(0AX); P.Fatal
  END;
  AddDef(pg, R.Dequeue(st^))
END ParmProc;

(* Process the contents of the staging area; a relic that used to do
   more. *)
PROCEDURE Pend(ms: MergeStream);
  VAR r: Range;
BEGIN
  IF P.Dbg(4) THEN RoffOut.String("#entering mergestream::pend()"); RoffOut.Ln END;
  IF ~R.QMore(ms^) THEN RETURN END;
  r := R.Current(ms^);
  IF r.IsCmd() THEN CmdProc(ms.currpage)
  ELSIF r.IsParm() THEN ParmProc(ms.currpage)
  ELSE TryOut(ms.currpage)
  END
END Pend;

(* So long as anything is eligible to go onto the page, keep trying.
   Once nothing is eligible, compose and justify the page. *)
PROCEDURE Fill(pg: Page);
  VAR adjht, stretchamt: INTEGER; pct: ARRAY 400 OF CHAR; x: LONGREAL;
BEGIN
  WHILE Prime(pg.stage) DO Pend(pg.stage) END;
  Compose(pg, Final);
  IF P.Dbg(16) THEN R.Dump(pg.scratch) END;
  IF R.AnyMore() THEN
    adjht := R.Height(pg.scratch);
    IF adjht > minfull * pg.pagesize THEN
      Justify(pg.scratch, pg.pagesize);
      adjht := R.Height(pg.scratch);
      stretchamt := P.Max(pg.pagesize - adjht, 0);
      (* in case the page's stretchability lies entirely in its
         two-column part *)
      pg.twocol.Stretch(pg.twocol.Height() + stretchamt)
    ELSE
      x := adjht; x := 100 * x / pg.pagesize;
      RoffReals.Format(x, "f", 0, FALSE, pct);
      P.Msg("page "); P.MsgInt(P.userpn); P.MsgStr(" only "); P.MsgStr(pct);
      P.MsgStr("% full; will not be adjusted"); P.MsgChar(0AX); P.Warning
    END
  END
END Fill;

PROCEDURE PrintPage(pg: Page);
  VAR curv: INTEGER; r: Range;
BEGIN
  IF ~R.More(pg.scratch) THEN
    P.Msg("## Here's what's left on squeue:"); P.MsgChar(0AX); P.Warning;
    R.Dump(R.squeue);
    P.Msg("## Here's what's left on bfqueue:"); P.MsgChar(0AX); P.Warning;
    R.Dump(R.bfqueue);
    P.Msg("## Here's what's left on ufqueue:"); P.MsgChar(0AX); P.Warning;
    R.Dump(R.ufqueue);
    P.Msg("page "); P.MsgInt(P.userpn); P.MsgStr(" appears to be empty");
    P.MsgChar(0AX); P.Warning;
    RoffDiag.Exit(0)  (* something is very wrong if this happens *)
  END;
  RoffOut.Char("p"); RoffOut.Int(P.userpn); RoffOut.Ln;  (* troff output page number *)
  IF R.More(R.ptlist) THEN  (* print page header *)
    r := R.Current(R.ptlist); IF r.Print(0, 0) = 0 THEN END;
    R.Advance(R.ptlist)
  ELSIF tops THEN
    P.Msg("ran out of page titles at "); P.MsgInt(P.userpn); P.MsgChar(0AX); P.Warning;
    tops := FALSE
  END;
  curv := P.pagetop;  (* print page contents *)
  RoffOut.Char("V"); RoffOut.Int(curv); RoffOut.Ln;
  WHILE R.More(pg.scratch) DO
    r := R.Current(pg.scratch); curv := r.Print(curv, 0);
    R.Advance(pg.scratch)
  END;
  IF R.More(R.btlist) THEN  (* print page footer *)
    r := R.Current(R.btlist); IF r.Print(0, 0) = 0 THEN END;
    R.Advance(R.btlist)
  ELSIF bots THEN
    P.Msg("ran out of page bottoms at "); P.MsgInt(P.userpn); P.MsgChar(0AX); P.Warning;
    bots := FALSE
  END;
  RoffOut.Char("V"); RoffOut.Int(P.physbot); RoffOut.Ln  (* finish troff output page *)
END PrintPage;

PROCEDURE MakePage;
  VAR pg: Page; r: Range;
BEGIN
  pg := NewPage(P.pagebot - P.pagetop);
  INC(P.pn);
  IF R.More(R.ptlist) THEN r := R.Current(R.ptlist); P.userpn := r.Pn()
  ELSE P.userpn := P.pn
  END;
  Fill(pg);
  PrintPage(pg)
END MakePage;

(* Conv: the input PmSlug.SetInput gave, paged onto standard output *)
PROCEDURE Conv*;
BEGIN
  R.Startup;  (* read slugs, etc. *)
  WHILE R.AnyMore() DO MakePage END;
  IF R.lastrange.Print(0, 0) = 0 THEN END;  (* trailer *)
  R.CheckOut  (* check that everything was printed *)
END Conv;

BEGIN
  minfull := 0.9D0; coltol := 0.5D0;
  NEW(ptemp, 1000);
  tops := TRUE; bots := TRUE
END PmPage.
